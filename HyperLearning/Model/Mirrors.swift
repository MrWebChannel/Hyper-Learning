import Foundation

/// How a mirror's parts are laid out on screen.
enum MirrorShape: String, Codable, CaseIterable, Identifiable {
    /// The lotus board, which has its own view.
    case lotus
    /// Rows of boxes (`MirrorModel.rows`).
    case boxes
    /// Two sides pushing on a line; each thought is an arrow with a strength.
    case forces
    /// Rings, the first part innermost.
    case rings
    /// Causes on the ribs, the first part is the head.
    case fishbone
    /// One line between two ends; each thought sits somewhere on it.
    case scale
    var id: String { rawValue }
}

/// The color a part is drawn in: the self is violet, what helps is teal, what hinders is coral.
enum MirrorTone: String, Codable { case plain, accent, good, bad }

/// One part of a mirror, with the question it asks.
struct MirrorPart: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var question: String
    var tone: MirrorTone = .plain
}

enum MirrorGroup: String, CaseIterable, Identifiable {
    case who, why, act, mine
    var id: String { rawValue }
    var title: String {
        switch self {
        case .who: return "Who am I?"
        case .why: return "Why do I think that?"
        case .act: return "What do I do about it?"
        case .mine: return "Mirrors I made"
        }
    }
}

/// A known way of looking at your own thinking. The models are other people's, credited in `credit`.
/// Every question here is our own wording, never copied from a book or a site. Kole may drop or reword any of them.
struct MirrorModel: Identifiable, Equatable {
    let id: String
    let name: String
    /// The question on its card.
    let question: String
    let group: MirrorGroup
    let shape: MirrorShape
    /// How to use it, in one or two sentences.
    let howTo: String
    /// What the look's title stands for, e.g. "The change you are weighing".
    let subject: String
    let parts: [MirrorPart]
    /// For `.boxes`: how many parts sit in each row, top to bottom.
    var rows: [Int] = []
    /// For `.scale`: the two ends of the line.
    var ends: (String, String) = ("", "")
    /// Zu-zu's last question, once every part holds a thought.
    let closing: String
    let credit: String
    /// Word stems in a thought that make this mirror worth suggesting.
    var hints: [String] = []
    /// Why Zu-zu suggests it.
    var why = ""

    static func == (a: MirrorModel, b: MirrorModel) -> Bool {
        a.id == b.id && a.name == b.name && a.question == b.question && a.shape == b.shape && a.parts == b.parts && a.rows == b.rows
    }

    /// The parts grouped into rows for `.boxes`. Parts left over after `rows` get a row each.
    var partRows: [[MirrorPart]] {
        var out: [[MirrorPart]] = []
        var i = 0
        for n in rows where n > 0 && i < parts.count {
            out.append(Array(parts[i..<min(parts.count, i + n)]))
            i += n
        }
        while i < parts.count { out.append([parts[i]]); i += 1 }
        return out
    }
}

private func part(_ id: String, _ title: String, _ question: String, _ tone: MirrorTone = .plain) -> MirrorPart {
    MirrorPart(id: id, title: title, question: question, tone: tone)
}

extension MirrorModel {
    static let lotusId = "lotus"

    /// On by default, for everyone. Mirrors that belong to a course arrive with its course package.
    static let builtIn: [MirrorModel] = whoAmI + whyDoIThinkThat + whatDoIDo

