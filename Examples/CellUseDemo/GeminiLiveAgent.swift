import AVFoundation
import CellUse
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private final class GeminiAudioForwarder: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let outputFormat: AVAudioFormat
    private let output: AsyncStream<Data>.Continuation

    init(converter: AVAudioConverter, outputFormat: AVAudioFormat, output: AsyncStream<Data>.Continuation) {
        self.converter = converter
        self.outputFormat = outputFormat
        self.output = output
    }

    func receive(_ input: AVAudioPCMBuffer) {
        let capacity = AVAudioFrameCount(Double(input.frameLength) * outputFormat.sampleRate / input.format.sampleRate + 1)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }
        var supplied = false
        var conversionError: NSError?
        let status = converter.convert(to: buffer, error: &conversionError) { _, inputStatus in
            guard !supplied else {
                inputStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            inputStatus.pointee = .haveData
            return input
        }
        guard status != .error, buffer.frameLength > 0,
              let samples = buffer.int16ChannelData?.pointee else { return }
        output.yield(Data(bytes: samples, count: Int(buffer.frameLength) * MemoryLayout<Int16>.size))
    }
}

@MainActor
final class GeminiLiveAgent: PhoneAgent {
    private struct ToolCall {
        let id: String
        let name: String
    }

    private enum LiveError: LocalizedError {
        case invalidSetup
        case microphoneDenied
        case connectionClosed
        case actionTimedOut
        case invalidAction

        var errorDescription: String? {
            switch self {
            case .invalidSetup: String(localized: "Gemini Live could not start this session.")
            case .microphoneDenied: String(localized: "Allow microphone access for Gemini Live.")
            case .connectionClosed: String(localized: "Gemini Live disconnected.")
            case .actionTimedOut: String(localized: "Gemini Live did not return an action in time.")
            case .invalidAction: String(localized: "Gemini Live returned an unsupported phone action.")
            }
        }
    }

