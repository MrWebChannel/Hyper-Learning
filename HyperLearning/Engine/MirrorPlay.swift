import Foundation

/// Mirror Play: "do my values hold together?" (Kole, 2026-12-17: Mirror Play meters are Schwartz values).
/// The meaning graph runs through the same pulse as the Workshop (`Simulator`), then every connection that
/// carries a Schwartz value adds to that value's meter: how active its source thought is × its strength,
/// plus if the connection serves the value, minus if it works against it. Plain arithmetic, no AI,
/// so the same graph always gives the same meters. Zu-zu only words the one question.
enum MirrorPlay {

    /// The meaning graph as the engine's plain structs. Thoughts have no page: the Mirror is about you, not the PDF.
    static func snapshot(thoughts: [SelfCardRecord], links: [MirrorLinkRecord]) -> GraphSnapshot {
        let ids = Set(thoughts.map(\.id))
        return GraphSnapshot(
            cards: thoughts.map { GCard(id: $0.id, text: $0.text, page: 0, isEnd: false) },
            arrows: links.filter { ids.contains($0.fromId) && ids.contains($0.toId) }.map { l in
                GArrow(id: l.id, from: l.fromId, to: l.toId, effect: l.effect, strength: l.strength,
                       page: 0, feeling: l.feeling, intensity: l.intensity, tags: l.value.map { [$0] } ?? [])
            })
    }

    /// The ten Schwartz values, in circle order (neighbours sit next to each other on Schwartz's circle).
    static let circle: [ValueFoundation] = [.selfDirection, .stimulation, .hedonism, .achievement, .power,
                                           .security, .conformity, .tradition, .benevolence, .universalism]

    /// Pairs that sit across Schwartz's circle and usually pull against each other
    /// (openness to change vs conservation, self-enhancement vs self-transcendence).
    static let opposites: [(ValueFoundation, ValueFoundation)] = [
        (.selfDirection, .conformity), (.selfDirection, .tradition), (.selfDirection, .security),
        (.stimulation, .security), (.stimulation, .conformity), (.stimulation, .tradition),
        (.hedonism, .conformity), (.hedonism, .tradition),
        (.achievement, .benevolence), (.achievement, .universalism),
        (.power, .universalism), (.power, .benevolence)
    ]

    /// One value's meter at one beat, and the pushes behind it.
    struct ValueReading {
        var serve: Double = 0       // sum of pushes that serve the value
        var against: Double = 0     // sum of pushes that work against it (negative)
        var meter: Double { tanh(serve + against) }
    }

    /// The value meters for one beat of the run.
    static func readings(_ state: [String: Double], in g: GraphSnapshot) -> [ValueFoundation: ValueReading] {
        var out: [ValueFoundation: ValueReading] = [:]
        for a in g.arrows {
            guard let tag = a.tags.first, tag.foundation.framework == .schwartz else { continue }
            let push = (state[a.from] ?? 0) * a.strength.weight * (tag.upholds ? 1 : -1)
            var r = out[tag.foundation] ?? ValueReading()
            if push >= 0 { r.serve += push } else { r.against += push }
            out[tag.foundation] = r
        }
        return out
    }

    static func meters(_ state: [String: Double], in g: GraphSnapshot) -> [ValueFoundation: Double] {
        readings(state, in: g).mapValues(\.meter)
    }

    /// Where the values don't hold together, loudest first.
    enum Tension {
        /// Two values across the circle both fill.
        case opposed(ValueFoundation, ValueFoundation, Double)
        /// One value is served and worked against at the same time.
        case split(ValueFoundation, Double)
        /// A value in My core drains.
        case coreDrains(ValueFoundation, Double)

        var size: Double {
            switch self {
            case .opposed(_, _, let s), .split(_, let s), .coreDrains(_, let s): return s
            }
        }
    }

    /// `core` = the Schwartz values the learner put in My core (confirmed tags on core thoughts).
    static func tensions(final state: [String: Double], in g: GraphSnapshot, core: Set<ValueFoundation>) -> [Tension] {
        let r = readings(state, in: g)
        var out: [Tension] = []
        for (a, b) in opposites {
            let ma = r[a]?.meter ?? 0, mb = r[b]?.meter ?? 0
            if ma > 0.2 && mb > 0.2 { out.append(.opposed(a, b, ma * mb)) }
        }
        for (v, reading) in r where reading.serve > 0.2 && reading.against < -0.2 {
            out.append(.split(v, min(reading.serve, -reading.against)))
        }
        for v in core {
            let m = r[v]?.meter ?? 0
            if m < -0.15 { out.append(.coreDrains(v, -m + 0.5)) }     // a core value draining matters most
        }
        return out.sorted { $0.size > $1.size }
    }

    /// The links (as "A → B") behind a value, for the question's context.
    static func linksCarrying(_ v: ValueFoundation, in g: GraphSnapshot, serving: Bool? = nil) -> [String] {
        g.arrows.filter { a in
            guard let t = a.tags.first, t.foundation == v else { return false }
            return serving == nil || t.upholds == serving!
        }.map { "\u{201C}\(g.name($0.from))\u{201D} to \u{201C}\(g.name($0.to))\u{201D}" }
    }

    /// The one question, as a template. The on-device model may reword it (draftQuestion), never change its target.
    static func question(for t: Tension, start: String, push: Effect, in g: GraphSnapshot) -> (context: String, question: String) {
        let what = "When \u{201C}\(g.name(start))\u{201D} goes \(push == .raises ? "up" : "down")"
        switch t {
        case .opposed(let a, let b, _):
            return ("\(what), your thoughts serve both \(a.title.lowercased()) (\(a.gloss)) and \(b.title.lowercased()) (\(b.gloss)). Those two usually pull against each other.",
                    "When \(a.title.lowercased()) and \(b.title.lowercased()) both call on you, which one gives way, and how do you know?")
        case .split(let v, _):
            let serve = linksCarrying(v, in: g, serving: true).first ?? "one connection"
            let against = linksCarrying(v, in: g, serving: false).first ?? "another"
            return ("\(what), \(serve) serves \(v.title.lowercased()), but \(against) works against it.",
                    "How can \(v.title.lowercased()) matter to you in one place and get pushed aside in another?")
        case .coreDrains(let v, _):
            return ("\(what), \(v.title.lowercased()) drains, and it's one of the values in your core.",
                    "If \(v.title.lowercased()) is at your core, what would you change so it doesn't drain when \(g.name(start)) moves?")
        }
    }

    /// Zu-zu's line for one beat: the value that moved most.
    static func narrate(beat: Int, previous: [ValueFoundation: Double], current: [ValueFoundation: Double]) -> String {
        let moves = current.map { ($0.key, $0.value - (previous[$0.key] ?? 0)) }
            .filter { abs($0.1) > 0.05 }
            .sorted { abs($0.1) > abs($1.1) }
            .prefix(2)
        if moves.isEmpty { return "Beat \(beat): your values hold steady." }
        let parts = moves.map { "\($0.0.title) \($0.1 > 0 ? "fills" : "drains")" }
        return "Beat \(beat): " + parts.joined(separator: ", and ") + "."
    }
}
