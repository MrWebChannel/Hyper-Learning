import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// The rules for the two jobs Kole found weakest (rules doc, 2026-12-15):
//  1. the lens card: Kole's question stays word for word, and one checked "On this page" line shows the author's case
//  2. Zu-zu's walk: each connection becomes one spoken sentence about the learner's beliefs
// Each job is a small choice plus a short typed answer (guided generation), and the app checks every answer
// before anyone sees or hears it. Anything that fails a check falls back to plain wording, so a bad answer is never shown.
// Every example the model sees comes from an invented text (a hospital night shift), never from a learner's PDF,
// so it can't copy an example into an answer.

#if canImport(FoundationModels)
/// Step 1 of the lens card: pick one numbered sentence. Picking from a list is what small models do best,
/// and the quote is word for word by design.
@Generable
struct PagePick {
    @Guide(description: "The number of the one sentence where the author shows their own case of what the lens looks for. 0 if no sentence does.")
    var sentence: Int
    @Guide(description: "How well that sentence fits the lens.", .anyOf(["strong", "weak", "none"]))
    var fit: String
}

/// Step 2 of the lens card: the "On this page" line, written from the picked sentence only.
@Generable
struct PageLine {
    @Guide(description: "One sentence of at most 25 words that starts with 'The author'. It says what the author faced or did that is an example of the lens. Third person only. Never 'you'. No question.")
    var line: String
}

/// One connection in spoken words. `kind` comes first: it is the model's one piece of inference
/// (how the first belief relates to the second), and the sentence must follow from it.
@Generable
struct BeliefLink {
    @Guide(description: "How the first belief relates to the second.", .anyOf(["causes", "teaches", "justifies", "makes possible", "protects against", "undermines"]))
    var kind: String
    @Guide(description: "One spoken sentence of at most 30 words that uses both beliefs' own words, says the push, and names the value or feeling when one is given.")
    var sentence: String
}
#endif

/// What the lens card shows under Kole's question.
enum PageLineResult: Equatable {
    /// A checked line, and the page sentence it was made from (shown as the quote).
    case line(String, sentence: String)
    /// The model picked a sentence, but its line failed a check: show the quote alone.
    case quote(String)
    /// Nothing on the page fits this lens.
    case nothingFits
    case failed(String)
}

/// One connection, as the facts Zu-zu may use. Thoughts are already in Zu-zu's voice ("I" became "you").
struct LinkFact {
    let from: String
    let to: String
    let effect: Effect
    let strength: Strength
    let feeling: Plutchik?
    let value: FoundationTag?

    var push: String {
        let word = effect == .raises ? "strengthens" : "weakens"
        switch strength {
        case .low: return "\(word) (a little)"
        case .medium: return word
        case .high: return "\(word) (a lot)"
        }
    }
}

extension AITasks {

    #if canImport(FoundationModels)
    /// One guided-generation call with greedy sampling (same input, same answer: cacheable and testable).
    /// Tries the permissive guardrails meant for the learner's own text first, then the default model once.
    private func generate<T: Generable>(_ type: T.Type, instructions: String, prompt: String) async throws -> T {
        let options = GenerationOptions(sampling: .greedy)
        var lastError: Error?
        for attempt in 0..<2 {
            do {
                let model = attempt == 0 ? SystemLanguageModel(guardrails: .permissiveContentTransformations) : SystemLanguageModel.default
                let session = LanguageModelSession(model: model, instructions: instructions)
                return try await session.respond(to: prompt, generating: type, options: options).content
            } catch {
                lastError = error
                try? await Task.sleep(for: .seconds(0.5))
            }
        }
        throw lastError ?? CancellationError()
    }
    #endif

    // MARK: The lens card

    static let pickInstructions = """
    You help a reader connect a reflection question to a page they are reading.
    You get the question, what its lens looks for, and the page as numbered sentences.
    Pick the ONE sentence where the author shows their own case of what the lens looks for.
    If no sentence does, answer 0 and fit "none". Do not pick titles, names or citations.

    Example. Lens looks for: causes and effects.
    1. Night shifts at the clinic were short two nurses all winter.
    2. Because of that, handovers were rushed and notes went missing.
    3. The clinic is part of a regional health network.
    Answer: sentence 2, fit strong.

    Example. Lens looks for: signs of success or progress.
    1. The clinic is part of a regional health network.
    2. It opened in 1998 on the east side of town.
    Answer: sentence 0, fit none.
    """

