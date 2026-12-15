import SwiftUI

/// "Play the graph" in the Library (Kole, 2026-12-14): Zu-zu speaks the book's thoughts in the order they were
/// made, first to last, and each one lights up on the turntable as it is said. It stays in the Library.
/// (The Workshop plays by the connections' direction instead: tap Zu-zu's face there.)
@MainActor
@Observable
final class LibraryPlayer {
    var activeId: String?
    var line = ""
    var isPlaying = false
    @ObservationIgnored private let voice = NovaVoice()
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Thoughts arrive oldest first. Library playback reads the thoughts only: creation order says nothing about cause.
    func play(_ thoughts: [(id: String, text: String)]) {
        stop()
        guard !thoughts.isEmpty else {
            say("I don't know anything about this book yet. Open it in the Workshop and add your first thought.")
            return
        }
        isPlaying = true
        task = Task { [weak self] in
            for (i, t) in thoughts.enumerated() {
                guard let self, !Task.isCancelled else { return }
                let spoken = NovaWalker.spoken(t.text)
                let sentence = i == 0 ? "I understand so far: \(spoken)." : "\(NovaWalker.capitalized(spoken))."
                withAnimation(.easeInOut(duration: 0.3)) { self.activeId = t.id }
                self.say(sentence)
                try? await Task.sleep(for: .seconds(NovaVoice.duration(sentence)))
            }
            guard let self, !Task.isCancelled else { return }
            let end = "That's everything you've taught me so far. Open the Workshop to hear how your thoughts connect."
            withAnimation { self.activeId = nil }
            self.say(end)
            try? await Task.sleep(for: .seconds(NovaVoice.duration(end)))
            guard !Task.isCancelled else { return }
            self.isPlaying = false
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        voice.stop()
        isPlaying = false
        activeId = nil
    }

    private func say(_ text: String) {
        line = text
        voice.speak(text)
    }
}
