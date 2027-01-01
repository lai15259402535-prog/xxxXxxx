import AVFoundation
import Observation
import Speech

@MainActor @Observable
final class GlideLocalVoice {
    private(set) var listening = false
    private(set) var transcript = ""
    private(set) var error = ""
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var tapInstalled = false
    @ObservationIgnored private var audioSessionActivated = false

    func start() async {
        stop()
        error = ""
        transcript = ""
        let authorization = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard authorization == .authorized else {
            error = String(localized: "Allow on-device speech recognition to dictate a command.")
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale.current),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            error = String(localized: "On-device speech recognition is unavailable for this language.")
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            error = String(localized: "Allow microphone access to dictate a command.")
            return
        }
        do {
            try PhoneMic.activate()
            audioSessionActivated = true
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = true
            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0),
                             block: Self.speechTap(request))
            tapInstalled = true
            engine.prepare()
            try engine.start()
            self.request = request
            listening = true
            task = recognizer.recognitionTask(with: request) { [weak self] result, failure in
                let text = result?.bestTranscription.formattedString
                let finished = result?.isFinal ?? false
                let description = failure?.localizedDescription
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let text { self.transcript = text }
                    if finished {
                        self.stopCapture()
                    } else if let description {
                        self.error = description
                        self.stop()
                    }
                }
            }
        } catch {
            stop()
            self.error = error.localizedDescription
        }
    }

    func stop() {
        request?.endAudio()
        task?.cancel()
        stopCapture()
    }

    private func stopCapture() {
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if engine.isRunning { engine.stop() }
        request = nil
        task = nil
        listening = false
        if audioSessionActivated {
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? session.setPreferredInput(nil)
            audioSessionActivated = false
        }
    }

    nonisolated private static func speechTap(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }
}
