import Foundation

enum SimEnding: Equatable {
    case settles(beat: Int)
    case swings
    case runsAway([String])
    case stillMoving

    func sentence(in g: GraphSnapshot) -> String {
        switch self {
        case .settles(let beat):
            return "By beat \(beat) everything settles down."
        case .swings:
            return "Things swing back and forth. Somewhere there's a loop pulling against itself."
        case .runsAway(let ids):
            let names = ids.prefix(2).map { g.name($0) }.joined(separator: " and ")
            return "It runs away: \(names) maxes out and stays there."
        case .stillMoving:
            return "After ten beats it is still moving."
        }
    }
}

struct SimResult {
    let start: String
    let push: Effect
    /// Every card's meter (-1...1) at each beat; beat 0 is the push.
    let beats: [[String: Double]]
    let ending: SimEnding

    /// The cards that moved most by the end, start card first.
    func movers(in g: GraphSnapshot, limit: Int = 3) -> [String] {
        guard let last = beats.last else { return [start] }
        let others = last.filter { $0.key != start && abs($0.value) > 0.05 }
            .sorted { abs($0.value) > abs($1.value) }
            .map(\.key)
        return [start] + others.prefix(limit - 1)
    }
}

/// "What happens if?": a fuzzy cognitive map pulse (spec: "Simulation").
/// Each beat: meter = tanh(memory × own + Σ incoming meter × signed weight). The pushed card stays pushed.
/// memory = 0.5 is a tuning guess so plain chains settle while reinforcing loops run away.
enum Simulator {
    static let memory = 0.5

    static func run(start: String, push: Effect, in g: GraphSnapshot, maxBeats: Int = 10) -> SimResult {
        var state: [String: Double] = [:]
        for c in g.cards { state[c.id] = 0 }
        state[start] = push.sign
        var beats: [[String: Double]] = [state]
        var pinned: [String: Int] = [:]

        for beat in 1...maxBeats {
            var next = state
            for c in g.cards where c.id != start {
                let input = g.incoming(c.id).reduce(0.0) { sum, a in sum + (state[a.from] ?? 0) * a.weight }
                next[c.id] = tanh(memory * (state[c.id] ?? 0) + input)
            }
            var delta = 0.0
            for (id, v) in next { delta = max(delta, abs(v - (state[id] ?? 0))) }
            state = next
            beats.append(state)

            for c in g.cards where c.id != start {
                if abs(state[c.id] ?? 0) > 0.95 { pinned[c.id, default: 0] += 1 } else { pinned[c.id] = 0 }
            }
            let runaway = pinned.filter { $0.value >= 3 }.map(\.key)
            if !runaway.isEmpty {
                return SimResult(start: start, push: push, beats: beats, ending: .runsAway(runaway))
            }
            if delta < 0.01 {
                return SimResult(start: start, push: push, beats: beats, ending: .settles(beat: beat))
            }
        }
        let ending: SimEnding = swings(beats) ? .swings : .stillMoving
        return SimResult(start: start, push: push, beats: beats, ending: ending)
    }

    /// A card whose direction of change flips at least three times.
    static func swings(_ beats: [[String: Double]]) -> Bool {
        guard beats.count > 3, let ids = beats.first?.keys else { return false }
        for id in ids {
            var flips = 0
            var lastSign = 0.0
            for i in 1..<beats.count {
                let d = (beats[i][id] ?? 0) - (beats[i - 1][id] ?? 0)
                guard abs(d) > 0.02 else { continue }
                let s: Double = d > 0 ? 1 : -1
                if lastSign != 0 && s != lastSign { flips += 1 }
                lastSign = s
            }
            if flips >= 3 { return true }
        }
        return false
    }

    static func introLine(start: String, push: Effect, in g: GraphSnapshot) -> String {
        "What happens if \(g.name(start)) goes \(push == .raises ? "up" : "down")? Watch the meters."
    }

    /// Zu-zu's line for one beat: the two biggest moves.
    static func narrate(beat: Int, previous: [String: Double], current: [String: Double],
                        start: String, in g: GraphSnapshot) -> String {
        let moves = current.compactMap { entry -> (String, Double)? in
            let id = entry.key, v = entry.value
            guard id != start else { return nil }
            let d = v - (previous[id] ?? 0)
            return abs(d) > 0.05 ? (g.name(id), d) : nil
        }
        .sorted { abs($0.1) > abs($1.1) }
        .prefix(2)
        if moves.isEmpty { return "Beat \(beat): nothing much moves." }
        let parts = moves.map { "\($0.0) \($0.1 > 0 ? "fills" : "drains")" }
        return "Beat \(beat): " + parts.joined(separator: ", and ") + "."
    }
}
