import AVFoundation
import UIKit
import FluidAudio

/// Zu-zu's voice. Everything runs on this Mac; what Zu-zu says is never sent anywhere.
///
/// Three kinds of voice, picked in the voice menu beside Zu-zu:
/// - **Kokoro** (Kokoro-82M, Apache-2.0, through FluidAudio, Apache-2.0): one neural voice, "Heart". The model
///   (about 150 MB) downloads once from Hugging Face the first time it's chosen. Until it is ready, and if it
///   ever fails, Zu-zu uses the Mac voice.
/// - **Your Personal Voice** (Apple): your own voice, made in System Settings → Accessibility → Personal Voice.
///   The app asks permission to use it.
/// - **Mac voices**: the English voices installed on this Mac, Premium and Enhanced first.
@MainActor
final class NovaVoice {
    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    /// Bumped by every speak and stop, so a Kokoro line that finishes late never talks over a newer one.
    private var generation = 0

    nonisolated static let chosenKey = "zuzuVoiceId"
    nonisolated static let kokoroId = "kokoro.af_heart"

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        if Self.chosenId == Self.kokoroId { KokoroVoice.shared.prepare() }
    }

    // MARK: Choosing

    static var chosenId: String { UserDefaults.standard.string(forKey: chosenKey) ?? "" }

    static func choose(id: String) {
        UserDefaults.standard.set(id, forKey: chosenKey)
        if id == kokoroId { KokoroVoice.shared.prepare() }
    }

    /// Your Personal Voice, once you've made one and allowed the app to use it.
    static var personalVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.voiceTraits.contains(.isPersonalVoice) }
    }

    /// Installed English Mac voices worth offering, best first. Novelty voices (Bells, Bubbles…) are left out.
    static var macVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice)
                && !$0.voiceTraits.contains(.isPersonalVoice) }
            .sorted { a, b in
                // The old robotic voices sort to the top by name (Eddy, Flo…), so they go last (Kole, v0.1.47).
                if isMechanical(a) != isMechanical(b) { return !isMechanical(a) }
                if a.quality != b.quality { return rank(a.quality) > rank(b.quality) }
                if a.language.hasPrefix("en-US") != b.language.hasPrefix("en-US") { return a.language.hasPrefix("en-US") }
                return a.name < b.name
            }
    }

    /// Apple's older rule-based voices (Eddy, Flo, Fred…). They sound robotic and much alike.
    static func isMechanical(_ v: AVSpeechSynthesisVoice) -> Bool {
        let id = v.identifier.lowercased()
        return id.contains("eloquence") || id.contains("speech.synthesis.voice")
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

    /// The system voice: the learner's pick if it is a system voice that is still there, otherwise the best Mac voice.
    static var systemVoice: AVSpeechSynthesisVoice? {
        let id = chosenId
        if !id.isEmpty, id != kokoroId, let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        return macVoices.first ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    /// What the menu's button says.
    static var currentName: String {
        if chosenId == kokoroId { return "Kokoro" }
        return systemVoice?.name ?? "Voice"
    }

    // MARK: Personal Voice

    static var personalAllowed: Bool { AVSpeechSynthesizer.personalVoiceAuthorizationStatus == .authorized }

    /// Asks once; after that the answer lives in System Settings → Privacy & Security.
    static func requestPersonalVoice(_ done: @escaping @MainActor (Bool) -> Void) {
        AVSpeechSynthesizer.requestPersonalVoiceAuthorization { status in
            Task { @MainActor in
                if status == .authorized, let v = personalVoices.first {
                    choose(id: v.identifier)
                    done(true)
                } else {
                    done(false)
                }
            }
        }
    }

    /// Best effort: opens System Settings at Accessibility, where Personal Voice lives.
    /// Apple publishes no link straight to the Personal Voice page, so the menu also shows the steps.
    static func openPersonalVoiceSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?PersonalVoice",
            "x-apple.systempreferences:com.apple.Accessibility-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.universalaccess",
        ].compactMap(URL.init(string:))
        open(candidates[...])
    }

    private static func open(_ urls: ArraySlice<URL>) {
        guard let url = urls.first else { return }
        UIApplication.shared.open(url) { opened in
            if !opened { Task { @MainActor in open(urls.dropFirst()) } }
        }
    }

    static let personalVoiceSteps = "System Settings → Accessibility → Personal Voice: create one, then turn on \"Allow applications to request to use\"."

    // MARK: Speaking

    func speak(_ text: String) {
        stop()
        // Say the agent's name smoothly ("Zu-zu" is written with a hyphen).
        let line = text.replacingOccurrences(of: Agent.name, with: Agent.name.replacingOccurrences(of: "-", with: ""))
        if Self.chosenId == Self.kokoroId, KokoroVoice.shared.state == .ready {
            let mine = generation
            Task { [weak self] in
                let wav = await KokoroVoice.shared.synthesize(line)
                guard let self, self.generation == mine else { return }
                if let wav, let p = try? AVAudioPlayer(data: wav) {
                    self.player = p
                    p.play()
                } else {
                    self.speakWithSystem(line)       // fall back for this line
                }
            }
            return
        }
        speakWithSystem(line)
    }

    private func speakWithSystem(_ line: String) {
        let u = AVSpeechUtterance(string: line)
        u.voice = Self.systemVoice
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        u.pitchMultiplier = 1.0
        u.prefersAssistiveTechnologySettings = false
        synth.speak(u)
    }

    func stop() {
        generation += 1
        synth.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
    }

    /// Rough time to say a line, so beats wait for Zu-zu to finish talking.
    nonisolated static func duration(_ text: String) -> Double {
        let words = text.split(separator: " ").count
        // Kokoro first renders the line (a fraction of a second), so leave it a little longer.
        let render = UserDefaults.standard.string(forKey: chosenKey) == kokoroId ? 0.6 : 0
        return max(1.4, Double(words) * 0.38 + 0.4) + render
    }
}

/// Kokoro-82M on this Mac, one voice ("af_heart"), through FluidAudio's Core ML pipeline.
/// Downloads about 150 MB once (Hugging Face, FluidInference/kokoro-82m-coreml), then runs offline.
@MainActor
@Observable
final class KokoroVoice {
    static let shared = KokoroVoice()
    static let voice = "af_heart"

    enum State: Equatable { case notLoaded, loading, ready, failed(String) }
    private(set) var state: State = .notLoaded

    /// The base chain without the folded Neural Engine generator: the smallest download (~150 MB, not ~700 MB).
    @ObservationIgnored private let manager = KokoroAneManager(version: .v3, foldedGenerator: false)

    var statusText: String {
        switch state {
        case .notLoaded: return "downloads about 150 MB once"
        case .loading: return "downloading…"
        case .ready: return "ready"
        case .failed: return "couldn't load, using the Mac voice"
        }
    }

    func prepare() {
        guard state != .loading, state != .ready else { return }
        state = .loading
        Task {
            do {
                try await manager.initialize(preloadVoices: [Self.voice])
                state = .ready
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func synthesize(_ text: String) async -> Data? {
        guard state == .ready else { return nil }
        return try? await manager.synthesize(text: text, voice: Self.voice)
    }

    /// A line in another Kokoro voice (the buyer test). A voice other than Heart downloads the first time it's used.
    /// Throws, so the test can show why a voice didn't work.
    func wav(_ text: String, voice: String) async throws -> Data {
        try await manager.synthesize(text: text, voice: voice)
    }
}
