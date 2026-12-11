import AVFoundation

/// Zu-zu speaks with the on-device voice. No network.
final class NovaVoice {
    private let synth = AVSpeechSynthesizer()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
    }

    func speak(_ text: String) {
        synth.stopSpeaking(at: .immediate)
        // Say the agent's name smoothly ("Zu-zu" is written with a hyphen).
        let u = AVSpeechUtterance(string: text.replacingOccurrences(of: Agent.name, with: Agent.name.replacingOccurrences(of: "-", with: "")))
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        u.pitchMultiplier = 1.15
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        synth.speak(u)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
    }

    /// Rough time to say a line, so beats wait for Zu-zu to finish talking.
    static func duration(_ text: String) -> Double {
        let words = text.split(separator: " ").count
        return max(1.4, Double(words) * 0.36 + 0.4)
    }
}
