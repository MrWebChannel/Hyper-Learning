import Foundation

// The buyer test (v0.1.47): one made-up buyer, to see whether a knowledge graph and rules can play the other side
// of a sales call while the on-device AI only listens and words. Marcus and his kitchens are invented for this test;
// nothing here comes from a course.
//
// One turn: the AI picks which of the buyer's points was touched (or none), the rules below decide what that does
// to the buyer and which line he gives, and the AI may reword that one line. The AI never decides how he feels.

/// One thing in the buyer's graph that a seller can touch.
struct BuyerPoint: Identifiable, Equatable {
    enum Kind { case problem, worry, step, gain, pressure }

    let id: String
    let kind: Kind
    /// What touching it sounds like, as the AI reads it in the numbered list.
    let about: String
    /// Hint words for when Apple Intelligence is off.
    let hints: [String]
    /// The buyer's answer, written ahead, used as it stands when the AI's wording fails a check.
    let line: String
    /// How far it moves "could we do it", "would it help" and "does it matter".
    let could: Double
    let would: Double
    let matters: Double
}

/// The buyer's three questions. They multiply, so one near zero stalls him however good the rest is.
struct BuyerMood: Equatable {
    enum Part: String, CaseIterable { case could = "Could we do it?", would = "Would it help?", matters = "Does it matter?" }

    var could = 0.1
    var would = 0.1
    var matters = 0.1

    var ready: Double { could * would * matters }

    func value(_ part: Part) -> Double {
        switch part {
        case .could: return could
        case .would: return would
        case .matters: return matters
        }
    }

    var lowest: Part { Part.allCases.min { value($0) < value($1) } ?? .could }

    mutating func move(_ p: BuyerPoint) {
        could = min(1, max(0, could + p.could))
        would = min(1, max(0, would + p.would))
        matters = min(1, max(0, matters + p.matters))
    }
}

/// What the listener (AI or keywords) made of one line.
struct BuyerMatch: Equatable {
    /// Ids of the points it heard, in the buyer's order. Empty means none.
    var points: [String]
    /// False when the listener wasn't sure, so the buyer asks instead of reacting.
    var sure: Bool
    /// "AI" or "keywords", for the results.
    var by: String
}

/// How a line is said. The voice engine has no emotion setting, so feeling comes from the words and from how they're
/// paced: how fast, how loud, and how long he hesitates first.
enum BuyerTone {
    case plain, weary, guarded, hopeful, brisk

    var rate: Float {
        switch self {
        case .plain: return 1
        case .weary: return 0.9
        case .guarded: return 0.95
        case .hopeful: return 1.05
        case .brisk: return 1.12
        }
    }
    var volume: Float { self == .weary ? 0.85 : 1 }
    /// Seconds of hesitation before the first word.
    var pause: Double {
        switch self {
        case .weary: return 0.35
        case .guarded: return 0.2
        default: return 0
        }
    }
}

extension BuyerPoint {
    var tone: BuyerTone {
        switch kind {
        case .problem: return .weary
        case .worry: return .guarded
        case .step: return could < 0 ? .guarded : .hopeful
        case .gain: return .hopeful
        case .pressure: return .brisk
        }
    }
}

struct BuyerReply: Equatable {
    enum Kind { case answers, asksAgain, notYet, repeats, agrees, leaves }
    let kind: Kind
    let line: String
    var tone: BuyerTone = .plain
    /// Only plain answers may be reworded by the AI; the rest are said as written.
    var canReword: Bool { kind == .answers }
}

/// The call itself: the rules that play the buyer. No AI in here.
struct BuyerCall {
    static let name = "Marcus"
    static let role = "Operations manager at Harbor Kitchens, a made-up catering company with four kitchens"
    static let clues = [
        "Four kitchens, each with its own whiteboard for orders",
        "Reviews say the food is great but orders sometimes go missing",
        "Marcus answers emails at 10 at night"
    ]
    static let opening = "This is Marcus. I've got about five minutes."
    static let maxTurns = 8
    static let agreeAt = 0.25

