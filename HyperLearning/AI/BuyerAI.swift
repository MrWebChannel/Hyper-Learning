import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// The AI's two small jobs in the buyer test: hear which point a line touched, and reword the one line the rules chose.
// It never decides how the buyer feels or what he agrees to (BuyerCall does).
// The examples come from an invented hospital night shift, so the model can't copy them into an answer.

#if canImport(FoundationModels)
@Generable
struct BuyerHeard {
    @Guide(description: "The number of the point the line is mostly about. 0 if it is about none of them.")
    var first: Int
    @Guide(description: "The number of a second point the line clearly states too. 0 if there is none.")
    var second: Int
    @Guide(description: "How clearly the line is about the first point.", .anyOf(["clear", "unsure", "none"]))
    var fit: String
}

@Generable
struct BuyerWording {
    @Guide(description: "The reply, one or two short spoken sentences with the same meaning as the given line.")
    var say: String
}
#endif

extension AITasks {

    static let hearInstructions = """
    You listen to one spoken line and pick which point on a numbered list it is about.
    Match by meaning, not by words. The speaker may be using English as a second language.
    Answer 0 with fit "none" for small talk, for a line about something else, or for a line that says nothing.
    Give a second number only when the line clearly states two points.

    Example list: 1. the nurses are short of staff. 2. handover notes go missing. 3. a buddy system for new nurses.
    Line: There were not enough people on the ward last night. Answer: first 1, second 0, fit clear.
    Line: Pair each new nurse with somebody, and the notes won't disappear. Answer: first 3, second 2, fit clear.
    Line: The parking there is terrible. Answer: first 0, second 0, fit none.
    """

    /// Which of the buyer's points a line touched. Each sentence is heard on its own, so a short pitch can touch several.
    func hearBuyerPoints(_ said: String) async -> BuyerMatch {
        guard isAvailable else { return BuyerCall.keywordMatch(said) }
        #if canImport(FoundationModels)
        let points = BuyerCall.points
        let list = points.enumerated().map { "\($0.offset + 1). \($0.element.about)" }.joined(separator: "\n")
        var pieces = PageFinder.sentences(said)
        if pieces.count > 4 { pieces = Array(pieces.prefix(3)) + [pieces.dropFirst(3).joined(separator: " ")] }
        var ids: Set<String> = []
        var guesses: Set<String> = []
        for piece in pieces {
            do {
                let out = try await generate(BuyerHeard.self, instructions: Self.hearInstructions,
                                             prompt: "Points:\n\(list)\n\nLine: \(piece)")
                let found = [out.first, out.second].filter { (1...points.count).contains($0) }.map { points[$0 - 1].id }
                if out.fit == "clear" { ids.formUnion(found) } else if out.fit == "unsure" { guesses.formUnion(found) }
            } catch {
                return BuyerCall.keywordMatch(said)
            }
        }
        let heard = ids.isEmpty ? guesses : ids
        return BuyerMatch(points: points.map(\.id).filter { heard.contains($0) }, sure: !ids.isEmpty, by: "AI")
        #else
        return BuyerCall.keywordMatch(said)
        #endif
    }

    static let wordInstructions = """
    You put one line into the words of \(BuyerCall.name), a busy, polite operations manager on a phone call.
    Keep the meaning of the given line exactly. Say it as an answer to what the caller just said.
    One or two short sentences, first person. No new facts, names, numbers, promises or questions.

    Example. Caller: Your nurses look worn out. Line: We were two nurses short all winter.
    say: You're right, we were short two nurses the whole winter.
    """

    /// The chosen line in fresher words, or nil with the reason when the wording fails a check.
    func rewordBuyerLine(_ line: String, after said: String) async -> (say: String?, why: String) {
        guard isAvailable else { return (nil, "Apple Intelligence is off") }
        #if canImport(FoundationModels)
        do {
            let out = try await generate(BuyerWording.self, instructions: Self.wordInstructions,
                                         prompt: "Caller: \(said)\nLine: \(line)")
            let say = out.say.trimmingCharacters(in: CharacterSet(charactersIn: " \"“”\n"))
            if let why = Self.buyerWordingProblem(say, line: line) { return (nil, "\(why): \(say)") }
            return (say, "")
        } catch {
            return (nil, Self.friendly(error))
        }
        #else
        return (nil, "Foundation Models isn't in this SDK")
        #endif
    }

    /// Why a wording can't be used, or nil when it's fine.
    static func buyerWordingProblem(_ say: String, line: String) -> String? {
        let words = say.split(separator: " ").count
        guard words >= 3 else { return "too short" }
        guard words <= 32 else { return "too long" }
        guard !say.contains("?") else { return "asks a question" }
        if say.contains(where: \.isNumber), !line.contains(where: \.isNumber) { return "adds a number" }
        let keys = stems(line)
        guard keys.intersection(stems(say)).count * 2 >= keys.count else { return "drops the point" }
        let added = newWords(in: say, allowed: line + " yes right true honestly really think know")
        guard added.count <= 4 else { return "adds words (\(added.joined(separator: ", ")))" }
        // "Changing every kitchen isn't a risk" keeps the words and flips the meaning.
        let no: Set<String> = ["no", "not", "never", "nobody", "nothing", "can't", "don't", "isn't", "won't", "doesn't", "didn't", "wouldn't", "couldn't", "wasn't", "aren't"]
        func negatives(_ t: String) -> Bool {
            t.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
                .split { !$0.isLetter && $0 != "'" }.contains { no.contains(String($0)) }
        }
        guard negatives(say) == negatives(line) else { return "may flip the meaning" }
        return nil
    }
}
