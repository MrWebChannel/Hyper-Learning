import Foundation

/// Consilience Play, in the Office (Kole, 2026-12-17): play across the bridges.
/// The Workshop graphs (what the books argue), the Mirror graph (what it means to me) and the bridges between them
/// run as one graph through the same pulse (`Simulator`). Then, bridge by bridge: does the belief move the way the
/// bridge says the book's thought should move it? And do the values in My core hold? The loudest misalignment gets
/// Zu-zu's one question. Plain arithmetic, no AI in the result. The story layer (Studio) joins later.
enum ConsiliencePlay {

    /// A bridge is a connection from the book's thought to the belief, at medium strength.
    static func snapshot(cards: [CardRecord], arrows: [ArrowRecord], beliefs: [SelfCardRecord],
                         links: [MirrorLinkRecord], bridges: [BridgeRecord]) -> GraphSnapshot {
        let mirror = MirrorPlay.snapshot(thoughts: beliefs, links: links)
        let cardIds = Set(cards.map(\.id)), beliefIds = Set(beliefs.map(\.id))
        let bridgeArrows = bridges.filter { cardIds.contains($0.cardId) && beliefIds.contains($0.selfCardId) }.map { b in
            GArrow(id: b.id, from: b.cardId, to: b.selfCardId, effect: b.effect, strength: .medium,
                   page: 0, feeling: b.feeling, intensity: .basic)
        }
        return GraphSnapshot(cards: cards.map(\.gCard) + mirror.cards,
                             arrows: arrows.filter { cardIds.contains($0.fromCardId) && cardIds.contains($0.toCardId) }.map(\.gArrow)
                                + mirror.arrows + bridgeArrows)
    }

    /// How one bridge came out of the run.
    struct BridgeReading: Identifiable {
        let id: String
        let cardId: String
        let beliefId: String
        let effect: Effect
        let book: Double       // the book's thought, at the end
        let belief: Double     // the belief, at the end

        /// The way the bridge says the belief should move.
        var expected: Double { book * effect.sign }
        var aligned: Bool? {
            guard abs(book) > 0.05 else { return nil }                 // the book's side didn't move: nothing to judge
            guard abs(belief) > 0.05 else { return nil }
            return (expected > 0) == (belief > 0)
        }
        var size: Double { abs(book) + abs(belief) }
    }

    static func readings(_ state: [String: Double], bridges: [BridgeRecord], in g: GraphSnapshot) -> [BridgeReading] {
        bridges.filter { g.card($0.cardId) != nil && g.card($0.selfCardId) != nil }.map {
            BridgeReading(id: $0.id, cardId: $0.cardId, beliefId: $0.selfCardId, effect: $0.effect,
                          book: state[$0.cardId] ?? 0, belief: state[$0.selfCardId] ?? 0)
        }
    }

    enum Misalignment {
        case bridge(BridgeReading)
        case value(MirrorPlay.Tension)

        var size: Double {
            switch self {
            case .bridge(let r): return r.size
            case .value(let t): return t.size
            }
        }
    }

    /// The loudest misalignment: a bridge whose belief moves against the book, or a value in My core that drains.
    static func biggest(_ readings: [BridgeReading], tensions: [MirrorPlay.Tension]) -> Misalignment? {
        let bridgeOnes = readings.filter { $0.aligned == false }.map { Misalignment.bridge($0) }
        let coreOnes = tensions.compactMap { t -> Misalignment? in
            if case .coreDrains = t { return .value(t) }
            return nil
        }
        return (bridgeOnes + coreOnes).max { $0.size < $1.size }
    }

    /// The one question, as a template. The on-device model may reword it, never change its target.
    static func question(for m: Misalignment, start: String, in g: GraphSnapshot) -> (context: String, question: String) {
        switch m {
        case .bridge(let r):
            let book = g.name(r.cardId), belief = g.name(r.beliefId)
            let says = r.effect == .raises ? "backs" : "challenges"
            let bookMove = r.book > 0 ? "grows" : "fades"
            let beliefMove = r.belief > 0 ? "grows" : "fades"
            return ("When \u{201C}\(g.name(start))\u{201D} goes up, the book's \u{201C}\(book)\u{201D} \(bookMove). You said it \(says) your belief \u{201C}\(belief)\u{201D}, yet by the end your belief \(beliefMove).",
                    "What in your own beliefs pulls \u{201C}\(belief)\u{201D} the other way from the book, and which one would you change?")
        case .value(let t):
            if case .coreDrains(let v, _) = t {
                return ("When \u{201C}\(g.name(start))\u{201D} goes up, \(v.title.lowercased()) drains, and it's one of the values in your core.",
                        "If \(v.title.lowercased()) is at your core, why does following this book's argument wear it down?")
            }
            return ("", "")
        }
    }
}