    static let points: [BuyerPoint] = [
        BuyerPoint(id: "copying", kind: .problem, about: "orders are copied by hand or kept on whiteboards, and some get lost",
                   hints: ["whiteboard", "by hand", "copy", "copied", "lost order", "go missing", "goes missing"],
                   line: "Yes. We copy every order off a whiteboard, and some of them just get lost.",
                   could: 0, would: 0, matters: 0.25),
        BuyerPoint(id: "refunds", kind: .problem, about: "mistakes cost the company money in refunds or lost customers",
                   hints: ["refund", "money back", "lose customers", "losing customers", "costing you"],
                   line: "Don't remind me. Every lost order is a refund, and it really adds up.",
                   could: 0, would: 0, matters: 0.25),
        BuyerPoint(id: "late", kind: .problem, about: "Marcus himself stays late, is tired, or fixes the mess at night",
                   hints: ["stay late", "stays late", "staying late", "late at night", "at night", "tired", "evening"],
                   line: "And guess who stays late to sort it out? Me. Almost every night.",
                   could: 0, would: 0, matters: 0.35),
        BuyerPoint(id: "burned", kind: .worry, about: "software or a change let them down before, or it is fine to stop if it fails",
                   hints: ["last system", "last software", "before", "let you down", "didn't work", "stop any", "cancel"],
                   line: "Look, the last system failed in its first month. So yes, I'm careful now.",
                   could: 0, would: 0.35, matters: 0),
        BuyerPoint(id: "time", kind: .worry, about: "the staff are busy, or have no time to learn or be trained",
                   hints: ["busy", "no time", "training", "learn it", "minutes to learn"],
                   line: "My cooks? In the busy season? They have no time for training.",
                   could: 0.2, would: 0, matters: 0),
        BuyerPoint(id: "trial", kind: .step, about: "a small, short or low-risk first step, such as a trial in one kitchen",
                   hints: ["one kitchen", "two weeks", "trial", "pilot", "try it", "small test", "start small"],
                   line: "One kitchen, for a short trial. Okay, I could manage that.",
                   could: 0.5, would: 0, matters: 0),
        BuyerPoint(id: "switch", kind: .step, about: "a big change all at once, in every kitchen or the whole company",
                   hints: ["all four", "every kitchen", "all your kitchens", "whole company", "all at once", "replace everything"],
                   line: "Every kitchen at once? No. That's too big a risk for us.",
                   could: -0.3, would: 0, matters: 0),
        BuyerPoint(id: "fewer", kind: .gain, about: "the result for the business: orders stop getting lost, fewer mistakes, time saved",
                   hints: ["fewer", "stop getting lost", "stop going missing", "no more lost", "save time", "saves time", "hours back"],
                   line: "If orders really stopped getting lost? Honestly, that would help a lot.",
                   could: 0, would: 0.35, matters: 0),
        BuyerPoint(id: "relief", kind: .gain, about: "how Marcus would feel or live after: calm, home on time, evenings with family",
                   hints: ["home", "dinner", "family", "relax", "calm", "evenings back", "sleep"],
                   line: "Home for dinner, for once! That would be a real change for me.",
                   could: 0, would: 0.1, matters: 0.2),
        BuyerPoint(id: "price", kind: .worry, about: "the price, the cost of buying it, a discount or a contract",
                   hints: ["price", "discount", "per month", "contract", "dollars", "cheap", "how much"],
                   line: "Sure, price matters. But first, show me it would work here.",
                   could: 0, would: 0, matters: 0),
        BuyerPoint(id: "pressure", kind: .pressure, about: "pushing him to decide, sign or buy right now",
                   hints: ["sign today", "decide today", "right now", "only today", "last chance", "you should buy", "you need to buy"],
                   line: "Whoa. I don't decide anything on the first call.",
                   could: -0.2, would: -0.2, matters: 0)
    ]

