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

/// Step 2 of the lens card: the pieces of the "On this page" line, taken from the picked sentence only.
/// The app builds the line from a frame for the lens (Kole, v0.1.29: "a stronger structure to allow these
/// phrases some bandwidth"), so the model has room inside each piece but can't change the line's shape.
@Generable
struct PageSlots {
    @Guide(description: "Who the sentence is about.", .anyOf(["the author", "the team"]))
    var who: String
    @Guide(description: "What they did, felt or saw: a short past-tense phrase that starts with the sentence's own verb, in the sentence's words.")
    var action: String
    @Guide(description: "Why it happened or what caused it, in the sentence's words, without 'because'. Empty if the sentence gives no reason.")
    var reason: String
    @Guide(description: "What came of it or what it showed, in the sentence's words. Empty if the sentence gives none.")
    var result: String
}

/// One connection as pieces: the kind of link (the model's one inference), the two beliefs as phrases,
/// and a verb from a fixed list. The app builds "from + verb + to" and adds the strength, value and feeling.
@Generable
struct LinkSlots {
    @Guide(description: "How the first belief relates to the second.", .anyOf(["causes", "teaches", "justifies", "makes possible", "protects against", "undermines"]))
    var kind: String
    @Guide(description: "The first belief as a short phrase that can start a sentence and keeps the belief's key words.")
    var from: String
    @Guide(description: "The verb that says the push.", .anyOf(["leads to", "makes more likely", "helps", "makes possible", "cuts down", "makes less likely", "works against", "protects against"]))
    var verb: String
    @Guide(description: "The second belief as a short phrase that fits after the verb and keeps the belief's key words.")
    var to: String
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
    /// The picked sentence has no author or team in it to retell ("Rising land prices put every open space under
    /// pressure"), so the quote stands on its own and no line is made. Retelling it forced an actor that wasn't there
    /// (v0.1.32 self-test: "The landlord doubled the rent, so the author had been open").
    case quoteStands(String)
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
        // OS 27 SDK: the samplingMode initializer replaces the deprecated GenerationOptions(sampling:).
        let options = GenerationOptions(samplingMode: .greedy)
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
    You take the pieces of one example out of a sentence about an author. The app builds the line from your pieces.
    who: "the author", or "the team" when the sentence is about the author's team.
    action: what they did, felt or saw. Start with the sentence's own verb, in the past tense, in the sentence's words.
    reason: why it happened or what caused it, in the sentence's words. Leave it empty if the sentence gives no reason.
    result: what came of it or what it showed, in the sentence's words. Leave it empty if the sentence gives none.
    Third person only. Never "you", "I", "we", "my", "our" or "us". Keep each piece short. No advice, no opinions.

    Example. Sentence: The author felt rushed, because the clinic had two nurses fewer than it needed.
    who: the author. action: felt rushed. reason: the clinic had two nurses fewer than it needed. result: (empty)

    Example. Sentence: The team voted to share the extra shifts so nobody worked alone.
    who: the team. action: voted to share the extra shifts. reason: (empty). result: nobody worked alone.

