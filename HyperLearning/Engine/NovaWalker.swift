import Foundation

/// One step Zu-zu takes along an arrow.
struct Beat: Hashable {
    let arrow: GArrow
    let from: GCard
    let to: GCard
    /// +1 if `from` is going up at this point in the walk, -1 if going down.
    let fromSign: Double
    var toSign: Double { fromSign * arrow.effect.sign }
}

enum WalkOutcome: Equatable {
    case answered
    case deadEnd(cardId: String)
    case loop(cardId: String)
}

struct NovaWalk {
    let start: GCard
    let beats: [Beat]
    let outcome: WalkOutcome
}

/// Zu-zu's whole brain is the graph: it answers only by following arrows (I-3).
/// Strongest arrow first, up to 4 beats (spec guess 2).
enum NovaWalker {
    static func walk(from startId: String, in g: GraphSnapshot, maxBeats: Int = 4) -> NovaWalk? {
        guard let start = g.card(startId) else { return nil }
        var beats: [Beat] = []
        var visited: Set<String> = [start.id]
        var current = start
        var sign = 1.0

        while beats.count < maxBeats {
            let out = g.outgoing(current.id)
            if out.isEmpty {
                let outcome: WalkOutcome = current.isEnd ? .answered : .deadEnd(cardId: current.id)
                return NovaWalk(start: start, beats: beats, outcome: outcome)
            }
            guard let next = out.first(where: { !visited.contains($0.to) }) else {
                return NovaWalk(start: start, beats: beats, outcome: .loop(cardId: out[0].to))
            }
            guard let to = g.card(next.to) else { break }
            let beat = Beat(arrow: next, from: current, to: to, fromSign: sign)
            beats.append(beat)
            sign = beat.toSign
            visited.insert(to.id)
            current = to
        }
        return NovaWalk(start: start, beats: beats, outcome: .answered)
    }

    static func goes(_ sign: Double) -> String { sign > 0 ? "goes up" : "goes down" }

    static func introLine(_ walk: NovaWalk) -> String {
        "Let me play my brain from \(walk.start.text). Say \(walk.start.text) goes up."
    }

    /// The plain template wording for each beat. Used when the on-device model is off,
    /// and as the safe replacement whenever the model's wording fails the check.
    static func beatLine(_ b: Beat) -> String {
        "If \(b.from.text) \(goes(b.fromSign)), then \(b.to.text) \(goes(b.toSign))."
    }

    static func outcomeLine(_ walk: NovaWalk, in g: GraphSnapshot) -> String {
        switch walk.outcome {
        case .answered:
            return walk.beats.isEmpty ? "\(walk.start.text) is where it ends." : "That's as far as my arrows take me."
        case .deadEnd(let id):
            let name = g.name(id)
            return "Then I reach \(name), and I'm stuck. You haven't told me what \(name) raises or lowers."
        case .loop(let id):
            return "And that brings me back to \(g.name(id)). I'm going in a circle: that's a loop. Press Play to see what it does."
        }
    }

    static func summaryTemplate(_ walk: NovaWalk) -> String {
        guard let first = walk.beats.first, let last = walk.beats.last else { return "" }
        return "So when \(first.from.text) \(goes(first.fromSign)), \(last.to.text) ends up \(last.toSign > 0 ? "higher" : "lower")."
    }
}