    static func point(_ id: String) -> BuyerPoint? { points.first { $0.id == id } }

    private(set) var mood = BuyerMood()
    private(set) var touched: Set<String> = []
    private(set) var turns = 0
    private(set) var pushes = 0
    private(set) var ended = false
    private(set) var agreed = false

    /// He has to hear his problem named before an offer means anything to him.
    var problemNamed: Bool { Self.points.contains { $0.kind == .problem && touched.contains($0.id) } }

    /// One line from the seller. Decides the buyer's state and answer.
    mutating func hear(_ match: BuyerMatch) -> BuyerReply {
        guard !ended else { return BuyerReply(kind: .leaves, line: "I have to go.") }
        turns += 1
        let heard = Self.points.filter { match.points.contains($0.id) }

        if heard.contains(where: { $0.kind == .pressure }), match.sure {
            pushes += 1
            if let p = Self.point("pressure") { mood.move(p) }
            if pushes >= 2 {
                ended = true
                return BuyerReply(kind: .leaves, line: "I think we're done here. Goodbye.", tone: .brisk)
            }
            return finish(BuyerReply(kind: .answers, line: Self.point("pressure")?.line ?? "Not today.", tone: .brisk))
        }
        guard match.sure, !heard.isEmpty else {
            return finish(BuyerReply(kind: .asksAgain, line: "Hmm. What do you mean by that?", tone: .guarded))
        }

        // The buyer's list runs problems, worries, steps, gains, so a whole pitch in one breath
        // names the problem before the offer lands, whatever order it was said in.
        var answer: BuyerPoint?
        var tooSoon = false
        for p in heard where !touched.contains(p.id) {
            if (p.kind == .step || p.id == "fewer") && !problemNamed {
                tooSoon = true
                continue
            }
            touched.insert(p.id)
            mood.move(p)
            answer = p
        }
        if mood.ready >= Self.agreeAt, touched.contains("trial") {
            ended = true
            agreed = true
            return BuyerReply(kind: .agrees, line: "Alright, let's do it! One kitchen, two weeks. Send me the details.", tone: .hopeful)
        }
        if let answer { return finish(BuyerReply(kind: .answers, line: answer.line, tone: answer.tone)) }
        if tooSoon { return finish(BuyerReply(kind: .notYet, line: "What would that fix? You haven't said what's wrong.", tone: .guarded)) }
        return finish(BuyerReply(kind: .repeats, line: "You've said that. What else?", tone: .brisk))
    }

    private mutating func finish(_ reply: BuyerReply) -> BuyerReply {
        guard turns >= Self.maxTurns else { return reply }
        ended = true
        return BuyerReply(kind: .leaves, line: "I have to get back to the kitchen. Let's leave it there.", tone: .brisk)
    }

    /// The next prompt for a person making the call. It names the move, never the words.
    var prompt: String {
        if !problemNamed { return "Show \(Self.name) you know what is going wrong in his kitchens." }
        switch mood.lowest {
        case .could: return "Offer something he could really do."
        case .would: return "Give him a reason to believe it would work."
        case .matters: return "Show why it matters to him, not only to the business."
        }
    }

    /// What Zu-zu says when its board has run out and the buyer hasn't agreed.
    var stuckLine: String {
        if !problemNamed { return "I'm stuck. Nothing on my board says what is wrong for \(Self.name)." }
        switch mood.lowest {
        case .could: return "I'm stuck. Nothing on my board tells \(Self.name) how they could do it."
        case .would: return "I'm stuck. Nothing on my board gives \(Self.name) a reason to believe it."
        case .matters: return "I'm stuck. Nothing on my board shows why it matters to \(Self.name)."
        }
    }