    private static let whoAmI: [MirrorModel] = [
        MirrorModel(id: lotusId, name: "Lotus", question: "What do my values add up to?", group: .who, shape: .lotus,
                    howTo: "", subject: "", parts: [], closing: "",
                    credit: "Identity matrix after Mats Urde and Stephen Greyser, 2016. Lotus Blossom after Yasuo Matsumura."),
        MirrorModel(id: "johari", name: "Johari window", question: "What do others see that I miss?", group: .who, shape: .boxes,
                    howTo: "Sort what you know about yourself by who else knows it. Ask someone you trust to help with the second box.",
                    subject: "The side of you in question",
                    parts: [part("open", "Known to me and to others", "What do you and the people around you both see?", .accent),
                            part("blind", "Others see it, I miss it", "What has someone told you about yourself that surprised you?", .bad),
                            part("hidden", "I keep it to myself", "What do you know about yourself that you haven't said out loud?"),
                            part("unknown", "Nobody knows yet", "What might you find out about yourself if things got hard?")],
                    rows: [2, 2], closing: "Which hidden thing would make the most difference if one person knew it?",
                    credit: "After Joseph Luft and Harrington Ingham, 1955.",
                    hints: ["see me", "think i", "thinks i", "told me", "feedback", "notice", "come across", "seen as"],
                    why: "This is about how others see you."),
        MirrorModel(id: "swot", name: "SWOT", question: "Where am I strong or exposed?", group: .who, shape: .boxes,
                    howTo: "The top row is about you. The bottom row is about what is around you.",
                    subject: "What you are sizing yourself up for",
                    parts: [part("strong", "Strong at", "What do you do well that you can count on here?", .good),
                            part("weak", "Weak at", "What do you tend to do badly, or avoid?", .bad),
                            part("chance", "Openings", "What around you could work in your favor?", .good),
                            part("threat", "Dangers", "What around you could hurt this?", .bad)],
                    rows: [2, 2], closing: "Which strength could you use on your biggest danger?",
                    credit: "SWOT grew out of 1960s business planning. Its exact origin is debated.",
                    hints: ["good at", "bad at", "strength", "strong at", "weak at", "skill", "compete"],
                    why: "You are weighing what you're good and bad at."),
        MirrorModel(id: "influence", name: "Sources of influence", question: "Why do people listen to me?", group: .who, shape: .boxes,
                    howTo: "Put each reason people follow your lead where it belongs. Empty boxes are worth a look too.",
                    subject: "The people you want to move",
                    parts: [part("expert", "What I know", "What do you know that makes them listen?"),
                            part("trust", "Trust", "Who follows you because they like or respect you?", .accent),
                            part("role", "My role", "What can you ask for because of your position?"),
                            part("info", "What I can share", "What do you know about that they need to hear?"),
                            part("reward", "What I can give", "What good thing can you offer them?"),
                            part("pressure", "Pressure", "When do people do what you want because they fear what comes next?", .bad)],
                    rows: [2, 2, 2], closing: "Which source do you lean on most, and what would happen if you lost it?",
                    credit: "After John French and Bertram Raven, 1959, and Raven, 1965.",
                    hints: ["listen", "ignore", "follow", "influence", "convince", "persuade", "respect", "power", "authority"],
                    why: "This is about getting people to listen."),
        MirrorModel(id: "layers", name: "Three layers", question: "Do I live what I say I value?", group: .who, shape: .boxes,
                    howTo: "Start at the top with what anyone could see you do. Then go down.",
                    subject: "The habit you are looking under",
                    parts: [part("seen", "What people see", "What would a camera have recorded you doing?"),
                            part("said", "What I say I value", "What would you say matters to you here?", .accent),
                            part("assumed", "What I assume underneath", "What must you believe, deep down, to act that way?", .bad)],
                    closing: "Do the top and the bottom agree with the middle?",
                    credit: "After Edgar Schein, whose model is about groups. Adapted here to one person.",
                    hints: ["value", "believe in", "matters", "honest", "integrity", "promise", "important to me"],
                    why: "You name something you value."),
    ]

