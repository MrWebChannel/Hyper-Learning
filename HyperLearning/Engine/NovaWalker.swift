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

    // MARK: Speaking the learner's thoughts (rules doc: Zu-zu's panel)

    /// A thought in Zu-zu's voice: the learner's "I" becomes "you", and the first letter is lowered so it can sit
    /// inside a sentence. "I established boundaries" → "you established boundaries".
    static func spoken(_ thought: String) -> String {
        let swaps: [String: String] = ["i": "you", "me": "you", "my": "your", "mine": "yours", "myself": "yourself",
                                       "i'm": "you're", "i've": "you've", "i'd": "you'd", "i'll": "you'll",
                                       "we": "you", "us": "you", "our": "your", "ours": "yours", "ourselves": "yourselves"]
        var words: [String] = []
        for w in thought.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ") {
            var core = String(w)
            var trail = ""
            while let l = core.last, l.isPunctuation { trail = String(l) + trail; core.removeLast() }
            if let swap = swaps[core.lowercased().replacingOccurrences(of: "’", with: "'")] {
                words.append(swap + trail)
            } else {
                words.append(String(w))
            }
        }
        var out = words.joined(separator: " ")
        while let last = out.last, ".!;:".contains(last) { out.removeLast() }
        // Lower the first letter unless the first word looks like a name or acronym ("HR", "Bolman").
        if let first = words.first, first.count > 1, first.dropFirst().allSatisfy({ $0.isLowercase || !$0.isLetter }) {
            out = out.prefix(1).lowercased() + out.dropFirst()
        }
        return out
    }

    static func capitalized(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    /// Does a thought read as a whole clause ("you felt trapped", "the rent doubled") rather than a thing
    /// ("a better menu", "listening to the regulars")? Rough: a common verb, or a word ending in -ed after the first.
    static func isClause(_ thought: String) -> Bool {
        let words = thought.lowercased().split(separator: " ").map { String($0).trimmingCharacters(in: .punctuationCharacters) }
        guard words.count >= 2 else { return false }
        let verbs: Set<String> = ["was", "were", "is", "are", "am", "felt", "feel", "feels", "had", "has", "have", "did", "got",
                                  "went", "made", "can", "could", "will", "would", "should", "must"]
        return words.contains { verbs.contains($0) } || words.dropFirst().contains { $0.count > 3 && $0.hasSuffix("ed") }
    }

    /// The plain wording for one connection, used when the on-device model is off or its pieces fail a check.
    /// Clause-shaped thoughts read as "Because the city planned to sell the lot, you were worried." (v0.1.29 self-test:
    /// "…, and that leads strongly to: you were worried" was clunky.)
    static func templateLink(_ fact: LinkFact) -> String {
        let from = fact.from, to = fact.to
        let line: String
        switch fact.effect {
        case .raises:
            if isClause(to) {
                let cause = isClause(from) ? from : "of " + from
                line = (fact.strength == .low ? "Partly because " : "Because ") + cause + ", " + to
            } else {
                let push = fact.strength == .low ? "nudges toward" : fact.strength == .high ? "strongly leads to" : "leads to"
                line = capitalized(from) + " " + push + " " + to
            }
        case .lowers:
            let much = fact.strength == .high ? "much " : fact.strength == .low ? "a little " : ""
            if isClause(to) {
                let cause = isClause(from) ? from : "of " + from
                line = "Because " + cause + ", it's " + much + "less likely that " + to
            } else {
                let push = fact.strength == .low ? "works a little against" : fact.strength == .high ? "works strongly against" : "works against"
                line = capitalized(from) + " " + push + " " + to
            }
        }
        return line + "." + valueAndFeeling(fact)
    }

    /// The app's own words for a connection's value and feeling, added after the push sentence.
    /// The model never words these (v0.1.24 self-test: it copied an example's reason and invented reasons).
    static func valueAndFeeling(_ fact: LinkFact) -> String {
        var out = ""
        if let v = fact.value {
            out += v.upholds ? " That's about \(v.foundation.title.lowercased()): \(v.foundation.gloss)."
                             : " That works against \(v.foundation.title.lowercased()): \(v.foundation.gloss)."
        }
        if let f = fact.feeling { out += " It felt like \(f.label.lowercased())." }
        return out
    }

    /// The facts for one connection, as Zu-zu may say them.
    static func fact(_ a: GArrow, in g: GraphSnapshot) -> LinkFact {
        LinkFact(from: spoken(g.name(a.from)), to: spoken(g.name(a.to)), effect: a.effect, strength: a.strength,
                 feeling: a.feeling, value: a.tags.first)
    }

    /// Workshop order (Kole): follow the connections' direction. Start at thoughts nothing points into, oldest first;
    /// follow each chain, and when two paths meet, finish both before going on from the meeting point.
    /// Connections in a circle come last, oldest first. Thoughts and connections arrive oldest first.
    static func understandingOrder(_ g: GraphSnapshot) -> [GArrow] {
        var done: Set<String> = []
        var order: [GArrow] = []
        func follow(_ id: String) {
            for a in g.arrows where a.from == id && !done.contains(a.id) {
                done.insert(a.id)
                order.append(a)
                if g.arrows.filter({ $0.to == a.to }).allSatisfy({ done.contains($0.id) }) { follow(a.to) }
            }
        }
        let roots = g.cards.filter { c in !g.arrows.contains { $0.to == c.id } && g.arrows.contains { $0.from == c.id } }
        for r in roots { follow(r.id) }
        for a in g.arrows where !done.contains(a.id) {
            done.insert(a.id)
            order.append(a)
            follow(a.to)
        }
        return order
    }

    /// Thoughts that something points into but that lead nowhere, and the learner hasn't marked as an end.
    static func deadEnds(_ g: GraphSnapshot) -> [GCard] {
        g.cards.filter { c in !c.isEnd && g.arrows.contains { $0.to == c.id } && !g.arrows.contains { $0.from == c.id } }
    }

    /// How a connection sits in the walk, so the app (not the model) picks the joining words.
    static func joiner(for a: GArrow, previous: GArrow?, spokenSoFar: [GArrow], in g: GraphSnapshot) -> String {
        let intoSame = spokenSoFar.filter { $0.to == a.to }
        if let other = intoSame.first {
            return other.effect == a.effect ? "Also, " : "On the other side, "
        }
        if let previous, previous.to == a.from { return "In turn, " }
        return ""
    }

    /// When two or more connections meet at one thought carrying different values, Zu-zu says so (a consilience cue).
    static func valueMeeting(at id: String, in g: GraphSnapshot) -> String? {
        let values = g.incoming(id).compactMap { $0.tags.first?.foundation }
        let distinct = values.reduce(into: [ValueFoundation]()) { if !$0.contains($1) { $0.append($1) } }
        guard distinct.count >= 2 else { return nil }
        return "So two paths meet at \(spoken(g.name(id))): one about \(distinct[0].title.lowercased()), one about \(distinct[1].title.lowercased())."
    }

    /// Zu-zu's closing line after the whole walk: where it got stuck, or that it went in a circle.
    static func closing(_ g: GraphSnapshot) -> String {
        let ends = deadEnds(g)
        if ends.count == 1 {
            return "Everything I know leads to \(spoken(ends[0].text)), and you haven't told me yet what that leads to."
        }
        if ends.count > 1 {
            let names = ends.prefix(3).map { spoken($0.text) }
            return "My thoughts stop at \(names.dropLast().joined(separator: ", ")) and \(names.last ?? ""). You haven't told me what those lead to."
        }
        return "That's everything you've taught me so far."
    }

    static func introLine(_ walk: NovaWalk) -> String {
        "Let me play my brain from \(spoken(walk.start.text))."
    }

    /// The plain template wording for each beat. Used when the on-device model is off,
    /// and as the safe replacement whenever the model's wording fails the check.
    static func beatLine(_ b: Beat) -> String {
        "If \(spoken(b.from.text)) \(goes(b.fromSign)), then \(spoken(b.to.text)) \(goes(b.toSign))."
    }

    static func outcomeLine(_ walk: NovaWalk, in g: GraphSnapshot) -> String {
        switch walk.outcome {
        case .answered:
            return walk.beats.isEmpty ? "\(capitalized(spoken(walk.start.text))) is where it ends." : "That's as far as my connections take me."
        case .deadEnd(let id):
            let name = spoken(g.name(id))
            return "Then I reach \(name), and I'm stuck. You haven't told me what that leads to."
        case .loop(let id):
            return "And that brings me back to \(spoken(g.name(id))). I'm going in a circle: that's a loop. Press Play to see what it does."
        }
    }
}
