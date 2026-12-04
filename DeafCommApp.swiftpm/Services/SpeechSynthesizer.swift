import Foundation
import AVFoundation

@MainActor
final class SpeechSynthesizer: NSObject, ObservableObject {
    @Published private(set) var isSpeaking = false
    @Published private(set) var currentText = ""
    @Published private(set) var spokenRange: NSRange?

    private let synth = AVSpeechSynthesizer()
    private var currentID: ObjectIdentifier?

    override init() {
        super.init()
        synth.delegate = self
    }

    func speak(_ text: String, rate: Float, voiceID: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        AudioSessionManager.activate()

        let utterance = AVSpeechUtterance(string: t)
        utterance.voice = Self.voice(for: voiceID)
        utterance.rate = min(max(rate, 0.45), 0.55)
        utterance.prefersAssistiveTechnologySettings = false

        currentID = ObjectIdentifier(utterance)
        currentText = t
        spokenRange = nil
        isSpeaking = true
        synth.speak(utterance)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
        isSpeaking = false
        spokenRange = nil
    }

    static func japaneseVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "ja-JP" }
            .sorted { $0.quality.rawValue > $1.quality.rawValue }
    }

    static func voice(for identifier: String) -> AVSpeechSynthesisVoice? {
        if !identifier.isEmpty, let v = AVSpeechSynthesisVoice(identifier: identifier) { return v }
        return AVSpeechSynthesisVoice(language: "ja-JP")
    }

    private func finished(_ id: ObjectIdentifier) {
        guard id == currentID else { return }
        isSpeaking = false
        spokenRange = nil
    }
}

extension SpeechSynthesizer: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard id == self.currentID else { return }
            self.spokenRange = characterRange
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }
}
