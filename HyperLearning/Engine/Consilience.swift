import Foundation

/// The Office's consilience check (Kole: "do they align?").
/// Three strands are read against the same foundations:
///   values    = confirmed tags on kept Mirror cards (a card in My core counts 3, any other kept card 1)
///   arguments = confirmed tags on Workshop links, weighted by the link's strength (0.3 / 0.6 / 0.9)
///   stories   = confirmed tags on Studio stories (1 each)
/// Every tag is signed: + upholds the foundation, - works against it.
/// Plain counting, no AI, so the same graph always gives the same result. Zu-zu only words the question.
enum Consilience {

    enum Verdict: String {
        case aligned, clash, hollow, unclaimed, quiet

        var label: String {
            switch self {
            case .aligned: return "Aligned"
            case .clash: return "Clash"
            case .hollow: return "Hollow value"
            case .unclaimed: return "Unclaimed argument"
            case .quiet: return "Quiet"
            }
        }
        var meaning: String {
            switch self {
            case .aligned: return "you value it, and your arguments and stories agree"
            case .clash: return "your arguments or stories work against what you value"
            case .hollow: return "you claim it, but nothing argues for it or shows it"
            case .unclaimed: return "you argue for it or act on it, but never claimed it"
            case .quiet: return "nothing yet on any side"
            }
        }
    }

    /// One piece of evidence: the words behind a score.
    struct Evidence {
        let text: String
        let weight: Double
    }

    struct Row: Identifiable {
        let foundation: ValueFoundation
        var values: Double = 0
        var arguments: Double = 0
        var stories: Double = 0
        var valueEvidence: [Evidence] = []
        var argumentEvidence: [Evidence] = []
        var storyEvidence: [Evidence] = []
        var id: String { foundation.rawValue }

        var verdict: Verdict {
            let v = sign(values), a = sign(arguments), s = sign(stories)
            if v == 0 && a == 0 && s == 0 { return .quiet }
            if v == 0 { return .unclaimed }
            if a == 0 && s == 0 { return .hollow }
            if (a != 0 && a != v) || (s != 0 && s != v) { return .clash }
            return .aligned
        }

        /// How loud this row is, for picking the biggest mismatch.
        var weight: Double { abs(values) + abs(arguments) + abs(stories) }

        private func sign(_ x: Double) -> Int { x > 0.01 ? 1 : (x < -0.01 ? -1 : 0) }
    }

    /// A story whose outcome contradicted a link in the graph: the evidence strand against the argument strand.
    struct BrokenPrediction {
        let storyTitle: String
        let link: String
    }

    struct Input {
        struct Tagged { let text: String; let tags: [FoundationTag]; let weight: Double }
        var selfCards: [Tagged]
        var arrows: [Tagged]
        var stories: [Tagged]
    }

    static func rows(_ framework: FoundationFramework, _ input: Input) -> [Row] {
        var rows = Dictionary(uniqueKeysWithValues: framework.foundations.map { ($0, Row(foundation: $0)) })
        func add(_ items: [Input.Tagged], _ apply: (inout Row, Double, Evidence) -> Void) {
            for item in items {
                for t in item.tags where t.foundation.framework == framework {
                    let w = (t.upholds ? 1 : -1) * item.weight
                    if var r = rows[t.foundation] {
                        apply(&r, w, Evidence(text: item.text, weight: w))
                        rows[t.foundation] = r
                    }
                }
            }
        }
        add(input.selfCards) { r, w, e in r.values += w; r.valueEvidence.append(e) }
        add(input.arrows) { r, w, e in r.arguments += w; r.argumentEvidence.append(e) }
        add(input.stories) { r, w, e in r.stories += w; r.storyEvidence.append(e) }
        return framework.foundations.compactMap { rows[$0] }
    }

    /// Haidt's +1: how many of the foundations that have anything on them line up.
    static func score(_ rows: [Row]) -> (aligned: Int, counted: Int) {
        let counted = rows.filter { $0.verdict != .quiet }
        return (counted.filter { $0.verdict == .aligned }.count, counted.count)
    }

    /// The one row Zu-zu asks about: the loudest clash, else the loudest hollow value, else the loudest unclaimed argument.
    static func biggestMismatch(_ rows: [Row]) -> Row? {
        for v in [Verdict.clash, .hollow, .unclaimed] {
            if let r = rows.filter({ $0.verdict == v }).max(by: { $0.weight < $1.weight }) { return r }
        }
        return nil
    }

    /// Template wording for the one question. The on-device model may reword it (draftQuestion), never change its target.
    static func question(for r: Row) -> (context: String, question: String) {
        let name = r.foundation.title
        let lower = name.lowercased()
        func top(_ e: [Evidence], against: Bool? = nil) -> String? {
            let pool = against == nil ? e : e.filter { ($0.weight < 0) == against! }
            return pool.max(by: { abs($0.weight) < abs($1.weight) }).map { "\u{201C}\($0.text)\u{201D}" }
        }
        switch r.verdict {
        case .clash:
            let valueSaysFor = r.values > 0
            let what = top(r.valueEvidence) ?? "your Mirror"
            let other = top(r.argumentEvidence, against: valueSaysFor) ?? top(r.storyEvidence, against: valueSaysFor) ?? "your graph"
            let ctx = valueSaysFor
                ? "In your Mirror, \(what) stands for \(lower). But \(other) works against it."
                : "In your Mirror, \(what) pushes against \(lower). But \(other) argues for it."
            return (ctx, "If \(lower) matters to you the way your Mirror says, which part of that argument would you change, or is \(lower) not where you really stand?")
        case .hollow:
            let what = top(r.valueEvidence) ?? "a card in your Mirror"
            return ("You value \(lower): \(what). Nothing in your graph or your stories argues for it or shows it yet.",
                    "Where in this book, or in your own life, have you seen \(lower) make a difference?")
        case .unclaimed:
            let what = top(r.argumentEvidence) ?? top(r.storyEvidence) ?? "your graph"
            return ("\(name) isn't in your Mirror, yet \(what) argues for it.",
                    "Is \(lower) something you actually value, or an idea you've been arguing for without choosing it?")
        case .aligned, .quiet:
            return ("", "")
        }
    }
}