    Example. Sentence: First the team listed the risks, then the team tried a buddy system, and last the team changed the rota.
    who: the team. action: listed the risks, tried a buddy system, and changed the rota. reason: (empty). result: (empty)
    """

    /// Kole's question stays as written; this finds the page's example of what it asks about.
    /// `avoid` holds sentences other lenses already picked on this page, so two lenses don't show the same
    /// example (v0.1.31 self-test: Garden lens #2 and #4 picked one sentence). They're dropped unless nothing else is left.
    func pageLine(question: String, lens: FrameworkStep, sentences: [String], avoid: Set<String> = []) async -> PageLineResult {
        guard isAvailable else { return .failed("Apple Intelligence is off") }
        let fresh = sentences.filter { !avoid.contains($0) }
        let pool = fresh.isEmpty ? sentences : fresh
        // Keep the page short: the on-device context is small, and short prompts fail less often.
        var list: [String] = []
        var total = 0
        for s in pool where total + s.count < 1800 {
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
            let lowerVoiced = voiced.lowercased()
            guard lowerVoiced.contains("the author") || lowerVoiced.contains("the team") else { return .quoteStands(picked) }
            let out = try await generate(PageSlots.self, instructions: Self.lineInstructions,
                                         prompt: "Lens looks for: \(lens.looksFor).\nSentence: \(voiced)")
            let check = Self.buildPageLine(who: out.who, action: out.action, reason: out.reason, result: out.result,
                                           sentence: voiced, lensId: lens.id, lensWords: lens.looksFor)
            if let line = check.line { return .line(line, sentence: picked) }
            // A failed line still reads well: show the sentence in the author's third person, made by the app.
            let fallback: String? = voiced != picked && (voiced.hasPrefix("The author") || voiced.hasPrefix("The team")) ? voiced : nil
            let raw = "who: \(out.who) · action: \(out.action) · reason: \(out.reason) · result: \(out.result)"
            return .quote(picked, rejected: raw, why: check.why, voiced: fallback)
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
        // "worried" and "worries" → "worri" → "worry", so they match "worry" (v0.1.29 self-test).
        if w.count > 3, w.hasSuffix("i") { w.removeLast(); w += "y" }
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

    /// Verbs a lens may open the action with even when the sentence words it differently.
    static let lensVerbs = "felt was were became decided agreed chose watched tracked counted saw noticed went moved worked"

    /// Pronouns the page line never uses: "you" belongs to Kole's question; the author's I/my/we became "the author".
    static let pageBanned: Set<String> = ["you", "your", "yours", "yourself", "i", "me", "my", "mine", "we", "us", "our", "ours"]

    /// One piece of a page line or connection, tidied: no quotes, no end punctuation, no "(empty)".
    static func cleanSlot(_ raw: String, dropping leads: [String] = []) -> String {
        var t = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”\n*"))
        while let last = t.last, ".,;:!".contains(last) { t.removeLast() }
        if ["(empty)", "empty", "none", "n/a", "-"].contains(t.lowercased()) { return "" }
        var changed = true
        while changed {
            changed = false
            for lead in leads where t.lowercased().hasPrefix(lead + " ") {
                t = String(t.dropFirst(lead.count + 1))
                changed = true
            }
        }
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// Lowercases a piece's first letter unless its first word is capitalised in the sentence (a name).
    static func lowerFirst(_ piece: String, in sentence: String) -> String {
        guard let first = piece.split(separator: " ").first else { return piece }
        let word = String(first).trimmingCharacters(in: .punctuationCharacters)
        let isName = sentence.split(separator: " ").dropFirst().contains { String($0).trimmingCharacters(in: .punctuationCharacters) == word }
            && word.first?.isUppercase == true
        return isName ? piece : piece.prefix(1).lowercased() + piece.dropFirst()
    }

    /// The lens card's checks, piece by piece, then the line built from a frame for the lens.
    /// Each piece must keep a word of the sentence and may add up to three of its own (room to phrase it),
    /// and the action must open with the sentence's own verb (so filler like "faced" can't creep in).
    static func buildPageLine(who: String, action: String, reason: String, result: String,
                              sentence: String, lensId: String, lensWords: String = "") -> (line: String?, why: String) {
        let act = lowerFirst(cleanSlot(action, dropping: ["the author", "the author's team", "the team", "they", "and"]), in: sentence)
        var because = lowerFirst(cleanSlot(reason, dropping: ["because", "since", "as"]), in: sentence)
        var outcome = lowerFirst(cleanSlot(result, dropping: ["so", "and", "which", "that", "it showed", "showed", "and it showed"]), in: sentence)
        guard !act.isEmpty else { return (nil, "gives no action") }
        let sentenceStems = stems(sentence)
        let allowed = sentence + " " + reportingWords + " " + lensWords + " " + lensVerbs
        for (name, piece) in [("action", act), ("reason", because), ("result", outcome)] where !piece.isEmpty {
            guard !piece.contains("?") else { return (nil, "has a question in the \(name)") }
            let words = piece.split(separator: " ")
            guard words.count <= (name == "action" ? 22 : 16) else { return (nil, "has a long \(name) (\(words.count) words)") }
            let bare = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
            if let w = bare.first(where: { pageBanned.contains($0) }) { return (nil, "uses \"\(w)\" in the \(name)") }
            guard !stems(piece).intersection(sentenceStems).isEmpty else { return (nil, "has a \(name) that isn't from the sentence") }
            let added = newWords(in: piece, allowed: allowed)
            guard added.count <= 3 else { return (nil, "adds words to the \(name): \(added.joined(separator: ", "))") }
        }
        // The action opens with the sentence's own verb, or a plain verb the lens expects.
        // Plain words count too: stems() skips common words like "was" (v0.1.30 self-test).
        if let first = act.split(separator: " ").first {
            let verb = String(first)
            let plain = verb.lowercased().trimmingCharacters(in: .punctuationCharacters)
            let words = Set((sentence + " " + lensVerbs).lowercased().split(separator: " ")
                .map { String($0).trimmingCharacters(in: .punctuationCharacters) })
            let ok = words.contains(plain) || stems(sentence + " " + lensVerbs).contains(stem(verb))
            guard ok else { return (nil, "opens with a verb that isn't the sentence's (\"\(verb)\")") }
        }
        // A piece that only repeats the action adds nothing.
        if !because.isEmpty, act.lowercased().contains(because.lowercased()) { because = "" }
        if !outcome.isEmpty, act.lowercased().contains(outcome.lowercased()) { outcome = "" }
        // The joining word comes from the sentence: "…to cut hours rather than lose a person", not "because lose a person".
        let link = because.isEmpty ? nil : connective(before: because, in: sentence)
        let causal = link == nil || ["because", "since", "as"].contains(link!)
        let teamOK = sentence.lowercased().contains("the team")
        let subject = who.lowercased() == "the team" && teamOK ? "the team" : "the author"
        let flip = sentence.count % 2 == 1      // a little variety, the same answer every time for one sentence
        var line: String
        if !causal, let link {
            line = "\(subject) \(act) \(link) \(because)"
        } else {
        switch lensId {
        case "dervin":      // how the author felt, and the pressure behind it
            if !because.isEmpty { line = flip && !because.hasPrefix("of ") ? "Because \(because), \(subject) \(act)" : "\(subject) \(act), because \(because)" }
            else if !outcome.isEmpty { line = "\(subject) \(act), so \(outcome)" }
            else { line = "\(subject) \(act)" }
        case "weick":       // the group and what it decided
            if !outcome.isEmpty { line = "\(subject) \(act), so \(outcome)" }
            else if !because.isEmpty { line = "\(subject) \(act), because \(because)" }
            else { line = "\(subject) \(act)" }
        case "russell":     // the evidence they relied on
            if !outcome.isEmpty { line = "\(subject) \(act), and it showed \(outcome)" }
            else { line = "\(subject) \(act)" }
        case "klein":       // the steps they went through
            line = "\(subject) \(act)"
        default:            // causes and effects, systems pressing in
            if !because.isEmpty, !because.hasPrefix("of ") { line = "\(because), so \(subject) \(act)" }
            else if !outcome.isEmpty { line = "\(subject) \(act), so \(outcome)" }
            else if !because.isEmpty { line = "\(subject) \(act), because \(because)" }
            else { line = "\(subject) \(act)" }
        }
        }
        line = lessRepetition(line.prefix(1).uppercased() + line.dropFirst())
        let count = line.split(separator: " ").count
        guard count >= 4 else { return (nil, "too short") }
        guard count <= 34 else { return (nil, "too long (\(count) words)") }
        let lower = line.lowercased()
        let exampleOnly = PageFinder.keywords(["nurses handovers clinic regional voted shifts buddy rota alone"])
            .filter { !sentence.lowercased().contains($0) }
        guard !exampleOnly.contains(where: { lower.contains($0) }) else { return (nil, "copies the instructions' example") }
        return (line + ".", "")
    }

    /// The joining words just before `piece` in the sentence ("rather than", "so that", "because"…), if any.
    static func connective(before piece: String, in sentence: String) -> String? {
        let words = piece.split(separator: " ").prefix(3).joined(separator: " ")
        guard !words.isEmpty, let r = sentence.range(of: words, options: .caseInsensitive) else { return nil }
        let before = sentence[..<r.lowerBound].lowercased()
            .trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
        for joiner in ["rather than", "instead of", "so that", "in order to", "because", "since", "after", "until", "unless", "so"]
            where before.hasSuffix(" " + joiner) || before == joiner {
            return joiner
        }
        return nil
    }

    // MARK: Zu-zu's walk

    /// The model gives the pieces of one connection; the app builds "from + verb + to" and adds the strength,
    /// value and feeling itself (v0.1.24 self-test: the model copied an example's reason and invented reasons).
    static let linkInstructions = """
    You are Zu-zu, a student who only knows the beliefs a learner gave you.
    You give the pieces of one spoken sentence about ONE connection between two beliefs, talking to the learner as "you".
    The app builds the sentence as: from + verb + to.
    kind: how the first belief relates to the second.
    from: the first belief as a short phrase that can start a sentence. Keep its key words.
    A whole clause becomes a phrase: "the shift ran short" becomes "the shift running short".
    verb: one that says the push. For "strengthens": leads to, makes more likely, helps, makes possible.
    For "weakens": cuts down, makes less likely, works against, protects against.
    to: the second belief as a short phrase that fits after the verb. Keep its key words:
    "you felt rushed" becomes "you feeling rushed".
    No reasons, no feelings, no values, no advice, no questions. Never say "I".

