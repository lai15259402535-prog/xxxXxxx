import AVFoundation
import NaturalLanguage
import Observation

/// Reads saved replies aloud in the car, where their text must not be shown.
@MainActor @Observable final class ReplyReader: NSObject {
    static let shared = ReplyReader()
    private(set) var reading: UUID?
    @ObservationIgnored private let voice = AVSpeechSynthesizer()
    @ObservationIgnored private var current: AVSpeechUtterance?
    @ObservationIgnored private var finished: (() -> Void)?

    override private init() {
        super.init()
        voice.delegate = self
        voice.usesApplicationAudioSession = true
    }

    /// The microphone must be off first, or the assistant would hear the reply.
    /// `then` runs once, when reading ends for any reason.
    func read(_ reply: SavedReply, then: @escaping () -> Void) {
        stop()
        do {
            try prepareOutput()
        } catch { then(); return }
        let utterance = AVSpeechUtterance(string:reply.note.text)
        utterance.voice = Self.language(of:reply.note.text).flatMap(AVSpeechSynthesisVoice.init(language:))
        current = utterance
        finished = then
        reading = reply.id
        voice.speak(utterance)
    }

    func speak(_ text: String) throws {
        stop()
        try prepareOutput()
        let utterance = AVSpeechUtterance(string:String(text.prefix(160)))
        utterance.voice = Self.language(of:text).flatMap(AVSpeechSynthesisVoice.init(language:))
        current = utterance
        voice.speak(utterance)
    }

    private func prepareOutput() throws {
        // Nothing is recording now, so changing the category can't stop music.
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playback,mode:.spokenAudio,options:[.duckOthers,.interruptSpokenAudioAndMixWithOthers])
        try audio.setActive(true)
    }

    func stop() {
        guard current != nil else { return }
        voice.stopSpeaking(at:.immediate)
        end()
    }

    private func end() {
        current = nil
        reading = nil
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
        let then = finished
        finished = nil
        then?()
    }

    private func ended(_ id: ObjectIdentifier) {
        // A late callback must not end the reply that replaced it.
        guard let current, ObjectIdentifier(current) == id else { return }
        end()
    }

    /// Voices use regions, while the recognizer names Chinese by its script.
    static func language(of text: String) -> String? {
        switch NLLanguageRecognizer.dominantLanguage(for:text) {
        case .simplifiedChinese: "zh-CN"
        case .traditionalChinese: "zh-TW"
        case let other: other?.rawValue
        }
    }
}

extension ReplyReader: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.ended(id) }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.ended(id) }
    }
}
