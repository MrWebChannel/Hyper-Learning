import Foundation
import SwiftData

/// What a step in a script asks for.
enum StepKind: String, Codable {
    case opener, say, gesture, clip, zuzu
    /// Arrange a board, then say how and why. The board's id is in `mediaId`.
    case board

    var label: String {
        switch self {
        case .opener, .gesture: return "Gesture"
        case .say: return "Say"
        case .clip: return "Play a clip"
        case .zuzu: return "\(Agent.name) asks"
        case .board: return "Move a piece"
        }
    }
}

/// One step of a script, in the order it comes up in the take.
struct ScriptStep: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var kind: StepKind
    /// What the learner reads. "___" is a blank, filled when the take starts.
    var text: String
    /// Short words for the banner. Empty means the app shortens `text`.
    var cue = ""
    /// Where blanks are filled from: "graph", "mirror", both joined by a comma, or empty.
    var fill = ""
    var seconds: Int
    /// The part of the story this step tells (a `TakeRole`), so its cue comes from the learner's own notes.
    var beat = ""
    var mediaId = ""
    /// Clips only: stop here and ask. 0 plays the whole clip.
    var askAt: Double = 0
    var askText = ""

    var role: TakeRole? { TakeRole(rawValue: beat) }
}

/// A script the learner made: a story, and the steps of its take. Steps are kept as JSON so the store stays flat.
@Model
final class ScriptRecord {
    @Attribute(.unique) var id: String
    var title: String
    var storyId: String
    var stepsJSON: String
    var createdAt: Date

    init(title: String, storyId: String, steps: [ScriptStep]) {
        self.id = "script." + UUID().uuidString
        self.title = title
        self.storyId = storyId
        self.stepsJSON = TakeJSON.encode(steps)
        self.createdAt = Date()
    }

    var steps: [ScriptStep] {
        get { TakeJSON.decode([ScriptStep].self, stepsJSON) ?? [] }
        set { stepsJSON = TakeJSON.encode(newValue) }
    }
}

enum ScriptText {
    /// A take stops at two minutes, however long its script is.
    static let limit = Int(TakePlan.length)

    /// The script every take used before scripts: the surprise opener, the four parts of the story, and Zu-zu's question.
    static var standard: [ScriptStep] {
        [ScriptStep(kind: .opener, text: "A surprise gesture to open", seconds: 8),
         ScriptStep(kind: .say, text: "What was going on?", seconds: 22, beat: TakeRole.situation.rawValue),
         ScriptStep(kind: .say, text: "What got in the way?", seconds: 24, beat: TakeRole.obstacle.rawValue),
         ScriptStep(kind: .say, text: "What did you try? If I ___, then ___", fill: "graph", seconds: 26, beat: TakeRole.change.rawValue),
         ScriptStep(kind: .say, text: "What actually happened?", seconds: 20, beat: TakeRole.outcome.rawValue),
         ScriptStep(kind: .zuzu, text: "One question you have not seen", seconds: 20)]
    }

    static func total(_ steps: [ScriptStep]) -> Int { steps.reduce(0) { $0 + $1.seconds } }

    /// When each step starts, in seconds.
    static func starts(_ steps: [ScriptStep]) -> [Int] {
        var t = 0
        return steps.map { s in defer { t += s.seconds }; return t }
    }

    static func clock(_ seconds: Int) -> String { "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)" }

    /// Moves a step to just before another one. The opener always stays first.
    static func move(_ id: String, before target: String, in steps: [ScriptStep]) -> [ScriptStep] {
        guard id != target, let from = steps.firstIndex(where: { $0.id == id }), steps[from].kind != .opener,
              let to = steps.firstIndex(where: { $0.id == target }) else { return steps }
        var list = steps
        let step = list.remove(at: from)
        // Dropped on a step below it, it goes after that step; on one above, before it.
        list.insert(step, at: max(to, list.first?.kind == .opener ? 1 : 0))
        return list
    }
}

/// Filling a prompt's blanks with the learner's own words.
enum PromptFill {
    static let blank = "___"

    /// Fills blanks from the left. Blanks without a value stay blanks.
    static func fill(_ text: String, with values: [String]) -> String {
        let parts = text.components(separatedBy: blank)
        var out = parts[0]
        for (i, part) in parts.dropFirst().enumerated() { out += (i < values.count ? values[i] : blank) + part }
        return out
    }

    /// The graph gives the two ends of the connection on screen; the Mirror gives what matters most to the learner.
    static func values(_ source: String, graph: [String], mirror: [String]) -> [String] {
        (source.contains("graph") ? graph : []) + (source.contains("mirror") ? mirror : [])
    }
}

// MARK: - Prompts

/// A prompt in the catalogue: one that comes with the app, or one the learner built.
struct Prompt: Identifiable, Equatable {
    enum Topic: String, CaseIterable { case story = "Story", explain = "Explain", gesture = "Gesture", feeling = "Feeling", move = "Move" }
    let id: String
    let kind: StepKind
    let topic: Topic
    let text: String
    var cue = ""
    var fill = ""
    var seconds = 30
    var mine = false
    /// The board to arrange, for "Move a piece".
    var boardId = ""

    var step: ScriptStep { ScriptStep(kind: kind, text: text, cue: cue, fill: fill, seconds: seconds, mediaId: boardId) }