    Example. From belief: you worked double shifts. To belief: tired mistakes. Push: strengthens (a lot).
    kind: causes. from: working double shifts. verb: leads to. to: tired mistakes.

    Example. From belief: a buddy system. To belief: tired mistakes. Push: weakens.
    kind: protects against. from: a buddy system. verb: cuts down. to: tired mistakes.

    Example. From belief: the shift ran short. To belief: you felt rushed. Push: strengthens.
    kind: causes. from: the shift running short. verb: makes more likely. to: you feeling rushed.

    Example. From belief: the ward was understaffed. To belief: patients got quick answers. Push: weakens.
    kind: undermines. from: the ward being understaffed. verb: makes less likely. to: quick answers for patients.
    """

    /// One connection in Zu-zu's words, or nil when the model is off or its pieces fail a check
    /// (the caller then uses NovaWalker's plain wording).
    func linkSentence(_ fact: LinkFact) async -> String? {
        await linkSentenceDetail(fact).sentence
    }

    /// The same, with what the model gave and which check failed (for the AI self-test).
    func linkSentenceDetail(_ fact: LinkFact) async -> (sentence: String?, raw: String, why: String) {
        guard isAvailable else { return (nil, "", "couldn't run (Apple Intelligence is off)") }
        #if canImport(FoundationModels)
        let prompt = "From belief: \(fact.from)\nTo belief: \(fact.to)\nPush: \(fact.push)"
        let out: LinkSlots
        do {
            out = try await generate(LinkSlots.self, instructions: Self.linkInstructions, prompt: prompt)
        } catch {
            return (nil, "", "couldn't run (\(Self.friendly(error)))")
        }
        let check = Self.buildLink(kind: out.kind, from: out.from, verb: out.verb, to: out.to, fact: fact)
        let raw = "[\(out.kind)] \(out.from) | \(out.verb) | \(out.to)"
        return (check.sentence.map { $0 + NovaWalker.valueAndFeeling(fact) }, raw, check.why)
        #else
        return (nil, "", "couldn't run (Foundation Models isn't in this SDK)")
        #endif
    }

    /// The verbs a connection may use, by direction.
    static let raisingVerbs: Set<String> = ["leads to", "makes more likely", "helps", "makes possible"]
    static let loweringVerbs: Set<String> = ["cuts down", "makes less likely", "works against", "protects against"]

    /// "from + verb + to", with the strength said by the app: "strongly leads to", "makes … much more likely".
    /// A clause-shaped belief keeps the learner's own words: "makes it much more likely that you felt trapped".
    static func linkFrame(verb: String, from: String, to: String, toBelief: String, strength: Strength) -> String {
        let much = strength == .high ? "much " : strength == .low ? "a little " : ""
        let adverb = strength == .high ? "strongly " : strength == .low ? "slightly " : ""
        // A from-phrase still shaped like a clause can't be a sentence's subject ("The team decided together makes it
        // less likely…", v0.1.31 self-test), so it becomes the reason: "Because the team decided together, it's less likely that…".
        if isClausePhrase(from) {
            let up = raisingVerbs.contains(verb)
            let likely = "\(much)\(up ? "more" : "less") likely"
            let cause = "Because " + lowerCommonFirst(from)
            if NovaWalker.isClause(toBelief) { return "\(cause), it's \(likely) that \(toBelief)" }
            return "\(cause), \(to) is \(likely)"
        }
        if NovaWalker.isClause(toBelief) {
            if verb == "makes more likely" { return "\(from) makes it \(much)more likely that \(toBelief)" }
            if loweringVerbs.contains(verb) { return "\(from) makes it \(much)less likely that \(toBelief)" }
        }
        switch verb {
        case "helps": return "\(from) \(adverb)helps lead to \(to)"
        case "makes more likely": return "\(from) makes \(to) \(much)more likely"
        case "makes less likely": return "\(from) makes \(to) \(much)less likely"
        case "makes possible": return "\(from) makes \(to) possible"
        default: return "\(from) \(adverb)\(verb) \(to)"
        }
    }

    /// Lowercases the first letter only for common opening words ("The team…" → "the team…"), never a name.
    static func lowerCommonFirst(_ phrase: String) -> String {
        let common: Set<String> = ["the", "a", "an", "they", "it", "this", "that", "these", "those", "you", "your", "their", "his", "her", "its", "some", "every", "each"]
        guard let first = phrase.split(separator: " ").first, common.contains(first.lowercased()) else { return phrase }
        return phrase.prefix(1).lowercased() + phrase.dropFirst()
    }

    /// A phrase that is still a clause ("the team decided together"), not a noun or "-ing" phrase ("deciding together").
    static func isClausePhrase(_ phrase: String) -> Bool {
        let words = phrase.lowercased().split(separator: " ").map { String($0).trimmingCharacters(in: .punctuationCharacters) }
        guard !words.contains(where: { $0.count > 4 && $0.hasSuffix("ing") }) else { return false }
        return NovaWalker.isClause(phrase)
    }

    /// Zu-zu's checks, piece by piece (rules doc, Zu-zu rules 3 to 5), then the sentence built from the pieces.
    /// Each belief phrase must keep at least half of its belief's words and may add up to three of its own.
    static func buildLink(kind: String, from: String, verb: String, to: String, fact: LinkFact) -> (sentence: String?, why: String) {
        // The verb must agree with the push. The kind label isn't checked: the model often labels a right
        // sentence wrongly (v0.1.30 self-test), and the verb list already sets the direction.
        let verbs = fact.effect == .raises ? raisingVerbs : loweringVerbs
        guard verbs.contains(verb) else { return (nil, "the verb \"\(verb)\" doesn't match a connection that \(fact.effect == .raises ? "raises" : "lowers")") }
        let start = cleanSlot(from, dropping: ["from:", "from"])
        let end = cleanSlot(to, dropping: ["to:"])
        let beliefs = (fact.from + " " + fact.to).lowercased()
        let reasons = ["because", "you value", "you care", "you want", "you need", "it felt", "felt like"].filter { !beliefs.contains($0) }
        for (piece, belief) in [(start, fact.from), (end, fact.to)] {
            guard !piece.isEmpty else { return (nil, "leaves out the belief \"\(belief)\"") }
            guard !piece.contains("?") else { return (nil, "is a question") }
            let words = piece.split(separator: " ")
            guard words.count <= 14 else { return (nil, "has a long phrase for \"\(belief)\"") }
            let bare = words.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
            // Zu-zu never takes the learner's "I" as its own.
            if let w = bare.first(where: { ["i", "me", "my", "mine", "myself", "i'm", "i've"].contains($0) }) { return (nil, "uses \"\(w)\"") }
            let keys = stems(belief)
            if !keys.isEmpty {
                let found = keys.intersection(stems(piece)).count
                guard found * 2 >= keys.count else { return (nil, "drops the belief \"\(belief)\"") }
            }
            let added = newWords(in: piece, allowed: belief + " being having feeling getting")
            guard added.count <= 3 else { return (nil, "adds new words: \(added.joined(separator: ", "))") }
            if let phrase = reasons.first(where: { piece.lowercased().contains($0) }) { return (nil, "adds a reason or feeling (\"\(phrase)\")") }
        }
        let sentence = linkFrame(verb: verb, from: start, to: lowerFirst(end, in: fact.to), toBelief: fact.to, strength: fact.strength)
        return (NovaWalker.capitalized(sentence) + ".", "")
    }

}
