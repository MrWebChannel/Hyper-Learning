import Foundation
import AVFoundation
import Observation

/// The voices of the buyer test: Zu-zu, the buyer, and a guide who gives the instructions. Each line is spoken to the end before the next one starts.
/// Neural voices are Kokoro. If one isn't ready or fails, that line uses a Mac voice, and `used` says so on screen.
/// Both kinds are made into sound first and then played, so the wave on screen can follow the real sound.
/// Everything runs on this Mac.
@MainActor
@Observable
final class CallVoices {
    enum Speaker: CaseIterable { case zuzu, buyer, guide }

    struct Choice: Identifiable, Hashable {
        let id: String
        let name: String
    }

    struct Spoken {
        /// Seconds from asking for the line to the first sound, with the hesitation before it.
        var wait: Double
        var voice: String
        /// Why the neural voice wasn't used, when it was asked for.
        var problem: String?
    }

    static let zuzuChoices = [Choice(id: "af_heart", name: "Heart"), Choice(id: "af_bella", name: "Bella"), Choice(id: "af_nicole", name: "Nicole")]
    static let buyerChoices = [Choice(id: "am_michael", name: "Michael"), Choice(id: "am_fenrir", name: "Fenrir"), Choice(id: "am_puck", name: "Puck")]

    /// British voices, so instructions don't sound like either side of the call.
    static let guideChoices = [Choice(id: "bf_emma", name: "Emma"), Choice(id: "bm_george", name: "George")]

    var neural = true
    var zuzuVoice = "af_heart"
    var buyerVoice = "am_michael"
    var guideVoice = "bf_emma"

    /// Who can be heard right now.
    private(set) var sounding: Speaker?
    /// The voice each speaker really used last, such as "Neural · Heart" or "Mac voice · Samantha".
    private(set) var used: [Speaker: String] = [:]

    @ObservationIgnored private let synth = AVSpeechSynthesizer()
    @ObservationIgnored private let maker = AVSpeechSynthesizer()
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var clip: SoundClip?
    /// Bumped by stop, so a line that is still being made is dropped.
    @ObservationIgnored private var generation = 0
    /// Neural voices that already made a line, so only the first call waits for them.
    @ObservationIgnored private var warmed: Set<String> = []

    private func neuralVoice(_ speaker: Speaker) -> String {
        switch speaker {
        case .zuzu: return zuzuVoice
        case .buyer: return buyerVoice
        case .guide: return guideVoice
        }
    }

    func stop() {
        generation += 1
        synth.stopSpeaking(at: .immediate)
        maker.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
        clip = nil
        sounding = nil
    }

    /// The slice of sound being heard now, for the wave.
    func wave() -> [Float] {
        guard let player, let clip else { return [] }
        return clip.window(at: player.currentTime)
    }

    /// Loads the neural voices before a call, so the first line isn't late and doesn't fall back to a Mac voice.
    /// Returns when they're ready or can't be used.
    func getReady(_ speakers: [Speaker]) async {
        guard neural else { return }
        KokoroVoice.shared.prepare()
        while KokoroVoice.shared.state == .loading, !Task.isCancelled { await pause(0.2) }
        guard KokoroVoice.shared.state == .ready else { return }
        for id in speakers.map(neuralVoice) where !warmed.contains(id) && !Task.isCancelled {
            if (try? await KokoroVoice.shared.wav("Hello.", voice: id)) != nil { warmed.insert(id) }
        }
    }

    /// Says one line and returns when it's finished or stopped.
    @discardableResult
    func say(_ text: String, as speaker: Speaker, tone: BuyerTone = .plain) async -> Spoken {
        stop()
        let mine = generation
        let line = text.replacingOccurrences(of: Agent.name, with: Agent.name.replacingOccurrences(of: "-", with: ""))
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        let start = Date()
        var problem: String?

        if neural {
            let id = neuralVoice(speaker)
            let choice = (Self.zuzuChoices + Self.buyerChoices + Self.guideChoices).first { $0.id == id }?.name ?? id
            if KokoroVoice.shared.state == .ready {
                do {
                    let wav = try await KokoroVoice.shared.wav(line, voice: id)
                    guard generation == mine else { return Self.stopped }
                    let wait = Date().timeIntervalSince(start)
                    if await play(wav, clip: SoundClip(wav: wav), as: speaker, tone: tone, voice: "Neural · \(choice)", mine) {
                        return Spoken(wait: wait + tone.pause, voice: "Neural · \(choice)", problem: nil)
                    }
                    problem = "the neural sound didn't play"
                } catch {
                    problem = error.localizedDescription
                }
            } else {
                problem = "the neural voice isn't ready (\(KokoroVoice.shared.statusText))"
            }
        }
        guard generation == mine else { return Self.stopped }

        let mac = Self.macVoice(for: speaker)
        let name = "Mac voice · \(mac?.name ?? "default")"
        if let made = await makeMacLine(line, voice: mac, mine) {
            guard generation == mine else { return Self.stopped }
            let wait = Date().timeIntervalSince(start)
            if await play(made.wav, clip: made, as: speaker, tone: tone, voice: name, mine) {
                return Spoken(wait: wait + tone.pause, voice: name, problem: problem)
            }
        }
        guard generation == mine else { return Self.stopped }

        // Last resort: let the Mac speak the line itself. It is heard, but there is no sound to draw.
        synth.speak(Self.utterance(line, voice: mac))
        let asked = Date()
        while generation == mine, !Task.isCancelled, !synth.isSpeaking, Date().timeIntervalSince(asked) < 1.5 { await pause(0.02) }
        guard generation == mine else { return Self.stopped }
        let wait = Date().timeIntervalSince(start)
        used[speaker] = name
        sounding = speaker
        while generation == mine, !Task.isCancelled, synth.isSpeaking { await pause(0.05) }
        if generation == mine { sounding = nil }
        return Spoken(wait: wait, voice: name, problem: problem)
    }

