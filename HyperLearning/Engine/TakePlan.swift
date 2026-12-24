import Foundation

/// One cue on the banner: short cue words, and the fuller prompt a touch reveals.
struct TakeCue: Equatable, Identifiable {
    let id = UUID()
    let role: TakeRole
    let cue: String
    let full: String
    /// The clip to play while this cue shows, if any.
    var clip: TakeClip?
    /// The board to arrange or talk about while this cue shows, if any.
    var board: BoardCue?
}

/// A clip inside a take, and the second it stops at.
struct TakeClip: Equatable {
    let url: URL
    let isVideo: Bool
    let stopAt: Double
}

/// The surprise opener. Chosen at random when the take starts, so a pre-made clip can't know it.
enum OpenerGesture: String, CaseIterable {
    case leftHand, rightHand, bothHands

    var cue: String {
        switch self {
        case .leftHand: return "Raise your left hand and say your name"
        case .rightHand: return "Raise your right hand and say your name"
        case .bothHands: return "Raise both hands and say your name"
        }
    }
}

/// Everything about a take that's decided before it starts, mostly at random:
/// the perspective, the connection shown, the opener, the cue words, when the curveball and the gesture come.
struct TakePlan {
    static let length: Double = 120          // two minutes, with a visible countdown

    let perspective: Perspective
    /// Shown when every perspective has been used once for this story.
    let repeatNote: String?
    let arrowId: String
    /// The connection shown on screen, e.g. "Lack of process  raises  Emotional responses  · p. 4".
    let relation: String?
    let opener: OpenerGesture
    let openerCue: TakeCue
    let beats: [TakeCue]
    let curveball: TakeCue?
    let curveballAt: Double
    let gestureCue: TakeCue
    let gestureAt: Double

    /// `script` is the learner's own; nil tells the story the standard way. `beliefs` fill blanks from the Mirror.
    /// `tries` are the pieces of the learner's last try of each board, for the names and lines on them.
    static func make(story: StoryRecord, cards: [CardRecord], arrows: [ArrowRecord], previous: [TakeRecord],
                     script: [ScriptStep]? = nil, media: [MediaRecord] = [], beliefs: [String] = [],
                     boards: [BoardGraphic] = [], tries: [String: [BoardPiece]] = [:]) -> TakePlan {
        let bookCards = cards.filter { $0.bookId == story.bookId }
        let bookArrows = arrows.filter { $0.bookId == story.bookId }
        func text(_ id: String) -> String { bookCards.first { $0.id == id }?.text ?? "" }
        func page(_ id: String) -> Int { bookCards.first { $0.id == id }?.page ?? 0 }

        // A new perspective every take (no retakes: a new take is a new point of view).
        let mine = previous.filter { $0.storyId == story.id }
        let used = mine.map(\.perspectiveRaw)
        let unused = Perspective.allCases.filter { !used.contains($0.rawValue) }
        let perspective: Perspective
        var repeatNote: String?
        if let p = unused.first {
            perspective = p
        } else {
            // All five used: take the least used, and say so.
            let counts = Dictionary(grouping: used, by: { $0 }).mapValues(\.count)
            perspective = Perspective.allCases.min { (counts[$0.rawValue] ?? 0) < (counts[$1.rawValue] ?? 0) } ?? .yourself
            repeatNote = "You've told this story from every perspective. This take goes back to one, so look for what you'd say differently now."
        }

        // The connection on screen: the story's own "if I..., then..." link first, then one no take has used.
        let usedArrows = Set(previous.filter { $0.bookId == story.bookId }.map(\.arrowId))
        let storyArrow = bookArrows.first { $0.fromCardId == story.expectFromCardId && $0.toCardId == story.expectToCardId }
        let arrow: ArrowRecord? = {
            if let a = storyArrow, !usedArrows.contains(a.id) { return a }
            return bookArrows.filter { !usedArrows.contains($0.id) }.randomElement() ?? storyArrow ?? bookArrows.randomElement()
        }()
        var relation: String?
        if let a = arrow {
            let p = a.page > 0 ? a.page : page(a.toCardId)
            relation = "\(text(a.fromCardId))  \(a.effect.label.lowercased())  \(text(a.toCardId))" + (p > 0 ? "  \u{00B7} p. \(p)" : "")
        }
        let graphLine: String = {
            guard let a = arrow else { return "" }
            let fp = page(a.fromCardId), tp = page(a.toCardId)
            return "From your graph: \u{201C}\(text(a.fromCardId))\u{201D}\(fp > 0 ? " (p. \(fp))" : "") \(a.effect.label.lowercased()) \u{201C}\(text(a.toCardId))\u{201D}\(tp > 0 ? " (p. \(tp))" : "")."
        }()

        // Cue words come from the learner's own story notes, or from their graph when a beat is empty.
        let lowering = bookArrows.first { $0.effect == .lowers }
        func beat(_ role: TakeRole, _ question: String, notes: String, fallback: String) -> TakeCue {
            let cue = cueWords(notes).isEmpty ? cueWords(fallback) : cueWords(notes)
            var full = question + " " + perspective.line
            if !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                full += "\nYour notes: \(notes.trimmingCharacters(in: .whitespacesAndNewlines))"
            }
            if !graphLine.isEmpty { full += "\n" + graphLine }
            return TakeCue(role: role, cue: cue.isEmpty ? question : cue, full: full)
        }
        let from = arrow.map { text($0.fromCardId) } ?? ""
        let to = arrow.map { text($0.toCardId) } ?? ""
        let storyBeats = [
            beat(.situation, "What was going on?", notes: story.situation, fallback: from),
            beat(.obstacle, "What got in the way, and how did it feel?", notes: story.obstacle,
                 fallback: lowering.map { "\(text($0.fromCardId)) lowers \(text($0.toCardId))" } ?? ""),
            beat(.change, "What did you try? If you do this, then what?", notes: story.attempt,
                 fallback: from.isEmpty ? "" : "If \(from), then \(to)"),
            beat(.outcome, "What actually happened?", notes: story.outcome, fallback: to),
        ]

