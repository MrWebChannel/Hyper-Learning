import Foundation

// The session rulebook (spec: "The session rulebook (state machine)").
// build → test Zu-zu → find the break → ONE question → repair → test again … → reflect.
// The app moves between steps only through `Rulebook.next`, never because the AI decided to.
// Its main job is stopping the AI from lecturing: in each step the AI may do one small, named job, and nothing else.

/// Something that happened in a session. The rulebook turns (step, trigger) into the next step, or refuses it.
enum Trigger: Equatable {
    /// Ask Zu-zu, play from a card, or "what happens if". The caller also checks ≥ 3 cards and ≥ 2 arrows.
    case startTest
    /// A walk or a simulation has ended: look for a break.
    case runFinished
    /// The app found a break that needs ONE question.
    case breakFound(BreakKind)
    /// The learner judged that the page disagrees: step back to the sense-making prompt they were on (Kole, 2026-12-14).
    case pageDisagrees
    /// Nothing is broken this time.
    case noBreak
    /// The learner answered the question.
    case answered
    /// "I don't know yet": kept as an open question.
    case dontKnowYet
    /// "It ends there": the dead end is an outcome, not a gap.
    case endsThere
    /// The learner pressed Stop mid-run, or there is nothing to test again.
    case backToBuild
    /// "Skip for now" in repair.
    case skipRepair
    /// The learner pressed Reflect (or said yes to the idle pop-up).
    case pressReflect
    /// Reflection is done: this session ends and a new one starts at build.
    case reflected
}

/// The AI's named jobs. A job the current step doesn't allow is never asked for.
enum AIJob: String {
    case rewriteLensQuestion   // Kole's lens question, tailored to the page being read
    case suggestCards          // [later] card ideas from the passage on screen, as Proposals
    case matchAskToCard        // which card a typed or spoken question is about
    case wordWalk              // Zu-zu's walk in spoken words (no new ideas)
    case findPage              // [later] rank passages for a set of cards (keywords do this today, no AI)
    case draftQuestion         // ONE open question for a break, through the break's lens
}

enum Rulebook {

    /// The only place a step can change.
    static func next(_ step: SessionStep, on trigger: Trigger) -> SessionStep? {
        switch (step, trigger) {
        // Testing starts from building, from repair ("Test again"), from a page check, or restarts a run.
        // Not from ask (answer the one question first) and not from reflect.
        case (.build, .startTest), (.repair, .startTest), (.findBreak, .startTest), (.testNova, .startTest):
            return .testNova
        case (.testNova, .runFinished):
            return .findBreak
        case (.testNova, .backToBuild), (.repair, .backToBuild):
            return .build
        case (.findBreak, .breakFound(let kind)) where kind.asksAQuestion:
            return .ask
        case (.findBreak, .pageDisagrees), (.findBreak, .noBreak):
            return .build
        case (.ask, .answered):
            return .repair
        case (.ask, .dontKnowYet):
            return .reflect
        case (.ask, .endsThere):
            return .build
        case (.repair, .skipRepair):
            return .reflect
        // Reflect works from every step but itself (Kole, v0.1.33): an open question is set aside, a run is stopped first.
        case (.build, .pressReflect), (.repair, .pressReflect), (.findBreak, .pressReflect), (.ask, .pressReflect):
            return .reflect
        case (.reflect, .reflected):
            return .build
        default:
            return nil
        }
    }

    /// What the AI may do in each step. Everything else is refused, so it cannot lecture.
    static func allows(_ job: AIJob, in step: SessionStep) -> Bool {
        switch step {
        case .build: return job == .rewriteLensQuestion || job == .suggestCards
        case .testNova: return job == .matchAskToCard || job == .wordWalk
        case .findBreak: return job == .findPage
        case .ask: return job == .draftQuestion
        case .repair, .reflect: return false
        }
    }

    /// Which break is asked about first (Kole, 2026-12-14): dead end, then disagreement, then feeling gap, then missing bridge.
    static let breakOrder: [BreakKind] = [.deadEnd, .bookDisagrees, .feelingGap, .missingBridge]

    /// Only one question at a time (I-10): the single most important break.
    static func mostImportant(_ breaks: [Break]) -> Break? {
        breaks.min { rank($0.kind) < rank($1.kind) }
    }

    private static func rank(_ kind: BreakKind) -> Int { breakOrder.firstIndex(of: kind) ?? breakOrder.count }

    /// The lens whose kind of question fits the break (Kole's five Empathic Sense Making lenses).
    /// A page disagreement asks no question: it steps back to the lens the learner was on.
    static func lensId(for kind: BreakKind) -> String? {
        switch kind {
        case .deadEnd: return "weick"          // #2 Map Activity with Players: who acts next, what happens next?
        case .feelingGap: return "dervin"      // #1 Probe Situation: how do you feel about it?
        case .missingBridge: return "klein"    // #4 Brain Tool: your own frame or mental model
        case .bookDisagrees: return nil
        }
    }

    /// After this long with no input, offer the Reflect pop-up once (Kole, 2026-12-14).
    static let idleBeforeReflectOffer: TimeInterval = 60

    /// The quiet pause at the start of reflect (spec: "Pauses 10 s").
    static let reflectPause: TimeInterval = 10
}

extension BreakKind {
    /// A page disagreement sends the learner back to sense-making instead of asking a question.
    var asksAQuestion: Bool { self != .bookDisagrees }
}