    private static let stopped = Spoken(wait: 0, voice: "", problem: "stopped")

    /// Plays one made line to its end. False if it couldn't start.
    private func play(_ wav: Data, clip made: SoundClip?, as speaker: Speaker, tone: BuyerTone, voice: String, _ mine: Int) async -> Bool {
        guard let p = try? AVAudioPlayer(data: wav) else { return false }
        // Changing the rate keeps the pitch, so he sounds slower or quicker, not deeper or higher.
        p.enableRate = true
        p.rate = tone.rate
        p.volume = tone.volume
        if tone.pause > 0 {
            await pause(tone.pause)
            guard generation == mine else { return true }
        }
        guard p.play() else { return false }
        player = p
        clip = made
        used[speaker] = voice
        sounding = speaker
        while generation == mine, !Task.isCancelled, p.isPlaying { await pause(0.05) }
        if generation == mine {
            sounding = nil
            player = nil
            clip = nil
        }
        return true
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    // MARK: Mac voices

    private static func utterance(_ line: String, voice: AVSpeechSynthesisVoice?) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: line)
        u.voice = voice
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        u.prefersAssistiveTechnologySettings = false
        return u
    }

    /// Makes a Mac voice's line as sound instead of playing it. Nil if the Mac gives nothing back.
    private func makeMacLine(_ line: String, voice: AVSpeechSynthesisVoice?, _ mine: Int) async -> SoundClip? {
        let catcher = SoundCatcher()
        maker.write(Self.utterance(line, voice: voice), toBufferCallback: SoundCatcher.callback(catcher))
        let asked = Date()
        while generation == mine, !Task.isCancelled {
            await pause(0.02)
            let now = catcher.progress
            if now.done { break }
            // Some voices never send the closing empty buffer: a short silence after sound means the end.
            if let last = now.last, Date().timeIntervalSince(last) > 0.6 { break }
            if now.last == nil, Date().timeIntervalSince(asked) > 3 { break }
        }
        guard generation == mine else { return nil }
        return catcher.clip
    }

    /// Zu-zu keeps the learner's Mac voice. The buyer gets a different one, of another gender when there is one,
    /// and the guide a third, with another accent when there is one.
    static func macVoice(for speaker: Speaker) -> AVSpeechSynthesisVoice? {
        let zuzu = NovaVoice.systemVoice
        if speaker == .zuzu { return zuzu }
        if speaker == .guide {
            let buyer = macVoice(for: .buyer)
            let left = NovaVoice.macVoices.filter { ![zuzu?.name, buyer?.name].contains($0.name) }
            let natural = left.filter { !NovaVoice.isMechanical($0) }
            return natural.first { $0.language != zuzu?.language } ?? natural.first ?? left.first ?? zuzu
        }
        let others = NovaVoice.macVoices.filter { $0.identifier != zuzu?.identifier && $0.name != zuzu?.name }
        let natural = others.filter { !NovaVoice.isMechanical($0) }
        func contrast(_ v: AVSpeechSynthesisVoice) -> Bool { v.gender != .unspecified && v.gender != zuzu?.gender }
        return natural.first(where: contrast) ?? natural.first ?? others.first(where: contrast) ?? others.first ?? zuzu
    }
}

/// Collects a Mac voice's sound as it's made. The speech engine calls back on its own thread, so a lock guards it.
final class SoundCatcher: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = []
    private var rate = 0.0
    private var last: Date?
    private var done = false

    /// Built outside the main actor, because the speech engine calls it on another thread.
    static func callback(_ catcher: SoundCatcher) -> AVSpeechSynthesizer.BufferCallback {
        { buffer in catcher.take(buffer) }
    }

    private func take(_ buffer: AVAudioBuffer) {
        guard let pcm = buffer as? AVAudioPCMBuffer else { return }
        let n = Int(pcm.frameLength), step = pcm.stride
        var piece: [Float] = []
        if n > 0 {
            if let f = pcm.floatChannelData {
                piece = (0..<n).map { f[0][$0 * step] }
            } else if let i = pcm.int16ChannelData {
                piece = (0..<n).map { Float(i[0][$0 * step]) / 32768 }
            }
        }
        lock.lock()
        defer { lock.unlock() }
        if n == 0 { done = true; return }
        samples.append(contentsOf: piece)
        rate = pcm.format.sampleRate
        last = Date()
    }

    var progress: (done: Bool, last: Date?) {
        lock.lock()
        defer { lock.unlock() }
        return (done, last)
    }

    var clip: SoundClip? {
        lock.lock()
        defer { lock.unlock() }
        guard !samples.isEmpty, rate > 0 else { return nil }
        return SoundClip(samples: samples, rate: rate)
    }
}