    private let profile: GeminiLiveProfile
    private let goal: String
    private let update: @Sendable (String) async -> Void
    private var socket: URLSessionWebSocketTask?
    private var receiver: Task<Void, Never>?
    private var writer: Task<Void, Never>?
    private var audioWriter: Task<Void, Never>?
    private var outgoing: AsyncStream<String>.Continuation?
    private var audioInput: AsyncStream<Data>.Continuation?
    private var audioForwarder: GeminiAudioForwarder?
    private var setupWaiter: CheckedContinuation<Void, Error>?
    private var actionWaiter: CheckedContinuation<PhoneAction, Error>?
    private var setupTimeout: Task<Void, Never>?
    private var actionTimeout: Task<Void, Never>?
    private var queuedAction: PhoneAction?
    private var pendingToolCall: ToolCall?
    private var previousAction: PhoneAction?
    private var socketID = 0
    private var setupReady = false
    private var goalSent = false
    private var closed = false
    private var audioStarted = false
    private var audioSessionActivated = false
    private var tapInstalled = false
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let inputPCMFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: false)!
    private let outputPCMFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 24_000, channels: 1, interleaved: false)!

    init(profile: GeminiLiveProfile, goal: String, update: @escaping @Sendable (String) async -> Void) {
        self.profile = profile
        self.goal = goal
        self.update = update
    }

    func nextAction(for observation: PhoneObservation) async throws -> PhoneDecision {
        do {
            try Task.checkCancellation()
            guard observation.acceptedInputCount < 3 else {
                await update(String(localized: "Three actions reached. Check the result."))
                stop()
                return PhoneDecision(observation: observation, action: .finish)
            }
            try await connectIfNeeded()
            if let pendingToolCall {
                let result = previousAction == .wait(seconds: 1)
                    ? "The user is still listening. Continue the conversation."
                    : "The supervised runner handled the last request. Inspect the new screen and verify the outcome."
                send([
                    "toolResponse": [
                        "functionResponses": [[
                            "id": pendingToolCall.id,
                            "name": pendingToolCall.name,
                            "response": ["result": result]
                        ]]
                    ]
                ])
                self.pendingToolCall = nil
            }
            guard let image = Self.jpeg(observation.screenshotPNG) else { throw LiveError.invalidSetup }
            send([
                "realtimeInput": [
                    "video": ["mimeType": "image/jpeg", "data": image.base64EncodedString()]
                ]
            ])
            if !goalSent {
                send(["clientContent": [
                    "turns": [["role": "user", "parts": [["text": goal]]]],
                    "turnComplete": true
                ]])
                goalSent = true
            }
            let action = try await withTaskCancellationHandler {
                try await waitForAction()
            } onCancel: {
                Task { @MainActor [weak self] in self?.stop() }
            }
            previousAction = action
            if action == .finish {
                stop()
            }
            return PhoneDecision(observation: observation, action: action)
        } catch {
            stop()
            if !Task.isCancelled { await update(error.localizedDescription) }
            throw error
        }
    }

    private func connectIfNeeded() async throws {
        if setupReady { return }
        guard !closed else { throw LiveError.connectionClosed }
        guard await AVAudioApplication.requestRecordPermission() else {
            throw LiveError.microphoneDenied
        }
        guard let url = URL(string: "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent") else {
            throw LiveError.invalidSetup
        }
        socketID += 1
        let currentID = socketID
        var request = URLRequest(url: url)
        request.setValue(profile.apiKey, forHTTPHeaderField: "x-goog-api-key")
        let task = URLSession.shared.webSocketTask(with: request)
        socket = task
        task.resume()
        receiver = Task { @MainActor [weak self] in
            await self?.receiveMessages(from: task, socketID: currentID)
        }
        do { try await task.send(.string(Self.setupMessage(model: profile.model, goal: goal))) }
        catch { throw LiveError.connectionClosed }
        if !setupReady {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                setupWaiter = continuation
                setupTimeout = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                    guard let self, !self.setupReady else { return }
                    self.fail(LiveError.invalidSetup)
                }
            }
        }
        guard setupReady else { throw LiveError.invalidSetup }
        let (stream, continuation) = AsyncStream<String>.makeStream(bufferingPolicy: .bufferingNewest(120))
        outgoing = continuation
        writer = Task { @MainActor [weak self] in
            for await message in stream {
                guard let self, !self.closed, let socket = self.socket else { return }
                do { try await socket.send(.string(message)) }
                catch { self.fail(LiveError.connectionClosed); return }
            }
        }
        let (audioStream, audioContinuation) = AsyncStream<Data>.makeStream(bufferingPolicy: .bufferingNewest(120))
        audioInput = audioContinuation
        audioWriter = Task { @MainActor [weak self] in
            for await data in audioStream {
                guard let self, !self.closed else { return }
                self.send(["realtimeInput": ["audio": [
                    "mimeType": "audio/pcm;rate=16000",
                    "data": data.base64EncodedString()
                ]]])
            }
        }
        try startAudio()
        await update(String(localized: "Gemini Live is listening."))
    }

    private func waitForAction() async throws -> PhoneAction {
        if let queuedAction {
            self.queuedAction = nil
            return queuedAction
        }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<PhoneAction, Error>) in
            actionWaiter = continuation
            actionTimeout = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(32)) } catch { return }
                guard let self, self.actionWaiter != nil else { return }
                self.fail(LiveError.actionTimedOut)
            }
        }
    }

    private func receiveMessages(from task: URLSessionWebSocketTask, socketID currentID: Int) async {
        while !Task.isCancelled, !closed, currentID == socketID {
            do {
                let message = try await task.receive()
                let text: String
                switch message {
                case .string(let value): text = value
                case .data(let data): text = String(decoding: data, as: UTF8.self)
                @unknown default: continue
                }
                guard let data = text.data(using: .utf8),
                      let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                handle(json)
            } catch {
                guard currentID == socketID, !closed else { return }
                fail(LiveError.connectionClosed)
                return
            }
        }
    }

    private func handle(_ json: [String: Any]) {
        if json["setupComplete"] != nil {
            setupReady = true
            setupTimeout?.cancel()
            setupWaiter?.resume()
            setupWaiter = nil
        }
        if let error = json["error"] as? [String: Any] {
            let message = error["message"] as? String ?? String(localized: "Gemini Live returned an error.")
            fail(NSError(domain: "GeminiLive", code: 1, userInfo: [NSLocalizedDescriptionKey: message]))
            return
        }
        if let content = json["serverContent"] as? [String: Any] {
            if content["interrupted"] as? Bool == true {
                player.stop()
                if engine.isRunning { player.play() }
            }
            if let transcript = content["inputTranscription"] as? [String: Any],
               let text = transcript["text"] as? String, !text.isEmpty {
                Task { await update(String(localized: "You said: \(text.prefix(160))")) }
            }
            if let transcript = content["outputTranscription"] as? [String: Any],
               let text = transcript["text"] as? String, !text.isEmpty {
                Task { await update(String(text.prefix(160))) }
            }
            if let turn = content["modelTurn"] as? [String: Any],
               let parts = turn["parts"] as? [[String: Any]] {
                for part in parts {
                    if let inline = part["inlineData"] as? [String: Any],
                       let mime = inline["mimeType"] as? String, mime.hasPrefix("audio/pcm"),
                       let base64 = inline["data"] as? String, let data = Data(base64Encoded: base64) {
                        play(data)
                    }
                }
            }
        }
        if let toolCall = json["toolCall"] as? [String: Any],
           let calls = toolCall["functionCalls"] as? [[String: Any]],
           let call = calls.first {
            let identifier = call["id"] as? String ?? UUID().uuidString
            let name = call["name"] as? String ?? "phone_action"
            let action: PhoneAction
            do {
                action = try Self.action(from: call["args"] as? [String: Any] ?? [:])
                pendingToolCall = ToolCall(id: identifier, name: name)
            } catch {
                Task { await update(error.localizedDescription) }
                action = .finish
            }
            if let actionWaiter {
                self.actionWaiter = nil
                actionTimeout?.cancel()
                self.actionTimeout = nil
                actionWaiter.resume(returning: action)
            } else {
                queuedAction = action
            }
        }
    }

    private func startAudio() throws {
        guard !audioStarted else { return }
        try PhoneMic.activateShared(builtIn: true)
        audioSessionActivated = true
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat,
                                options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers])
        try session.setActive(true)
        let input = engine.inputNode
        let sourceFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: sourceFormat, to: inputPCMFormat) else {
            throw LiveError.invalidSetup
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: outputPCMFormat)
        guard let audioInput else { throw LiveError.invalidSetup }
        let forwarder = GeminiAudioForwarder(converter: converter, outputFormat: inputPCMFormat, output: audioInput)
        audioForwarder = forwarder
        input.installTap(onBus: 0, bufferSize: 1024, format: sourceFormat) { buffer, _ in
            forwarder.receive(buffer)
        }
        tapInstalled = true
        engine.prepare()
        try engine.start()
        player.play()
        audioStarted = true
    }

    private func play(_ data: Data) {
        let frameCount = data.count / MemoryLayout<Int16>.size
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: outputPCMFormat, frameCapacity: AVAudioFrameCount(frameCount)),
              let samples = buffer.int16ChannelData?.pointee else { return }
        buffer.frameLength = AVAudioFrameCount(frameCount)
        data.copyBytes(to: UnsafeMutableRawBufferPointer(start: samples, count: data.count))
        player.scheduleBuffer(buffer)
        if engine.isRunning, !player.isPlaying { player.play() }
    }

    private func send(_ value: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: value),
              let text = String(data: data, encoding: .utf8) else { return }
        outgoing?.yield(text)
    }

    private func fail(_ error: Error) {
        setupTimeout?.cancel()
        actionTimeout?.cancel()
        setupWaiter?.resume(throwing: error)
        actionWaiter?.resume(throwing: error)
        setupWaiter = nil
        actionWaiter = nil
        stop()
    }

    func stop() {
        guard !closed else { return }
        closed = true
        socketID += 1
        setupReady = false
        setupTimeout?.cancel()
        actionTimeout?.cancel()
        setupWaiter?.resume(throwing: CancellationError())
        actionWaiter?.resume(throwing: CancellationError())
        setupWaiter = nil
        actionWaiter = nil
        receiver?.cancel()
        writer?.cancel()
        audioWriter?.cancel()
        outgoing?.finish()
        audioInput?.finish()
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        audioForwarder = nil
        player.stop()
        if engine.isRunning { engine.stop() }
        audioStarted = false
        if audioSessionActivated {
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? session.setPreferredInput(nil)
            audioSessionActivated = false
        }
    }

    private static func setupMessage(model: String, goal: String) -> String {
        let modelName = model.hasPrefix("models/") ? model : "models/" + model
        let instructions = """
        You are a voice-first assistant supervising a short task on a portrait iPhone.
        The user can speak naturally at any time. Answer briefly with natural spoken audio.
        Use the current screenshot to ground every phone action. Use phone_action to request
        exactly one action at a time: tap a visible target with normalized coordinates,
        scroll, type at most 32 printable ASCII characters into a focused draft, wait while
        listening, or finish. Never purchase, submit, delete, change permissions, or handle
        secrets. Do not claim a requested action succeeded until a later screenshot verifies it.
        Initial task: \(goal)
        """
        let setup: [String: Any] = [
            "setup": [
                "model": modelName,
                "generationConfig": [
                    "responseModalities": ["AUDIO"],
                    "speechConfig": ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": "Aoede"]]]
                ],
                "systemInstruction": ["parts": [["text": instructions]]],
                "tools": [[
                    "functionDeclarations": [[
                        "name": "phone_action",
                        "description": "Perform one safe, supervised phone action or wait for the user.",
                        "parameters": [
                            "type": "OBJECT",
                            "properties": [
                                "action": ["type": "STRING", "enum": ["tap", "scroll_down", "scroll_up", "type", "wait", "finish"]],
                                "x": ["type": "NUMBER", "description": "Normalized horizontal tap coordinate from 0 to 1."],
                                "y": ["type": "NUMBER", "description": "Normalized vertical tap coordinate from 0 to 1."],
                                "text": ["type": "STRING", "description": "Up to 32 printable ASCII characters."]
                            ],
                            "required": ["action"]
                        ]
                    ]]
                ]],
                "realtimeInputConfig": [
                    "automaticActivityDetection": [
                        "disabled": false,
                        "endOfSpeechSensitivity": "END_SENSITIVITY_LOW",
                        "prefixPaddingMs": 300,
                        "silenceDurationMs": 800
                    ],
                    "activityHandling": "START_OF_ACTIVITY_INTERRUPTS"
                ],
                "inputAudioTranscription": [:],
                "outputAudioTranscription": [:]
            ]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: setup),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    private static func action(from args: [String: Any]) throws -> PhoneAction {
        switch args["action"] as? String {
        case "tap":
            guard let x = args["x"] as? Double, let y = args["y"] as? Double,
                  (0.02...0.98).contains(x), (0.06...0.94).contains(y) else {
                throw LiveError.invalidAction
            }
            return .tap(x: x, y: y)
        case "scroll_down":
            return .swipe(fromX: 0.5, fromY: 0.73, toX: 0.5, toY: 0.27, duration: 0.5)
        case "scroll_up":
            return .swipe(fromX: 0.5, fromY: 0.27, toX: 0.5, toY: 0.73, duration: 0.5)
        case "type":
            let action = PhoneAction.typeText(args["text"] as? String ?? "")
            guard action.inputValidationError == nil else { throw LiveError.invalidAction }
            return action
        case "wait":
            return .wait(seconds: 1)
        case "finish":
            return .finish
        default:
            throw LiveError.invalidAction
        }
    }

    private static func jpeg(_ png: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 768
              ] as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.68] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