    private static let whyDoIThinkThat: [MirrorModel] = [
        MirrorModel(id: "ladder", name: "Ladder of inference", question: "What did I add to what I saw?", group: .why, shape: .boxes,
                    howTo: "Start at the bottom rung with what happened, and climb. The higher you go, the more of it is yours.",
                    subject: "The moment you are thinking about",
                    parts: [part("act", "What I did", "What did you do because of it?"),
                            part("conclude", "What I decided was true", "What did you conclude about them or about yourself?", .bad),
                            part("assume", "What I assumed", "What did you fill in without checking?", .bad),
                            part("notice", "What I paid attention to", "Which part of it did you pick out?"),
                            part("saw", "What happened", "What was actually said or done, word for word?", .good)],
                    closing: "Go back to the bottom rung. What else could it have meant?",
                    credit: "After Chris Argyris.",
                    hints: ["they are", "they're", "always", "never", "obviously", "must be", "doesn't care", "don't care", "on purpose", "trying to"],
                    why: "This may be a conclusion about someone, not something you saw."),
        MirrorModel(id: "iceberg", name: "Iceberg", question: "What sits under the event?", group: .why, shape: .boxes,
                    howTo: "Only the top shows. Each step down is harder to see and changes more.",
                    subject: "The event",
                    parts: [part("event", "What happened", "What just happened?", .accent),
                            part("pattern", "What keeps happening", "When has something like it happened before?"),
                            part("structure", "What makes it happen", "Which rules, habits or roles keep producing it?"),
                            part("belief", "What we believe", "What does everyone here take for granted?", .bad)],
                    closing: "If you changed one thing below the water, which one would it be?",
                    credit: "A common picture in systems thinking.",
                    hints: ["again", "keeps", "every time", "happens", "system"],
                    why: "This sounds like it has happened before."),
        MirrorModel(id: "whys", name: "Five whys", question: "What is the cause under the cause?", group: .why, shape: .boxes,
                    howTo: "Answer the first why, then ask why that is so. Stop when the answer is something you can change.",
                    subject: "The problem",
                    parts: [part("why1", "Why?", "Why did it happen?"),
                            part("why2", "Why is that?", "And why is that so?"),
                            part("why3", "Why is that?", "What is behind that?"),
                            part("why4", "Why is that?", "What makes that true?"),
                            part("why5", "The cause under the cause", "What is underneath all of it?", .accent)],
                    closing: "If you fixed the last one, would the first one go away?",
                    credit: "After Sakichi Toyoda and Taiichi Ohno at Toyota.",
                    hints: ["because", "failed", "late", "mistake", "wrong", "broke"],
                    why: "Something went wrong here, and there may be a cause under it."),
        MirrorModel(id: "fishbone", name: "Fishbone", question: "Which causes feed this?", group: .why, shape: .fishbone,
                    howTo: "Name the effect at the head, then hang causes on the ribs.",
                    subject: "The effect",
                    parts: [part("effect", "The effect", "What keeps turning out this way?", .bad),
                            part("people", "People", "Who is part of it, and how?"),
                            part("ways", "How we do things", "Which way of working feeds it?"),
                            part("place", "Place and time", "Where and when is it worst?"),
                            part("me", "Me", "What do you add to it?", .accent)],
                    closing: "Which rib would you pull out first?",
                    credit: "After Kaoru Ishikawa.",
                    hints: ["cause", "reason", "leads to", "result", "stress", "pressure"],
                    why: "Several things may be feeding this."),
        MirrorModel(id: "views", name: "Two views of people", question: "What do I assume about others?", group: .why, shape: .scale,
                    howTo: "Add what you say or do with people, then slide each one to what it assumes about them.",
                    subject: "The people you have in mind",
                    parts: [part("line", "What I say or do with them", "What do you do when someone's work matters to you?")],
                    ends: ("They need control", "They want responsibility"),
                    closing: "Pick the thought furthest left. What would you do tomorrow if the other end were true?",
                    credit: "After Douglas McGregor, 1960.",
                    hints: ["team", "employee", "lazy", "check", "control", "trust them", "delegate", "manage", "students"],
                    why: "There is an assumption about other people in this."),
        MirrorModel(id: "frames", name: "Two frames", question: "Would I choose the same if it were worded the other way?",
                    group: .why, shape: .boxes,
                    howTo: "Say the same choice twice: once by what you gain, once by what you lose.",
                    subject: "The choice",
                    parts: [part("gain", "What I gain", "What do you get if you do it?", .good),
                            part("lose", "What I lose", "What do you lose if you don't?", .bad),
                            part("changed", "Did my choice change?", "Reading both, what do you want to do?", .accent)],
                    rows: [2, 1], closing: "Which wording did you hear first, and who gave it to you?",
                    credit: "After Amos Tversky and Daniel Kahneman, 1981.",
                    hints: ["lose", "risk", "gain", "choose", "choice", "decide", "decision", "cost"],
                    why: "You are weighing a gain or a loss."),
    ]