    /// The app's own prompts, on by default. Own wording, not tied to any course.
    static let builtIn: [Prompt] = [
        Prompt(id: "p.way", kind: .say, topic: .story, text: "What got in the way?"),
        Prompt(id: "p.ifthen", kind: .say, topic: .story, text: "If I ___, then ___", fill: "graph"),
        Prompt(id: "p.moment", kind: .say, topic: .story, text: "What was the moment it changed?"),
        Prompt(id: "p.room", kind: .say, topic: .story, text: "Who else was there, and what did they want?"),
        Prompt(id: "p.again", kind: .say, topic: .story, text: "What would you do differently next time?"),
        Prompt(id: "p.why", kind: .say, topic: .explain, text: "How does ___ lead to ___?", fill: "graph"),
        Prompt(id: "p.simple", kind: .say, topic: .explain, text: "Explain it to someone who has never heard of it", cue: "Explain it simply"),
        Prompt(id: "p.disagree", kind: .say, topic: .explain, text: "What would someone who disagrees say?", cue: "Who disagrees, and why?"),
        Prompt(id: "p.page", kind: .say, topic: .explain, text: "Which page changed your mind, and how?"),
        Prompt(id: "p.zuzu", kind: .say, topic: .explain, text: "What did \(Agent.name) get wrong, and which thought caused it?", cue: "What did \(Agent.name) get wrong?"),
        Prompt(id: "p.big", kind: .gesture, topic: .gesture, text: "Show with your hands how big it felt", seconds: 15),
        Prompt(id: "p.apart", kind: .gesture, topic: .gesture, text: "Show with your hands how far apart you were", seconds: 15),
        Prompt(id: "p.before", kind: .gesture, topic: .gesture, text: "Show the size of the problem before, then after", cue: "Show it before, then after", seconds: 15),
        Prompt(id: "p.notice", kind: .say, topic: .feeling, text: "What did you pretend not to notice?"),
        Prompt(id: "p.feel", kind: .say, topic: .feeling, text: "What did you feel, and where did you feel it?"),
        Prompt(id: "p.value", kind: .say, topic: .feeling, text: "I believe \u{201C}___\u{201D}. How did that show?", fill: "mirror"),
        Prompt(id: "p.cost", kind: .say, topic: .feeling, text: "What did it cost you to stay quiet?"),
        Prompt(id: "p.near", kind: .board, topic: .move, text: "Which moves work close up, and which belong to everyone?", seconds: 90, boardId: "board.near"),
        Prompt(id: "p.pull", kind: .board, topic: .move, text: "Put the strongest pull closest to the middle", seconds: 90, boardId: "board.pull"),
        Prompt(id: "p.effort", kind: .board, topic: .move, text: "Sort what is worth your effort", seconds: 90, boardId: "board.effort"),
    ]
}

/// A prompt the learner built.
@Model
final class PromptRecord {
    @Attribute(.unique) var id: String
    var kindRaw: String
    var topicRaw: String
    var text: String
    var cue: String
    var fill: String
    var seconds: Int
    var createdAt: Date
    /// The board to arrange; empty for other kinds.
    var boardId: String = ""

    init(kind: StepKind, topic: Prompt.Topic, text: String, cue: String, fill: String, seconds: Int, boardId: String = "") {
        self.id = "prompt." + UUID().uuidString
        self.kindRaw = kind.rawValue
        self.topicRaw = topic.rawValue
        self.text = text
        self.cue = cue
        self.fill = fill
        self.seconds = seconds
        self.boardId = boardId
        self.createdAt = Date()
    }

    var prompt: Prompt {
        Prompt(id: id, kind: StepKind(rawValue: kindRaw) ?? .say, topic: Prompt.Topic(rawValue: topicRaw) ?? .story,
               text: text, cue: cue, fill: fill, seconds: seconds, mine: true, boardId: boardId)
    }
}

// MARK: - Media

/// An audio or video clip: a file copied into the app's Media folder, or a direct link to one.
@Model
final class MediaRecord {
    @Attribute(.unique) var id: String
    var title: String
    var isVideo: Bool
    /// A file name in the Media folder, or a full https address.
    var place: String
    var duration: Double
    /// The course that was chosen when it was added; empty for none.
    var courseId: String
    /// Pause here and ask `askText`. 0 means play it all.
    var askAt: Double
    var askText: String
    var createdAt: Date

    init(title: String, isVideo: Bool, place: String, duration: Double, courseId: String) {
        self.id = "media." + UUID().uuidString
        self.title = title
        self.isVideo = isVideo
        self.place = place
        self.duration = duration
        self.courseId = courseId
        self.askAt = 0
        self.askText = ""
        self.createdAt = Date()
    }

    var isLink: Bool { place.hasPrefix("https://") }
    var url: URL? { isLink ? URL(string: place) : MediaStore.folder.appending(path: place) }

    /// As a step: up to the question if there is one, else the whole clip.
    var step: ScriptStep {
        let asks = askAt > 0 && !askText.isEmpty
        return ScriptStep(kind: .clip, text: title, seconds: max(1, Int((asks ? askAt : duration).rounded(.up))) + (asks ? 20 : 0),
                          mediaId: id, askAt: asks ? askAt : 0, askText: asks ? askText : "")
    }
}
