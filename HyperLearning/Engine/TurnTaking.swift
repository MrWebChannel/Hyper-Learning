import Foundation
import Observation

/// Puts one spoken line together from the recognizer's running results.
/// Apple's on-device recognizer can start its text again after a pause, which would lose everything said before it.
/// This keeps the earlier part and carries on.
struct SpokenText {
    private var kept: [String] = []
    private var current = ""
    /// The recognizer marked the current piece as complete, so different words next are a new piece.
    private var closed = false

    var text: String { (kept + [current]).filter { !$0.isEmpty }.joined(separator: " ") }

    mutating func hear(_ new: String, closes: Bool) {
        guard !new.isEmpty else { return }
        let n = Self.words(new), k = Self.words(kept.joined(separator: " "))
        if !k.isEmpty, n.count >= k.count, Array(n.prefix(k.count)) == k {
            kept = []                       // a full transcript after all, so nothing needs adding in front
        } else if startsAfresh(n) {
            kept.append(current)
        }
        current = new
        closed = closes
    }

    private func startsAfresh(_ n: [String]) -> Bool {
        let o = Self.words(current)
        guard !o.isEmpty else { return false }
        let shared = zip(o, n).prefix { $0 == $1 }.count
        if closed { return shared * 2 < o.count }
        // Without the mark, only a clear drop counts, because the recognizer also corrects its first words as it goes.
        return shared == 0 && o.count >= 3 && n.count * 2 <= o.count
    }

    private static func words(_ s: String) -> [String] {
        s.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
    }
}

/// When a pause means "your turn". A pause to think isn't the end of a turn, least of all in a second language.
enum TurnRule {
    /// Words people stop on while they look for the next one.
    private static let unfinished: Set<String> = [
        "and", "but", "or", "so", "because", "if", "when", "that", "which", "the", "a", "an", "to", "of", "with", "for", "from",
        "um", "uh", "er", "erm", "hmm", "like", "your", "my", "our", "their", "is", "are", "was", "i", "we", "they", "very", "can", "will"
    ]

    static func soundsUnfinished(_ text: String) -> Bool {
        let last = text.lowercased().split { !$0.isLetter && $0 != "'" }.last.map(String.init) ?? ""
        return unfinished.contains(last)
    }

    /// Seconds of quiet before the line is sent. Twice as long when the last word leaves the sentence open.
    static func quiet(after text: String, wait: Double) -> Double { soundsUnfinished(text) ? wait * 2 : wait }
}

/// Hands-free turns: opens the microphone when it's the learner's turn and sends the line after a quiet moment.
@MainActor
@Observable
final class TurnTaker {
    /// Seconds of quiet that end a turn.
    var wait = 2.5
    /// The microphone is the learner's until the line is sent.
    private(set) var on = false
    private(set) var heard = ""
    /// 1 when they've just spoken, falling to 0 when the line is sent. Nil while nothing is counting.
    private(set) var left: Double?
    /// "Let me think": nothing is sent until they speak again or press Done.
    private(set) var holding = false

    @ObservationIgnored private let field = UUID()
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var lastWord = Date()
    /// When Done was pressed. The recognizer runs a little behind, so the last words get a moment to arrive.
    @ObservationIgnored private var doneAt: Date?
    @ObservationIgnored private var send: ((String, String) -> Void)?
    /// Bumped on every start and stop, so late words from an old turn are dropped.
    @ObservationIgnored private var turn = 0

    /// `send` gets the line and a note on how the turn ended.
    func listen(send: @escaping (String, String) -> Void) {
        stop()
        self.send = send
        heard = ""
        on = true
        let mine = turn
        VoiceInput.shared.errorText = nil
        job = Task {
            var opened = Date.distantPast
            var quickEnds = 0
            while mine == turn, !Task.isCancelled {
                if VoiceInput.shared.isIdle {
                    if VoiceInput.shared.errorText != nil { stop(); return }
                    // The recognizer gives up after a long silence, so it's opened again. If it keeps ending at once, something is wrong.
                    quickEnds = Date().timeIntervalSince(opened) < 1.5 ? quickEnds + 1 : 0
                    if quickEnds >= 4 {
                        VoiceInput.shared.errorText = "The microphone keeps closing. Hold the mic to talk, or type."
                        stop()
                        return
                    }
                    opened = Date()
                    VoiceInput.shared.start(field: field, base: heard) { text in
                        MainActor.assumeIsolated { self.take(text, mine) }
                    }
                }
                count()
                try? await Task.sleep(for: .seconds(0.1))
            }
        }
    }

    private func take(_ text: String, _ mine: Int) {
        guard mine == turn, text != heard else { return }
        heard = text
        lastWord = Date()
        holding = false
    }

    private func count() {
        if let doneAt {
            if Date().timeIntervalSince(doneAt) >= 0.6 { finish("Sent with Done.") }
            return
        }
        guard !heard.isEmpty, !holding else { left = nil; return }
        let limit = TurnRule.quiet(after: heard, wait: wait)
        let quiet = Date().timeIntervalSince(lastWord)
        left = max(0, 1 - quiet / limit)
        if quiet >= limit { finish(String(format: "Sent after %.1f s of quiet.", quiet)) }
    }

    func think() {
        holding = true
        left = nil
    }

    func done() {
        guard on, !heard.isEmpty, doneAt == nil else { return }
        doneAt = Date()
    }

    private func finish(_ how: String) {
        guard on, !heard.isEmpty else { return }
        let line = heard, send = send
        stop()
        send?(line, how)
    }

    func stop() {
        turn += 1
        job?.cancel()
        job = nil
        if on { VoiceInput.shared.cancel() }
        on = false
        left = nil
        holding = false
        doneAt = nil
        send = nil
    }
}
