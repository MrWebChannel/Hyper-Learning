import Foundation

/// The Office yardstick for values (Kole, 2026-12-17): what you SAID (Values-FM) against what you SHOWED
/// (the Schwartz values your connections, Mirror and Workshop, and your stories carry). Zu-zu asks about the
/// biggest gap first; the bars come after. Plain arithmetic, no AI in the result.
enum SaidShown {

    struct Row: Identifiable {
        let value: ValueFoundation
        /// Values-FM average minus your own average over all items (Schwartz's centring), about -2.5…2.5.
        let said: Double
        /// Signed weight of the tags that carry this value: serves +, works against −, by strength.
        let shown: Double
        var id: String { value.rawValue }
    }

    enum Gap {
        /// You rated it high, but nothing you built or told carries it.
        case saidNotShown(ValueFoundation)
        /// Your connections and stories keep serving it, but you rated it low.
        case shownNotSaid(ValueFoundation)
    }

    /// `shown` items: each tag list with its weight (a connection's strength, 1 for a story).
    static func rows(answers: [Int], shown items: [(tags: [FoundationTag], weight: Double)]) -> [Row] {
        let means = QScore.values(answers)
        let given = answers.filter { $0 > 0 }
        let overall = given.isEmpty ? 0 : Double(given.reduce(0, +)) / Double(given.count)
        var shown: [ValueFoundation: Double] = [:]
        for item in items {
            for t in item.tags where t.foundation.framework == .schwartz {
                shown[t.foundation, default: 0] += (t.upholds ? 1 : -1) * item.weight
            }
        }
        return MirrorPlay.circle.map { v in
            Row(value: v, said: means[v].map { $0 - overall } ?? 0, shown: shown[v] ?? 0)
        }
    }

    /// The biggest gap, or nil when said and shown agree well enough (or nothing is tagged yet).
    static func biggestGap(_ rows: [Row]) -> Gap? {
        let anyShown = rows.contains { abs($0.shown) > 0.01 }
        guard anyShown else { return nil }
        let maxShown = rows.map { abs($0.shown) }.max() ?? 1
        let saidTop = rows.sorted { $0.said > $1.said }
        // Said high (top three, above your average) but shown nothing or against.
        let notShown = saidTop.prefix(3).filter { $0.said > 0.3 && $0.shown <= 0.01 }
            .max { ($0.said - $0.shown / maxShown) < ($1.said - $1.shown / maxShown) }
        // Shown strongly (more than half of the loudest) but said below your average.
        let notSaid = rows.filter { $0.shown / maxShown > 0.5 && $0.said < -0.3 }
            .max { ($0.shown / maxShown - $0.said) < ($1.shown / maxShown - $1.said) }
        switch (notShown, notSaid) {
        case let (a?, b?):
            return (a.said - a.shown / maxShown) >= (b.shown / maxShown - b.said) ? .saidNotShown(a.value) : .shownNotSaid(b.value)
        case let (a?, nil): return .saidNotShown(a.value)
        case let (nil, b?): return .shownNotSaid(b.value)
        default: return nil
        }
    }

    /// The one question, as a template. The on-device model may reword it, never change its target.
    static func question(for gap: Gap) -> (context: String, question: String) {
        switch gap {
        case .saidNotShown(let v):
            let name = v.title.lowercased()
            return ("On your values sheet, \(name) (\(v.gloss)) came out near the top. None of your connections or stories carry it yet.",
                    "Where does \(name) show up in what you actually do, and why hasn't it made it into your graphs?")
        case .shownNotSaid(let v):
            let name = v.title.lowercased()
            return ("Your connections and stories keep serving \(name) (\(v.gloss)), but on your values sheet you rated it below your average.",
                    "What is \(name) doing for you that you didn't count when you described yourself?")
        }
    }
}