        // Zu-zu's curveball: at random, about one of the learner's weakest connections.
        let weakestStrength = bookArrows.map(\.strength.weight).min()
        let weakest = bookArrows.filter { $0.strength.weight == weakestStrength }
        let pick = weakest.filter { $0.id != arrow?.id }.randomElement() ?? weakest.randomElement()
        let curveball: TakeCue? = pick.map { a in
            let verb = a.effect == .raises ? "raise" : "lower"
            let f = text(a.fromCardId), t = text(a.toCardId)
            return TakeCue(role: .curveball,
                           cue: "Why does \(cueWords(f, max: 5)) \(verb) \(cueWords(t, max: 5))?",
                           full: "Why does \u{201C}\(f)\u{201D} \(verb) \u{201C}\(t)\u{201D}? You marked it as one of your weakest connections. Answer in your own words, right now.")
        }

        var beats = storyBeats
        var curveballInScript = false
        if let script {
            beats = script.flatMap { step -> [TakeCue] in
                switch step.kind {
                case .opener: return []          // always first, and always a surprise
                case .zuzu:
                    guard !curveballInScript, let c = curveball else { return [] }
                    curveballInScript = true
                    return [c]
                case .clip:
                    guard let m = media.first(where: { $0.id == step.mediaId }), let url = m.url else { return [] }
                    let asks = step.askAt > 0 && !step.askText.isEmpty
                    let play = TakeCue(role: .clip, cue: m.title, full: "Listen. The next cue comes up when the clip stops.",
                                       clip: TakeClip(url: url, isVideo: m.isVideo, stopAt: asks ? step.askAt : m.duration))
                    return asks ? [play, TakeCue(role: .say, cue: promptCue(step.askText), full: step.askText)] : [play]
                case .board:
                    guard let b = boards.first(where: { $0.id == step.mediaId }) else { return [] }
                    let start = (tries[b.id] ?? b.pieces).map { p in
                        var q = p
                        q.order = 0
                        return q
                    }
                    // The questions are worded in the take, once Zu-zu has picked a piece.
                    let asks = (0..<BoardCue.picks).flatMap { n in
                        [TakeCue(role: .move, cue: "How, piece \(n + 1)", full: "", board: BoardCue(board: b, ask: .how(n), start: start)),
                         TakeCue(role: .move, cue: "Why, piece \(n + 1)", full: "", board: BoardCue(board: b, ask: .why(n), start: start))]
                    }
                    return [TakeCue(role: .move, cue: step.cue.isEmpty ? promptCue(step.text) : step.cue,
                                    full: step.text + "\nDrag the pieces and talk while you do it. Then \(Agent.name) picks up to \(BoardCue.picks) of them and asks how and why.",
                                    board: BoardCue(board: b, ask: .arrange, start: start))] + asks
                case .say, .gesture:
                    if let role = step.role, let own = storyBeats.first(where: { $0.role == role }) { return [own] }
                    let values = PromptFill.values(step.fill, graph: [from, to].filter { !$0.isEmpty }, mirror: beliefs)
                    let text = PromptFill.fill(step.text, with: values)
                    let cue = step.cue.isEmpty ? promptCue(text) : step.cue
                    return [TakeCue(role: step.kind == .gesture ? .gesture : .say, cue: cue, full: text)]
                }
            }
            // A script of only an opener still needs something to say.
            if beats.isEmpty { beats = storyBeats }
        }

        let opener = OpenerGesture.allCases.randomElement() ?? .leftHand
        let curveballAt = Double.random(in: 45...80)
        var gestureAt = Double.random(in: 65...100)
        if abs(gestureAt - curveballAt) < 18 { gestureAt = min(curveballAt + 22, 105) }

        return TakePlan(
            perspective: perspective, repeatNote: repeatNote,
            arrowId: arrow?.id ?? "", relation: relation,
            opener: opener,
            openerCue: TakeCue(role: .opener, cue: opener.cue,
                               full: "\(opener.cue). This opener is picked at random when the take starts, so the video shows a live person."),
            beats: beats,
            // In a script that places Zu-zu's question, it comes up there instead of at a random moment.
            curveball: curveballInScript ? nil : curveball, curveballAt: curveballAt,
            gestureCue: TakeCue(role: .gesture, cue: "Show with your hands how big that gap felt",
                                full: "Hold both hands up where the camera can see them, as far apart as the gap felt. Only the positions of your wrists are kept, never your face."),
            gestureAt: gestureAt)
    }

    /// A prompt is its own cue when it's short enough to read at a glance.
    static func promptCue(_ s: String) -> String { s.split(separator: " ").count <= 9 ? s : cueWords(s, max: 9) }

    /// A few cue words from a longer note: the first clause, at most `max` words.
    static func cueWords(_ s: String, max: Int = 6) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let clause = trimmed.split(whereSeparator: { ".;:!?\n".contains($0) }).first.map(String.init) ?? trimmed
        let words = clause.split(separator: " ")
        let short = words.prefix(max).joined(separator: " ")
        return words.count > max ? short + "\u{2026}" : short
    }
}
