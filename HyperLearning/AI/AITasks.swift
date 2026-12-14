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

    /// wordWalk: put Zu-zu's walk into one or two spoken sentences. Adds no ideas (I-3).
    /// If the wording drops a card or runs long, it is thrown away and the template is used.
    func wordWalk(template: String, beatLines: [String], cardNames: [String]) async -> String {
        guard !beatLines.isEmpty else { return template }
        let instructions = """
        You are \(Agent.name), a curious student whose only knowledge is a learner's map of cards and arrows. \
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
    /// The rulebook picks the break and the lens; this only words the question, in that lens's spirit.
    func draftQuestion(template: String, situation: String, lens: FrameworkStep? = nil) async -> String {
        let instructions = """
        You write ONE short, open Socratic question for a learner who is building a map of cards and arrows \
        from a text. Write a single sentence that ends with a question mark. Do not give answers, facts, or hints. \
        Ask about the learner's own reasoning, situation and feelings.
        """
        var prompt = "Situation: \(situation)\n"
        if let lens {
            prompt += "Ask it through this lens: \(lens.title) (\(lens.thinker)), about \(lens.focus.lowercased()). "
            prompt += "Questions in this lens sound like: " + lens.prompts.prefix(3).map { "\"\($0.text)\"" }.joined(separator: " ") + "\n"
        }
        prompt += "Example of the kind of question: \(template)\nWrite one question."
        guard let out = await respond(instructions: instructions, prompt: prompt) else { return template }
        let oneQuestion = out.hasSuffix("?") && out.filter { $0 == "?" }.count == 1
        return (oneQuestion && (15...220).contains(out.count)) ? out : template
    }

    /// fillSlot: pull a short phrase from the PDF page for a lens question's slot.
    /// It names something in the passage (a situation, group, signpost...), never an answer.
    /// Returns nil when the model is off, unsure, or the phrase isn't grounded in the passage's words.
    enum SlotResult {
        case phrase(String)
        case notFound
        case failed(String)
    }

    func fillSlot(_ kind: SlotKind, passage: String) async -> SlotResult {
        let text = String(passage.prefix(1200))
        guard isAvailable else { return .failed("Apple Intelligence is off") }
        guard text.count > 80 else { return .notFound }
        #if canImport(FoundationModels)
        let instructions = """
        Extract one short noun phrase (3 to 12 words) from the passage, using its own words. \
        The passage's "I", "my", "we" and "our" are the author, not the reader: write the phrase in the third person, \
        as a general situation anyone could be in (for example "an exit interview with two bosses"), never with I, me, my, we, us or our. \
        Reply with the phrase only, or NONE.
        """
        let prompt = "Phrase naming \(kind.ask):\n\n\(text)"
        var out = ""
        var lastError: Error?
        // Try the permissive guardrails meant for working with the user's own text first, then the default model once more.
        for attempt in 0..<2 {
            do {
                let model = attempt == 0 ? SystemLanguageModel(guardrails: .permissiveContentTransformations) : SystemLanguageModel.default
                let session = LanguageModelSession(model: model, instructions: instructions)
                out = try await session.respond(to: prompt).content
                lastError = nil
                break
            } catch {
                lastError = error
                try? await Task.sleep(for: .seconds(1))
            }
        }
        if let lastError { return .failed(Self.friendly(lastError)) }
        out = out.trimmingCharacters(in: CharacterSet(charactersIn: " \"'.“”\n*"))
        if let firstLine = out.components(separatedBy: .newlines).first { out = firstLine }
        for lead in ["Phrase: ", "The phrase is ", "Answer: "] where out.hasPrefix(lead) { out = String(out.dropFirst(lead.count)) }
        guard out.uppercased() != "NONE", !out.contains("?"), (6...120).contains(out.count) else { return .notFound }
        // The author's experience stays the author's: no first person in a hook that will be read as "you".
        guard let neutral = Self.thirdPerson(out) else { return .notFound }
        out = neutral
        // Grounding check: most of the phrase's words must appear on the page.
        let keys = PageFinder.keywords([out])
        guard !keys.isEmpty else { return .notFound }
        let lower = text.lowercased()
        let found = keys.filter { lower.contains($0) }.count
        guard Double(found) / Double(keys.count) >= 0.5 else { return .notFound }
        return .phrase(out.prefix(1).lowercased() + out.dropFirst())
        #else
        return .failed("Foundation Models isn't in this SDK")
        #endif
    }

    /// Turns "my exit interview" into "the author's exit interview"; refuses a phrase built on I, me, we or us.
    static func thirdPerson(_ phrase: String) -> String? {
        var words: [String] = []
        for w in phrase.split(separator: " ") {
            let bare = w.lowercased().trimmingCharacters(in: .punctuationCharacters)
            switch bare {
            case "i", "me", "we", "us", "i'm", "i've", "myself", "ourselves": return nil
            case "my", "our": words.append("the author's")
            case "mine", "ours": words.append("the author's")
            default: words.append(String(w))
            }
        }
        return words.joined(separator: " ")
    }

    /// The Simulator borrows the Mac's Apple Intelligence model. When the Simulator's iPadOS version doesn't match
    /// the Mac's model, availability still says "available" but every request fails with GenerationError -1.
    /// Console signs: "UnifiedAssetFramework Code=5000 ... com.apple.modelcatalog" or
    /// "PromptTemplateError.promptTemplateNotFound" for com.apple.fm.language.instruct_300m.safety.
    static func missingModelFiles(_ error: Error) -> Bool {
        let ns = error as NSError
        let d = (String(describing: error) + " " + ns.domain).lowercased()
        if d.contains("modelcatalog") || d.contains("unifiedassetframework") || d.contains("asset")
            || d.contains("prompttemplate") || d.contains("modelmanager") { return true }
        return ns.code == -1 && d.contains("generationerror")
    }

    /// rewriteQuestion: Kole's question, reworded so it points at the passage being read.
    /// Keeps the lens's intent and keeps it about the learner's own experience; never a quiz about the text.
    func rewriteQuestion(_ original: String, lens: String, focus: String, passage: String) async -> SlotResult {
        let text = String(passage.prefix(1200))
        guard isAvailable else { return .failed("Apple Intelligence is off") }
        guard text.count > 80 else { return .notFound }
        #if canImport(FoundationModels)
        let instructions = """
        You rewrite a reflection question so it refers to the situation in the passage given. \
        Keep the question's intent and keep it about the reader's own feelings, work and experience, using "you". \
        Never ask what the passage, text or author says. Do not answer it. Reply with one question only.
        """
        let prompt = "Lens: \(lens) (\(focus))\nQuestion: \(original)\n\nPassage: \(text)"
        var out = ""
        var lastError: Error?
        for attempt in 0..<2 {
            do {
                let model = attempt == 0 ? SystemLanguageModel(guardrails: .permissiveContentTransformations) : SystemLanguageModel.default
                let session = LanguageModelSession(model: model, instructions: instructions)
                out = try await session.respond(to: prompt).content
                lastError = nil
                break
            } catch {
                lastError = error
                try? await Task.sleep(for: .seconds(1))
            }
        }
        if let lastError { return .failed(Self.friendly(lastError)) }
        out = out.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”\n*"))
        if let firstLine = out.components(separatedBy: .newlines).first(where: { $0.contains("?") }) { out = firstLine }
        for lead in ["Question: ", "Rewritten question: ", "Rewritten: "] where out.hasPrefix(lead) { out = String(out.dropFirst(lead.count)) }
        out = out.trimmingCharacters(in: .whitespaces)
        let lower = out.lowercased()
        let oneQuestion = out.hasSuffix("?") && out.filter { $0 == "?" }.count == 1
        let aboutYou = lower.contains("you")
        let quizzy = ["the passage", "the text", "the author", "according to", "the article", "the paper"].contains { lower.contains($0) }
        guard oneQuestion, aboutYou, !quizzy, (20...240).contains(out.count) else { return .notFound }
        return .phrase(out)
        #else
        return .failed("Foundation Models isn't in this SDK")
        #endif
    }

    /// A plain-language reason for a model error, never the raw error text.
    static func friendly(_ error: Error) -> String {
        let d = String(describing: error).lowercased()
        if missingModelFiles(error) { return "this Simulator can't reach Apple's on-device model (its iPadOS version doesn't match the model on this Mac)" }
        if d.contains("guardrail") { return "the model's safety filter declined this passage" }
        if d.contains("context") { return "the passage was too long for the model" }
        if d.contains("asset") || d.contains("download") { return "the model is still downloading" }
        if d.contains("rate") || d.contains("concurrent") { return "the model was busy" }
        if d.contains("locale") || d.contains("language") { return "the model doesn't support this language" }
        return "the on-device model didn't answer this time"
    }

    /// suggestPetal: which square of the Mirror's lotus a reflection most likely belongs in, a second guess,
    /// and a one-line reason. A suggestion only: the learner keeps it, moves it, or lets it go.
    /// My core is never suggested; the learner promotes cards into it themselves.
    func suggestPetal(for reflection: String) async -> PetalGuess {
        let ring = Petal.ring
        if isAvailable {
            let list = ring.enumerated()
                .map { "\($0.offset + 1). \($0.element.info.short): \($0.element.info.question)" }
                .joined(separator: "\n")
            let instructions = """
            You sort a person's reflection about their own life into the square of their personal identity matrix it fits best. \
            Reply on one line in this exact form: best number, second number | a short reason starting with "because you". \
            Do not judge or give advice.
            """
            if let out = await respond(instructions: instructions, prompt: "Squares:\n\(list)\n\nReflection: \(reflection)") {
                let parts = out.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                let numbers = (parts.first ?? "").split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                    .filter { (1...ring.count).contains($0) }
                if let a = numbers.first {
                    let first = ring[a - 1]
                    let second = numbers.dropFirst().first.map { ring[$0 - 1] }.flatMap { $0 == first ? nil : $0 }
                    var reason = parts.count > 1 ? parts[1] : ""
                    reason = reason.trimmingCharacters(in: CharacterSet(charactersIn: " \"'.“”*"))
                    if !reason.lowercased().hasPrefix("because") || reason.count > 160 || reason.contains("?") {
                        reason = Self.templateReason(first)
                    }
                    return PetalGuess(first: first, second: second, reason: reason)
                }
            }
        }
        return Self.keywordPetal(reflection)
    }

    static func templateReason(_ p: Petal) -> String {
        "because it sounds like an answer to \u{201C}\(p.info.question)\u{201D}"
    }

    /// The fallback when the model is off: count each square's hint words in the reflection.
    static func keywordPetal(_ reflection: String) -> PetalGuess {
        let lower = " " + reflection.lowercased() + " "
        let scored = Petal.ring.map { p -> (Petal, Int) in
            (p, p.info.hints.filter { lower.contains(" " + $0) }.count)
        }.sorted { $0.1 > $1.1 }
        guard let top = scored.first, top.1 > 0 else {
            return PetalGuess(first: .act, second: .drives, reason: "a first guess: move it if it fits better somewhere else")
        }
        let second = scored.dropFirst().first(where: { $0.1 > 0 })?.0
        return PetalGuess(first: top.0, second: second, reason: templateReason(top.0))
    }

    /// suggestTags: up to three values or foundations (Schwartz, Haidt, RIASEC) that a self card or an arrow
    /// upholds or works against. Suggestions only: the learner confirms or removes each one.
    func suggestTags(for text: String) async -> [FoundationTag] {
        let all = ValueFoundation.allCases
        if isAvailable {
            let list = all.enumerated()
                .map { "\($0.offset + 1). \($0.element.title): \($0.element.gloss)" }
                .joined(separator: "\n")
            let instructions = """
            You tag a short statement with the values it touches, from a numbered list. \
            Pick at most three. For each, write the number and then + if the statement upholds or serves that value, \
            or - if it works against it. Reply with one per line, like "11+" or "15-", and nothing else. \
            Reply NONE if no value clearly fits.
            """
            if let out = await respond(instructions: instructions, prompt: "Values:\n\(list)\n\nStatement: \(text)") {
                var tags: [FoundationTag] = []
                for line in out.components(separatedBy: .newlines) {
                    let digits = line.prefix(while: { !$0.isNumber }).count
                    let rest = line.dropFirst(digits)
                    let numText = rest.prefix(while: \.isNumber)
                    guard let n = Int(numText), (1...all.count).contains(n) else { continue }
                    let after = rest.dropFirst(numText.count).trimmingCharacters(in: .whitespaces)
                    let tag = FoundationTag(all[n - 1], upholds: !after.hasPrefix("-"))
                    if !tags.contains(where: { $0.foundation == tag.foundation }) { tags.append(tag) }
                    if tags.count == 3 { break }
                }
                if !tags.isEmpty || out.uppercased().contains("NONE") { return tags }
            }
        }
        return Self.keywordTags(text)
    }

    /// The fallback when the model is off: hint words, always read as "upholds".
    static func keywordTags(_ text: String) -> [FoundationTag] {
        let lower = " " + text.lowercased() + " "
        let scored = ValueFoundation.allCases
            .map { f in (f, f.hints.filter { lower.contains($0) }.count) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
        return scored.prefix(3).map { FoundationTag($0.0, upholds: true) }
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
