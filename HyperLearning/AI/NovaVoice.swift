import AVFoundation

/// Zu-zu speaks with an on-device voice. No network.
/// It uses the best English voice installed on the Mac (Premium, then Enhanced, then the rest), at a natural pitch,
/// unless the learner picked one. Better voices: System Settings → Accessibility → Spoken Content →
/// System Voice → Manage Voices, then download a Premium or Enhanced English voice.
final class NovaVoice {
    private let synth = AVSpeechSynthesizer()
    static let chosenKey = "zuzuVoiceId"

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
    }

    /// English voices worth offering, best first. Novelty voices (Bells, Bubbles…) are left out.
    static var choices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { a, b in
                if a.quality != b.quality { return rank(a.quality) > rank(b.quality) }
                if a.language.hasPrefix("en-US") != b.language.hasPrefix("en-US") { return a.language.hasPrefix("en-US") }
                return a.name < b.name
            }
    }

    private static func rank(_ q: AVSpeechSynthesisVoiceQuality) -> Int {
        switch q {
        case .premium: return 3
        case .enhanced: return 2
        default: return 1
        }
    }

    static func qualityLabel(_ v: AVSpeechSynthesisVoice) -> String {
        switch v.quality {
        case .premium: return "Premium"
        case .enhanced: return "Enhanced"
        default: return "Basic"
        }
    }

    /// The learner's pick if it is still installed, otherwise the best installed voice.
    static var current: AVSpeechSynthesisVoice? {
        let id = UserDefaults.standard.string(forKey: chosenKey) ?? ""
        if !id.isEmpty, let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        return choices.first ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    static func choose(_ v: AVSpeechSynthesisVoice) {
        UserDefaults.standard.set(v.identifier, forKey: chosenKey)
    }

    func speak(_ text: String) {
        synth.stopSpeaking(at: .immediate)
        // Say the agent's name smoothly ("Zu-zu" is written with a hyphen).
        let u = AVSpeechUtterance(string: text.replacingOccurrences(of: Agent.name, with: Agent.name.replacingOccurrences(of: "-", with: "")))
        u.voice = Self.current
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        u.pitchMultiplier = 1.0
        u.prefersAssistiveTechnologySettings = false
        synth.speak(u)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
    }

    /// Rough time to say a line, so beats wait for Zu-zu to finish talking.
    static func duration(_ text: String) -> Double {
        let words = text.split(separator: " ").count
        return max(1.4, Double(words) * 0.38 + 0.4)
    }
}