    private static let whatDoIDo: [MirrorModel] = [
        MirrorModel(id: "force", name: "Force field", question: "What pushes me, what holds me?", group: .act, shape: .forces,
                    howTo: "List what pushes you toward a change and what holds you back. Weaken one thing on the right before you add more on the left.",
                    subject: "The change you are weighing",
                    parts: [part("push", "Pushes me toward it", "What makes you want this change?", .good),
                            part("hold", "Holds me back", "What keeps you where you are?", .bad)],
                    closing: "Which arrow on the right could you weaken this week?",
                    credit: "After Kurt Lewin's field theory, 1940s and 50s.",
                    hints: ["put off", "avoid", "afraid", "can't", "cannot", "stuck", "wait", "hold", "scared", "want to", "change", "weakness"],
                    why: "Something holds you back here."),
        MirrorModel(id: "rings", name: "Control rings", question: "What is mine to change?", group: .act, shape: .rings,
                    howTo: "Sort what is on your mind by how much of it is up to you.",
                    subject: "What is on your mind",
                    parts: [part("control", "Up to me", "What can you do today without asking anyone?", .accent),
                            part("influence", "I can nudge it", "What could you change by talking to someone?"),
                            part("concern", "Out of my hands", "What worries you that you can't change?")],
                    closing: "What could you move one ring inward?",
                    credit: "After Stephen Covey's circles of concern and influence, 1989.",
                    hints: ["worry", "worried", "anxious", "nothing i can", "unfair", "they won't", "control", "helpless"],
                    why: "Part of this may not be yours to change."),
        MirrorModel(id: "premortem", name: "Premortem", question: "It failed. What went wrong?", group: .act, shape: .boxes,
                    howTo: "Pretend it is a year from now and the plan failed. Write what happened as if it already had.",
                    subject: "The plan",
                    parts: [part("failed", "It failed", "What does failure look like, a year from now?", .bad),
                            part("why", "What went wrong", "What was the most likely reason?"),
                            part("sign", "The first sign", "What would you have noticed first?"),
                            part("now", "What I do now", "What can you do this week so that it doesn't happen?", .good)],
                    rows: [1, 2, 1], closing: "Who should you tell about the first sign?",
                    credit: "After Gary Klein, 2007.",
                    hints: ["plan", "going to", "i will", "i'll", "goal", "launch", "start"],
                    why: "You have a plan here."),
        MirrorModel(id: "opposite", name: "The opposite case", question: "What if the reverse were true?", group: .act, shape: .boxes,
                    howTo: "Make the best case for the opposite of what you think. Then see what is left standing.",
                    subject: "What you are sure of",
                    parts: [part("mine", "My case", "What are you sure of?", .accent),
                            part("opposite", "The opposite", "What would someone smart who disagrees say?", .bad),
                            part("survives", "What survives both", "What do both sides have to accept?", .good)],
                    rows: [2, 1], closing: "What would you do differently now?",
                    credit: "After Richard Mason, 1969.",
                    hints: ["should", "have to", "right", "sure", "certain", "everyone", "no one", "best"],
                    why: "You sound sure of this one."),
        MirrorModel(id: "stops", name: "What stops me", question: "Is it my view, other people, or my control?", group: .act, shape: .boxes,
                    howTo: "Something you meant to do didn't happen. Find which of the three got in the way.",
                    subject: "What you meant to do",
                    parts: [part("view", "My view of it", "Do you really think it would help?"),
                            part("others", "What others expect", "Who would approve or disapprove, and does it matter to you?"),
                            part("control", "What I can control", "What makes it easy or hard for you to do?", .accent)],
                    closing: "Which of the three would change your mind if it changed?",
                    credit: "After Icek Ajzen, 1985.",
                    hints: ["meant to", "didn't", "haven't", "intend", "procrastinat", "supposed to", "forget"],
                    why: "You meant to do something and it didn't happen."),
    ]

    /// Zu-zu's suggestion for a thought: the mirror whose hint words fit best, skipping ones it already sits in.
    /// Plain word matching, no AI. Nil when nothing fits.
    static func suggestion(for text: String, tried: Set<String>, among models: [MirrorModel] = builtIn) -> MirrorModel? {
        let words = " " + text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'") + " "
        var best: (model: MirrorModel, score: Int)?
        for m in models where !tried.contains(m.id) {
            let score = m.hints.filter { words.contains(" " + $0) }.count
            if score > (best?.score ?? 0) { best = (m, score) }
        }
        return best?.model
    }
}

/// What Zu-zu asks in an open mirror: the first empty part's question, then the mirror's closing question.
/// The answer to a part's question becomes a thought in that part.
struct MirrorQuestion: Equatable {
    let text: String
    /// Nil for the closing question, whose answer goes to My reflections.
    let partId: String?

    /// `filled` maps a part's id to the thoughts in it, strongest first.
    static func next(for m: MirrorModel, filled: [String: [String]]) -> MirrorQuestion {
        if let p = m.parts.first(where: { (filled[$0.id] ?? []).isEmpty }) {
            return MirrorQuestion(text: p.question, partId: p.id)
        }
        if m.shape == .forces, let top = m.parts.last.flatMap({ filled[$0.id]?.first }) {
            return MirrorQuestion(text: "\u{201C}\(top)\u{201D} pulls hardest against you. When was it not true?", partId: nil)
        }
        return MirrorQuestion(text: m.closing, partId: nil)
    }
}
