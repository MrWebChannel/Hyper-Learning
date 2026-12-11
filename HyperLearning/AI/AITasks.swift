import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The bounded on-device AI tasks (spec: "Proposals" / AITaskKind).
/// Each one returns words only, never a state change, and each has a plain template fallback,
/// so the app works the same when Apple Intelligence is off (as it often is in the Simulator).
@MainActor
final class AITasks {
    static let shared = AITasks()

    var isAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    var statusText: String {
        #if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available:
            return "On-device AI on"
        case .unavailable(let reason):
            return "On-device AI off (\(reason)): using templates"
        @unknown default:
            return "On-device AI off: using templates"
        }
        #else
        return "On-device AI not in this SDK: using templates"
        #endif
    }

    private func respond(instructions: String, prompt: String) async -> String? {
        #if canImport(FoundationModels)
        guard isAvailable else { return nil }
        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt)
            return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    /// wordWalk: put Nova's walk into one or two spoken sentences. Adds no ideas (I-3).
    /// If the wording drops a card or runs long, it is thrown away and the template is used.
    func wordWalk(template: String, beatLines: [String], cardNames: [String]) async -> String {
        guard !beatLines.isEmpty else { return template }
        let instructions = """
        You are Nova, a curious student whose only knowledge is a learner's map of cards and arrows. \
        Rephrase the steps you are given into one or two short, natural spoken sentences, in the first person. \
        Use the card names exactly as given. Do not add facts, reasons, advice, examples or questions.
        """
        let prompt = "Cards: \(cardNames.joined(separator: ", "))\nSteps:\n" + beatLines.map { "- \($0)" }.joined(separator: "\n")
        guard let out = await respond(instructions: instructions, prompt: prompt) else { return template }
        let lower = out.lowercased()
        let keepsCards = cardNames.allSatisfy { lower.contains($0.lowercased()) }
        let shortEnough = out.count <= beatLines.joined(separator: " ").count + 80
        return (keepsCards && shortEnough && !out.contains("?")) ? out : template
    }

    /// draftQuestion: ONE open question. Must be a single sentence ending in a question mark.
    func draftQuestion(template: String, situation: String) async -> String {
        let instructions = """
        You write ONE short, open Socratic question for a learner who is building a map of cards and arrows \
        from a text. Write a single sentence that ends with a question mark. Do not give answers, facts, or hints. \
        Ask about the learner's own reasoning.
        """
        let prompt = "Situation: \(situation)\nExample of the kind of question: \(template)\nWrite one question."
        guard let out = await respond(instructions: instructions, prompt: prompt) else { return template }
        let oneQuestion = out.hasSuffix("?") && out.filter { $0 == "?" }.count == 1
        return (oneQuestion && (15...220).contains(out.count)) ? out : template
    }

    /// matchAskToCard: which card is the learner's question about?
    func matchAskToCard(_ ask: String, cards: [GCard]) async -> GCard? {
        guard !cards.isEmpty else { return nil }
        if isAvailable {
            let list = cards.enumerated().map { "\($0.offset + 1). \($0.element.text)" }.joined(separator: "\n")
            let instructions = "You match a question to one card from a numbered list. Answer with the number only, or 0 if none fits."
            if let out = await respond(instructions: instructions, prompt: "Cards:\n\(list)\n\nQuestion: \(ask)"),
               let n = Int(out.filter(\.isNumber)), n >= 1, n <= cards.count {
                return cards[n - 1]
            }
        }
        return Self.keywordMatch(ask, cards: cards)
    }

    static func keywordMatch(_ ask: String, cards: [GCard]) -> GCard? {
        let askWords = Set(PageFinder.keywords([ask]))
        let lowerAsk = ask.lowercased()
        var best: (GCard, Int)?
        for c in cards {
            var score = lowerAsk.contains(c.text.lowercased()) ? 10 : 0
            score += PageFinder.keywords([c.text]).filter { askWords.contains($0) }.count
            if score > 0 && score > (best?.1 ?? 0) { best = (c, score) }
        }
        return best?.0
    }
}
