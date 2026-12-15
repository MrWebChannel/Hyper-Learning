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
    /// The model picked a sentence, but its line failed a check: show the quote.
    /// `rejected` and `why` say what the model wrote and which check it failed (shown in the AI self-test).
    /// `voiced` is the app's own third-person version of the sentence ("I felt…" → "The author felt…"),
    /// shown as the On this page line instead, when the sentence had a first person to swap.
    case quote(String, rejected: String, why: String, voiced: String?)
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
    Start with "The author" (or "The team" when the sentence is about the team), then the sentence's own verb.
    Use only what the sentence says, in its own words. Third person only.
    Never write "you", "I", "we", "my", "our" or "us". No advice, no opinions, no questions. At most 25 words.

    Do not open with "The author faced". Use the sentence's own verb instead.

    Example. Lens looks for: causes and effects.
    Sentence: Because of that, handovers were rushed and notes went missing.
    Line: The author links being two nurses short to rushed handovers and missing notes.

    Example. Lens looks for: the group or team and how it decided.
    Sentence: The night team voted to share the extra shifts.
    Line: The author's night team voted to share the extra shifts.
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
            let picked = list[pick.sentence - 1]
            // The author's I/we/my become "the author" in code, so the model never has a first person to copy.
            // Only the picked sentence goes in: neighbouring sentences leaked into the line (v0.1.23 self-test).
            let voiced = Self.authorVoice(picked)
            let out = try await generate(PageLine.self, instructions: Self.lineInstructions,
                                         prompt: "Lens looks for: \(lens.looksFor).\nSentence: \(voiced)")
            let check = Self.checkPageLine(out.line, sentence: voiced, lensWords: lens.looksFor)
            if let line = check.line { return .line(line, sentence: picked) }
            // A failed line still reads well: show the sentence in the author's third person, made by the app.
            let fallback: String? = voiced != picked && (voiced.hasPrefix("The author") || voiced.hasPrefix("The team")) ? voiced : nil
            return .quote(picked, rejected: out.line, why: check.why, voiced: fallback)
        } catch {
            return .failed(Self.friendly(error))
        }
        #else
        return .failed("Foundation Models isn't in this SDK")
        #endif
    }

    /// The author's first person, turned into the third person: "We tracked…" → "The team tracked…",
    /// "I felt trapped… my team" → "The author felt trapped… the author's team".
    static func authorVoice(_ sentence: String) -> String {
        let pairs: [String: String] = ["i am": "the author is", "i was": "the author was", "i have": "the author has",
                                       "we are": "the team is", "we were": "the team was",
                                       "we have": "the team has"]
        let single: [String: String] = ["i": "the author", "me": "the author", "my": "the author's", "mine": "the author's",
                                        "myself": "the author", "i'm": "the author is", "i've": "the author has",
                                        "i'd": "the author would", "i'll": "the author will",
                                        "we": "the team", "us": "the team", "our": "the team's",
                                        "ours": "the team's", "ourselves": "the team"]
        let words = sentence.split(separator: " ").map(String.init)
        var out: [String] = []
        var i = 0
        func parts(_ w: String) -> (core: String, trail: String) {
            var core = w, trail = ""
            while let l = core.last, l.isPunctuation { trail = String(l) + trail; core.removeLast() }
            return (core.lowercased().replacingOccurrences(of: "\u{2019}", with: "'"), trail)
        }
        while i < words.count {
            let a = parts(words[i])
            if i + 1 < words.count, a.trail.isEmpty {
                let b = parts(words[i + 1])
                if let swap = pairs[a.core + " " + b.core] {
                    out.append(swap + b.trail)
                    i += 2
                    continue
                }
            }
            if let swap = single[a.core] { out.append(swap + a.trail) } else { out.append(words[i]) }
            i += 1
        }
        let joined = lessRepetition(out.joined(separator: " "))
        return joined.prefix(1).uppercased() + joined.dropFirst()
    }

    /// After the first "the team", later "the team was/is/has" become "they were/are/have":
    /// "that number told the team the team was on the right path" → "…told the team they were on the right path".
    static func lessRepetition(_ text: String) -> String {
        guard let first = text.range(of: "the team", options: .caseInsensitive) else { return text }
        var tail = String(text[first.upperBound...])
        for (from, to) in [("the team was", "they were"), ("the team is", "they are"), ("the team has", "they have")] {
            tail = tail.replacingOccurrences(of: from, with: to)
        }
        return String(text[..<first.upperBound]) + tail
    }

    /// Reporting words an "On this page" line may add without counting as new content.
    static let reportingWords = """
    author team describes says links notes calls traces explains shows recalls writes found decided used \
    went through steps stages process example
    """

    /// A rough word stem, so "moved", "moving" and "moves" count as one word: lowercased, a common ending
    /// (-ing, -ed, -es, -s, -ly) dropped, then a final "e", then cut to 5 letters.
    static func stem(_ word: String) -> String {
        var w = word.lowercased().trimmingCharacters(in: .punctuationCharacters)
        for suffix in ["ing", "ed", "es", "ly", "s"] where w.count > suffix.count + 2 && w.hasSuffix(suffix) {
            w.removeLast(suffix.count)
            break
        }
        if w.count > 3, w.hasSuffix("e") { w.removeLast() }
        return String(w.prefix(5))
    }

    /// The stems of a text's content words (3+ letters, no stopwords).
    static func stems(_ text: String) -> Set<String> {
        Set(text.split { !$0.isLetter && $0 != "'" }
            .map(String.init)
            .filter { $0.count >= 3 && !PageFinder.stopwords.contains($0.lowercased()) }
            .map(stem))
    }

    /// Content words of `text` whose stems aren't among `allowed`'s stems.
    static func newWords(in text: String, allowed: String) -> [String] {
        let ok = stems(allowed)
        var seen: Set<String> = []
        return text.split { !$0.isLetter && $0 != "'" }.map(String.init)
            .filter { $0.count >= 3 && !PageFinder.stopwords.contains($0.lowercased()) }
            .filter { w in
                let st = stem(w)
                guard !ok.contains(st), !seen.contains(st) else { return false }
                seen.insert(st)
                return true
            }
            .map { $0.lowercased() }
    }

    /// The lens card's checks (rules doc, rules 2, 5, 6, 7). Returns the cleaned line, or nil and which check failed.
    static func checkPageLine(_ raw: String, sentence: String, lensWords: String = "") -> (line: String?, why: String) {
        var line = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”\n*"))
        for lead in ["Line: ", "On this page: "] where line.hasPrefix(lead) { line = String(line.dropFirst(lead.count)) }
        line = lessRepetition(line)
        // "The team…" is fine when the author's sentence was about their team (we/our became "the team").
        let teamLine = line.hasPrefix("The team") && sentence.lowercased().contains("the team")
        guard line.hasPrefix("The author") || teamLine else { return (nil, "doesn't start with \"The author\"") }
        // "The author faced a decision to…" is filler, except for the stages lens ("faced three stages").
        let opening = line.lowercased()
        let stagesLens = lensWords.contains("stages")
        if !stagesLens, ["the author faced", "the author faces", "the author's team faced", "the team faced", "the team faces"].contains(where: { opening.hasPrefix($0) }) {
            return (nil, "pads the line with \"faced\"")
        }
        guard !line.contains("?") else { return (nil, "is a question") }
        let words = line.split(separator: " ")
        guard words.count >= 5 else { return (nil, "too short") }
        guard words.count <= 28 else { return (nil, "too long (\(words.count) words)") }
        let bare = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        // "you" belongs to Kole's question; the author's I/my/we stay the author's.
        let banned: Set<String> = ["you", "your", "yours", "yourself", "i", "me", "my", "mine", "we", "us", "our", "ours"]
        if let w = bare.first(where: { banned.contains($0) }) { return (nil, "uses \"\(w)\"") }
        // Grounded: at least two key words of the sentence, at most two that aren't in it, none from the examples.
        let lower = line.lowercased()
        let sentenceLower = sentence.lowercased()
        let keys = PageFinder.keywords([sentence])
        guard keys.filter({ lower.contains($0) }).count >= min(2, keys.count) else { return (nil, "doesn't reuse the sentence's words") }
        let added = newWords(in: line, allowed: sentence + " " + reportingWords + " " + lensWords
                                                 + (stagesLens ? " faced faces face" : ""))
        guard added.count <= 2 else { return (nil, "adds words that aren't in the sentence: \(added.joined(separator: ", "))") }
        let exampleOnly = PageFinder.keywords(["nurses handovers clinic regional voted shifts"]).filter { !sentenceLower.contains($0) }
        guard !exampleOnly.contains(where: { lower.contains($0) }) else { return (nil, "copies the instructions' example") }
        if !line.hasSuffix(".") { line += "." }
        return (line, "")
    }

    // MARK: Zu-zu's walk

    /// The model writes only the push between two beliefs. Values and feelings are added by the app afterwards
    /// (v0.1.24 self-test: the model copied an example's reason and invented reasons from feelings).
    static let linkInstructions = """
    You are Zu-zu, a student who only knows the beliefs a learner gave you.
    Turn ONE connection between two beliefs into one short spoken sentence, talking to the learner as "you".
    First choose how the first belief relates to the second. Then write the sentence.
    Keep the key words of both beliefs. If a belief is a whole clause, turn it into a phrase that reads well:
    "the shift ran short" becomes "the shift running short".
    "strengthens" means the first belief leads to, adds to or makes the second more likely.
    "weakens" means the first belief cuts, holds back or makes the second less likely.
    Say only that. No reasons, no "because", no feelings, no values, no advice, no questions. Never say "I".

    Example. From belief: you worked double shifts. To belief: tired mistakes. Push: strengthens (a lot).
    Kind: causes. Sentence: Working double shifts led to a lot more tired mistakes.

    Example. From belief: a buddy system. To belief: tired mistakes. Push: weakens.
    Kind: protects against. Sentence: A buddy system cuts down tired mistakes.

    Example. From belief: the shift ran short. To belief: you felt rushed. Push: strengthens.
    Kind: causes. Sentence: The shift running short made you feel rushed.

    Example. From belief: the ward was understaffed. To belief: patients got quick answers. Push: weakens.
    Kind: undermines. Sentence: The ward being understaffed made quick answers for patients less likely.
    """

    /// One connection in Zu-zu's words, or nil when the model is off or its sentence fails a check
    /// (the caller then uses NovaWalker's plain wording).
    func linkSentence(_ fact: LinkFact) async -> String? {
        await linkSentenceDetail(fact).sentence
    }

    /// The same, with what the model wrote and which check failed (for the AI self-test).
    func linkSentenceDetail(_ fact: LinkFact) async -> (sentence: String?, raw: String, why: String) {
        guard isAvailable else { return (nil, "", "couldn't run (Apple Intelligence is off)") }
        #if canImport(FoundationModels)
        let prompt = "From belief: \(fact.from)\nTo belief: \(fact.to)\nPush: \(fact.push)"
        let out: BeliefLink
        do {
            out = try await generate(BeliefLink.self, instructions: Self.linkInstructions, prompt: prompt)
        } catch {
            return (nil, "", "couldn't run (\(Self.friendly(error)))")
        }
        let check = Self.checkLink(out.sentence, kind: out.kind, fact: fact)
        return (check.sentence.map { $0 + NovaWalker.valueAndFeeling(fact) }, "[\(out.kind)] \(out.sentence)", check.why)
        #else
        return (nil, "", "couldn't run (Foundation Models isn't in this SDK)")
        #endif
    }

    /// Words a linking sentence may add beyond the two beliefs.
    static let linkingWords = """
    leads led lead strengthens strengthened weakens weakened adds added cuts holds held back pushed pushes made makes \
    possible taught teaches justifies justified protects against undermines undermined turn helped helps little lot \
    more less stronger weaker feel feels likely unlikely down chance chances kept keeps stopped
    """

    /// Words that say a connection weakens: a "lowers" sentence needs one, a "raises" sentence may not add one.
    static let weakeningStems = ["weak", "cut", "less", "hold", "held", "reduc", "lower", "prevent", "undermin",
                                 "protect", "against", "fewer", "stop", "unlikel", "down"]

    /// "Teaches" and "taught" only make sense when someone learns something ("taught you that…").
    /// Used with a thing ("teaches a better menu") they become "leads to" / "led to".
    static func teachesOnlyPeople(_ sentence: String) -> String {
        var s = sentence
        for (verb, plain) in [("teaches", "leads to"), ("taught", "led to")] {
            var searchFrom = s.startIndex
            while let r = s.range(of: verb + " ", options: .caseInsensitive, range: searchFrom..<s.endIndex) {
                let after = s[r.upperBound...].lowercased()
                if after.hasPrefix("you") || after.hasPrefix("the learner") || after.hasPrefix("them") {
                    searchFrom = r.upperBound
                } else {
                    // Work out the resume point as a count first: indices from before a change aren't safe after it.
                    let start = s.distance(from: s.startIndex, to: r.lowerBound)
                    s.replaceSubrange(r, with: plain + " ")
                    searchFrom = s.index(s.startIndex, offsetBy: start + plain.count + 1)
                }
            }
        }
        return s
    }

    /// Zu-zu's checks (rules doc, Zu-zu rules 3 to 5). Returns the sentence, or nil and which check failed.
    static func checkLink(_ raw: String, kind: String, fact: LinkFact) -> (sentence: String?, why: String) {
        var s = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”\n*"))
        for lead in ["Sentence: "] where s.hasPrefix(lead) { s = String(s.dropFirst(lead.count)) }
        s = teachesOnlyPeople(s)
        guard !s.isEmpty else { return (nil, "empty") }
        guard !s.contains("?") else { return (nil, "is a question") }
        let words = s.split(separator: " ")
        guard words.count >= 4 else { return (nil, "too short") }
        guard words.count <= 30 else { return (nil, "too long (\(words.count) words)") }
        // Zu-zu never takes the learner's "I" as its own.
        let bare = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        if let w = bare.first(where: { ["i", "me", "my", "mine", "myself", "i'm", "i've"].contains($0) }) { return (nil, "uses \"\(w)\"") }
        // The kind of link must agree with the push.
        let weakening: Set<String> = ["protects against", "undermines"]
        guard fact.effect == .lowers ? weakening.contains(kind) : !weakening.contains(kind) else {
            return (nil, "the kind \"\(kind)\" doesn't match a connection that \(fact.effect == .raises ? "raises" : "lowers")")
        }
        let lower = s.lowercased()
        let beliefs = (fact.from + " " + fact.to).lowercased()
        // The words must say the right push: weakening words for "lowers", none added for "raises".
        let weakWords = bare.filter { w in weakeningStems.contains { w.hasPrefix($0) } && !beliefs.contains(w) }
        if fact.effect == .lowers && weakWords.isEmpty { return (nil, "doesn't say the connection weakens") }
        if fact.effect == .raises, let w = weakWords.first { return (nil, "says \"\(w)\" for a connection that strengthens") }
        // Both beliefs are still there: at least half of each one's content words.
        for belief in [fact.from, fact.to] {
            let keys = stems(belief)
            guard !keys.isEmpty else { continue }
            let found = keys.intersection(stems(s)).count
            guard found * 2 >= keys.count else { return (nil, "drops the belief \"\(belief)\"") }
        }
        // No invented reasons: values and feelings are the app's to add.
        let reasons = ["because", "you value", "you care", "you want", "you need", "it felt", "felt like"]
            .filter { !beliefs.contains($0) }
        if let phrase = reasons.first(where: { lower.contains($0) }) { return (nil, "adds a reason or feeling (\"\(phrase)\")") }
        // No new ideas: at most 2 content words that aren't from the beliefs or the linking words.
        let extra = newWords(in: s, allowed: fact.from + " " + fact.to + " " + linkingWords)
        guard extra.count <= 2 else { return (nil, "adds new words: \(extra.joined(separator: ", "))") }
        while let last = s.last, ".!".contains(last) { s.removeLast() }
        return (s + ".", "")
    }
}