    static let lineInstructions = """
    You write one short line that shows the author's case as an example for a reader.
    Start with "The author". Use the sentence's own words. Third person only:
    the author's I, my, we and our become "the author" or "the author's". Never write "you".
    No advice, no opinions, no questions. At most 25 words.

    Example. Lens looks for: causes and effects.
    Sentence: Because of that, handovers were rushed and notes went missing.
    Line: The author links being two nurses short to rushed handovers and missing notes.
    """

    /// Kole's question stays as written; this finds the page's example of what it asks about.
    func pageLine(question: String, lens: FrameworkStep, sentences: [String]) async -> PageLineResult {
        guard isAvailable else { return .failed("Apple Intelligence is off") }
        // Keep the page short: the on-device context is small, and short prompts fail less often.
        var list: [String] = []
        var total = 0
        for s in sentences where total + s.count < 1800 {
            list.append(s)
            total += s.count
        }
        guard !list.isEmpty else { return .nothingFits }
        #if canImport(FoundationModels)
        do {
            let numbered = list.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            let pick = try await generate(PagePick.self, instructions: Self.pickInstructions,
                                          prompt: "Question: \(question)\nLens looks for: \(lens.looksFor).\n\(numbered)")
            guard pick.fit != "none", (1...list.count).contains(pick.sentence) else { return .nothingFits }
            let i = pick.sentence - 1
            let picked = list[i]
            let context = [i > 0 ? list[i - 1] : nil, i + 1 < list.count ? list[i + 1] : nil].compactMap { $0 }.joined(separator: " ")
            let out = try await generate(PageLine.self, instructions: Self.lineInstructions,
                                         prompt: "Lens looks for: \(lens.looksFor).\nSentence: \(picked)\nNearby: \(context)")
            if let line = Self.checkPageLine(out.line, sentence: picked) { return .line(line, sentence: picked) }
            return .quote(picked)
        } catch {
            return .failed(Self.friendly(error))
        }
        #else
        return .failed("Foundation Models isn't in this SDK")
        #endif
    }