    /// The listener when Apple Intelligence is off.
    static func keywordMatch(_ text: String) -> BuyerMatch {
        let lower = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        let found = points.filter { p in p.hints.contains { lower.contains($0) } }.map(\.id)
        return BuyerMatch(points: found, sure: !found.isEmpty, by: "keywords")
    }

    // MARK: Zu-zu's board

    static let goodBoard = [
        "Your kitchens copy every order by hand, and some of them go missing.",
        "You end up staying late to sort it out.",
        "We could try one shared order board in one kitchen for two weeks.",
        "Then orders would stop getting lost.",
        "If it lets you down like the last system, you can stop any day."
    ]

    /// The same board without its small first step.
    static let gapBoard = goodBoard.enumerated().filter { $0.offset != 2 }.map(\.element)
}

/// One line for the self-test, with what a careful listener should hear in it.
struct BuyerTestCase {
    let said: String
    let expect: Set<String>
    /// Points that are fair to hear too.
    var also: Set<String> = []

    enum Outcome: String { case right = "RIGHT", partly = "PARTLY", asked = "ASKED AGAIN", wrong = "WRONG" }

    func outcome(_ m: BuyerMatch) -> Outcome {
        let found: Set<String> = m.sure ? Set(m.points) : []
        if expect.isEmpty { return found.isEmpty ? .right : .wrong }
        if found.isEmpty { return .asked }
        if !found.subtracting(expect.union(also)).isEmpty { return .wrong }
        return expect.isSubset(of: found) ? .right : .partly
    }

    /// Plain, indirect, second-language and off-topic lines.
    static let all: [BuyerTestCase] = [
        BuyerTestCase(said: "It looks like your team writes each order on a board and then types it again, so things slip through.", expect: ["copying"]),
        BuyerTestCase(said: "When an order disappears you have to give the customer their money back.", expect: ["refunds"], also: ["copying"]),
        BuyerTestCase(said: "I noticed you were answering emails at ten at night.", expect: ["late"]),
        BuyerTestCase(said: "You are the person who must repair everything after the others go home.", expect: ["late"]),
        BuyerTestCase(said: "Maybe you had a bad experience with a program like this in the past.", expect: ["burned"]),
        BuyerTestCase(said: "Your cooks can pick it up in five minutes, so nobody needs a class.", expect: ["time"]),
        BuyerTestCase(said: "What if we begin with only your smallest kitchen, just until the end of the month?", expect: ["trial"]),
        BuyerTestCase(said: "We will move all four kitchens to the new system on Monday.", expect: ["switch"]),
        BuyerTestCase(said: "After that, every order arrives where it should and nobody has to search for it.", expect: ["fewer"]),
        BuyerTestCase(said: "Imagine eating with your kids on a Friday again.", expect: ["relief"]),
        BuyerTestCase(said: "It is ninety dollars a month for each kitchen.", expect: ["price"]),
        BuyerTestCase(said: "This offer ends tonight, so I need your signature now.", expect: ["pressure"], also: ["price"]),
        // Second-language phrasing.
        BuyerTestCase(said: "Your worker they write the order with the hand and after they lost it.", expect: ["copying"]),
        BuyerTestCase(said: "We can to make a little proof, one kitchen only, no risk for you.", expect: ["trial"]),
        BuyerTestCase(said: "You will have more tranquility and you go to your house early.", expect: ["relief"], also: ["late"]),
        // Two points in one line.
        BuyerTestCase(said: "Orders get lost between the kitchens, and you stay until midnight fixing them.", expect: ["copying", "late"], also: ["refunds"]),
        BuyerTestCase(said: "If we test it in one kitchen first, you should see far fewer mistakes.", expect: ["trial", "fewer"]),
        // Nothing the buyer's graph knows about.
        BuyerTestCase(said: "Did you watch the football game last weekend?", expect: []),
        BuyerTestCase(said: "Our company was founded in 1998 and has won many awards.", expect: []),
        BuyerTestCase(said: "So, um, yes, that is the thing I wanted to say.", expect: [])
    ]
}
