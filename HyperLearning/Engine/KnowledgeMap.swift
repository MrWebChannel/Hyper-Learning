import Foundation

/// The Library's knowledge domains, and the learner's own ideas that join them. Plain counting, no AI.
/// A thought is shared by two domains when the learner wrote the same thought in both,
/// or bridged thoughts from both to the same belief in the Mirror.
struct KnowledgeMap: Equatable {
    struct Thought {
        let id: String
        let text: String
        let bookId: String
    }

    struct Bridge {
        let bookId: String
        let beliefId: String
    }

    struct Domain: Equatable, Identifiable {
        let name: String
        let thoughts: Int
        var id: String { name.lowercased() }
    }

    struct Shared: Equatable, Identifiable {
        let text: String
        /// The domains it sits in, in shelf order. Always two or more.
        let domains: [String]
        /// A PDF where the learner used it.
        let bookId: String
        /// True when a belief in the Mirror joins the domains, rather than the same Workshop thought.
        let isBelief: Bool
        var id: String { (isBelief ? "belief:" : "thought:") + text.lowercased() }
    }

    let domains: [Domain]
    let shared: [Shared]

    /// `domainNames` is the shelf order; `domainOfBook` maps a PDF to its course's main domain.
    static func make(domainNames: [String], domainOfBook: [String: String], thoughts: [Thought],
                     bridges: [Bridge], beliefs: [String: String]) -> KnowledgeMap {
        var counts: [String: Int] = [:]
        var byText: [String: [Thought]] = [:]
        for t in thoughts {
            guard let d = domainOfBook[t.bookId]?.lowercased() else { continue }
            counts[d, default: 0] += 1
            let key = normalized(t.text)
            if !key.isEmpty { byText[key, default: []].append(t) }
        }

        func names(_ bookIds: [String]) -> [String] {
            let keys = Set(bookIds.compactMap { domainOfBook[$0]?.lowercased() })
            return domainNames.filter { keys.contains($0.lowercased()) }
        }

        var shared: [Shared] = []
        for (_, group) in byText {
            let d = names(group.map(\.bookId))
            if d.count > 1, let first = group.first {
                shared.append(Shared(text: first.text, domains: d, bookId: first.bookId, isBelief: false))
            }
        }
        for (beliefId, group) in Dictionary(grouping: bridges, by: \.beliefId) {
            let d = names(group.map(\.bookId))
            if d.count > 1, let first = group.first, let text = beliefs[beliefId] {
                shared.append(Shared(text: text, domains: d, bookId: first.bookId, isBelief: true))
            }
        }
        return KnowledgeMap(domains: domainNames.map { Domain(name: $0, thoughts: counts[$0.lowercased()] ?? 0) },
                            shared: shared.sorted { $0.id < $1.id })
    }

    /// Lowercase words only, so "Small steps." and "small steps" count as the same thought.
    static func normalized(_ s: String) -> String {
        s.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }
}
