import Foundation
import AVFoundation

/// Two voices for the buyer test: Zu-zu and the buyer. Each line is spoken to the end before the next one starts.
/// Neural voices are Kokoro ("Heart" and "Michael"); if one isn't ready or fails, that line uses a Mac voice
/// and the result says so. Everything runs on this Mac.
@MainActor
final class CallVoices {
    enum Speaker { case zuzu, buyer }

    struct Spoken {
        /// Seconds from asking for the line to the first sound.
        var wait: Double
        var voice: String
        /// Why the neural voice wasn't used, when it was asked for.
        var problem: String?
    }

    static let buyerVoice = "am_michael"

    var neural = false {
        didSet { if neural { KokoroVoice.shared.prepare() } }
    }

    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    /// Bumped by stop, so a line that is still being made is dropped.
    private var generation = 0

    func stop() {
        generation += 1
        synth.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
    }

    /// Says one line and returns when it's finished or stopped.
    @discardableResult
    func say(_ text: String, as speaker: Speaker) async -> Spoken {
        stop()
        let mine = generation
        let line = text.replacingOccurrences(of: Agent.name, with: Agent.name.replacingOccurrences(of: "-", with: ""))
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        let start = Date()
        var problem: String?

        if neural {
            let id = speaker == .buyer ? Self.buyerVoice : KokoroVoice.voice
            if KokoroVoice.shared.state == .ready {
                do {
                    let wav = try await KokoroVoice.shared.wav(line, voice: id)
                    guard generation == mine else { return Spoken(wait: Date().timeIntervalSince(start), voice: id, problem: "stopped") }
                    let p = try AVAudioPlayer(data: wav)
                    player = p
                    let wait = Date().timeIntervalSince(start)
                    if p.play() {
                        while generation == mine, !Task.isCancelled, p.isPlaying { await pause(0.05) }
                        return Spoken(wait: wait, voice: "Kokoro \(id)", problem: nil)
                    }
                    problem = "the sound didn't play"
                } catch {
                    problem = error.localizedDescription
                }
            } else {
                problem = "the neural voice isn't ready (\(KokoroVoice.shared.statusText))"
            }
        }

        guard generation == mine else { return Spoken(wait: 0, voice: "none", problem: "stopped") }
        let voice = Self.macVoice(for: speaker)
        let u = AVSpeechUtterance(string: line)
        u.voice = voice
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        u.prefersAssistiveTechnologySettings = false
        synth.speak(u)
        // Speaking starts a moment after speak(); wait for it, then for the end.
        let asked = Date()
        while generation == mine, !Task.isCancelled, !synth.isSpeaking, Date().timeIntervalSince(asked) < 1.5 { await pause(0.02) }
        let wait = Date().timeIntervalSince(start)
        while generation == mine, !Task.isCancelled, synth.isSpeaking { await pause(0.05) }
        return Spoken(wait: wait, voice: "Mac voice \(voice?.name ?? "default")", problem: problem)
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    /// Zu-zu keeps the learner's Mac voice. The buyer gets a different one, of another gender when there is one.
    static func macVoice(for speaker: Speaker) -> AVSpeechSynthesisVoice? {
        let zuzu = NovaVoice.systemVoice
        guard speaker == .buyer else { return zuzu }
        let others = NovaVoice.macVoices.filter { $0.identifier != zuzu?.identifier && $0.name != zuzu?.name }
        return others.first { $0.gender != .unspecified && $0.gender != zuzu?.gender } ?? others.first ?? zuzu
    }
}