    /// The lens card's checks (rules doc, rules 2, 5, 6, 7). Returns the cleaned line, or nil when it fails one.
    static func checkPageLine(_ raw: String, sentence: String) -> String? {
        var line = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”\n*"))
        for lead in ["Line: ", "On this page: "] where line.hasPrefix(lead) { line = String(line.dropFirst(lead.count)) }
        guard line.hasPrefix("The author"), !line.contains("?") else { return nil }
        let words = line.split(separator: " ")
        guard words.count >= 5, words.count <= 28 else { return nil }
        let bare = Set(words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) })
        // "you" belongs to Kole's question; the author's I/my/we stay the author's.
        let banned: Set<String> = ["you", "your", "yours", "yourself", "i", "me", "my", "mine", "we", "us", "our", "ours"]
        guard bare.isDisjoint(with: banned) else { return nil }
        // Grounded: at least two key words of the picked sentence, and none of the invented examples.
        let lower = line.lowercased()
        let keys = PageFinder.keywords([sentence])
        guard keys.filter({ lower.contains($0) }).count >= min(2, keys.count) else { return nil }
        let exampleOnly = PageFinder.keywords(["nurses handovers clinic regional"]).filter { !sentence.lowercased().contains($0) }
        guard !exampleOnly.contains(where: { lower.contains($0) }) else { return nil }
        if !line.hasSuffix(".") { line += "." }
        return line
    }

    // MARK: Zu-zu's walk

    static let linkInstructions = """
    You are Zu-zu, a student who only knows the beliefs and connections a learner gave you.
    Turn ONE connection between two beliefs into one natural spoken sentence, talking to the learner as "you".
    First choose how the first belief relates to the second. Then write the sentence.
    Keep the key words of both beliefs. Say the push: "strengthens" means leads to, strengthens or adds to;
    "weakens" means weakens, cuts or holds back. If a value or feeling is given, name it in plain words.
    Add nothing else: no reasons, examples, advice, praise or questions. Never say "I".

    Example. From belief: you worked double shifts. To belief: tired mistakes. Push: strengthens (a lot).
    Kind: causes. Sentence: Working double shifts led to a lot more tired mistakes.

    Example. From belief: a buddy system. To belief: tired mistakes. Push: weakens. Value: security (safety, stability and keeping things calm).
    Kind: protects against. Sentence: A buddy system cuts down tired mistakes, because you want things safe and calm.

    Example. From belief: patients deserve honesty. To belief: you told the family the truth. Push: strengthens. Feeling: fear.
    Kind: justifies. Sentence: Believing patients deserve honesty led you to tell the family the truth, even though it felt like fear.
    """

    /// One connection in Zu-zu's words, or nil when the model is off or its sentence fails a check
    /// (the caller then uses NovaWalker's plain wording).
    func linkSentence(_ fact: LinkFact) async -> String? {
        guard isAvailable else { return nil }
        #if canImport(FoundationModels)
        var prompt = "From belief: \(fact.from)\nTo belief: \(fact.to)\nPush: \(fact.push)"
        if let v = fact.value {
            prompt += "\nValue: \(v.foundation.title.lowercased()) (\(v.foundation.gloss))" + (v.upholds ? "" : ", which this works against")
        }
        if let f = fact.feeling { prompt += "\nFeeling: \(f.label.lowercased())" }
        guard let out = try? await generate(BeliefLink.self, instructions: Self.linkInstructions, prompt: prompt) else { return nil }
        return Self.checkLink(out.sentence, kind: out.kind, fact: fact)
        #else
        return nil
        #endif
    }

    /// Words a linking sentence may add beyond the two beliefs, the value and the feeling.
    static let linkingWords = """
    leads led lead strengthens strengthened weakens weakened adds added cuts holds held back pushed pushes made makes \
    possible taught teaches justifies justified protects against undermines undermined because even though felt feeling \
    value values care cares want wants believing belief turn helped helps reason little lot more less stronger weaker
    """

    /// Zu-zu's checks (rules doc, Zu-zu rules 3 to 5). Returns the sentence, or nil when it fails one.
    static func checkLink(_ raw: String, kind: String, fact: LinkFact) -> String? {
        var s = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”\n*"))
        for lead in ["Sentence: "] where s.hasPrefix(lead) { s = String(s.dropFirst(lead.count)) }
        guard !s.isEmpty, !s.contains("?") else { return nil }
        let words = s.split(separator: " ")
        guard words.count >= 4, words.count <= 34 else { return nil }
        // Zu-zu never takes the learner's "I" as its own.
        let bare = Set(words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) })
        guard bare.isDisjoint(with: ["i", "me", "my", "mine", "myself", "i'm", "i've"]) else { return nil }
        // The kind of link must agree with the push.
        let weakening: Set<String> = ["protects against", "undermines"]
        guard fact.effect == .lowers ? weakening.contains(kind) : !weakening.contains(kind) else { return nil }
        // Both beliefs are still there: at least half of each one's key words.
        let lower = s.lowercased()
        for belief in [fact.from, fact.to] {
            let keys = PageFinder.keywords([belief])
            guard !keys.isEmpty else { continue }
            let found = keys.filter { lower.contains($0) }.count
            guard found * 2 >= keys.count else { return nil }
        }
        // No new ideas: at most 5 key words that aren't from the beliefs, the value, the feeling or the linking words.
        var allowed = [fact.from, fact.to, linkingWords]
        if let v = fact.value { allowed += [v.foundation.title, v.foundation.gloss] }
        if let f = fact.feeling { allowed.append(f.label) }
        let allowedText = allowed.joined(separator: " ").lowercased()
        let extra = PageFinder.keywords([s]).filter { !allowedText.contains($0) }
        guard extra.count <= 5 else { return nil }
        if !".!".contains(s.last ?? " ") { s += "." }
        return s
    }
}
