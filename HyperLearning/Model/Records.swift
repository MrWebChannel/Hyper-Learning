import Foundation
import SwiftData

// SwiftData records, kept flat (spec: "Storage"). Arrows store card ids, not relationships.
// Enums are stored as raw strings so the store stays simple to migrate and export.

@Model
final class BookRecord {
    @Attribute(.unique) var id: String
    var title: String
    var fileName: String
    var pageCount: Int
    var addedAt: Date
    var lastPage: Int
    /// The course this PDF belongs to (a `CourseRecord` id). Empty means it's one of the learner's own PDFs.
    var courseId: String = ""

    init(id: String = "book." + UUID().uuidString, title: String, fileName: String, pageCount: Int) {
        self.id = id
        self.title = title
        self.fileName = fileName
        self.pageCount = pageCount
        self.addedAt = Date()
        self.lastPage = 1
        self.courseId = ""
    }
}

@Model
final class CardRecord {
    @Attribute(.unique) var id: String
    var bookId: String
    var text: String
    var note: String
    var lensId: String
    /// 1-based PDF page that backs the card; 0 means none yet.
    var page: Int
    /// The learner said "it ends there": Zu-zu will not treat this card as a dead end.
    var isEnd: Bool
    var x: Double
    var y: Double
    var createdAt: Date

    init(bookId: String, text: String, note: String, lensId: String, page: Int, x: Double, y: Double) {
        self.id = "card." + UUID().uuidString
        self.bookId = bookId
        self.text = text
        self.note = note
        self.lensId = lensId
        self.page = page
        self.isEnd = false
        self.x = x
        self.y = y
        self.createdAt = Date()
    }
}

@Model
final class ArrowRecord {
    @Attribute(.unique) var id: String
    var bookId: String
    var fromCardId: String
    var toCardId: String
    var effectRaw: String
    var strengthRaw: String
    /// 1-based PDF page that backs the arrow; 0 means it is still a hunch (drawn dashed).
    var page: Int
    var feelingRaw: String
    var intensityRaw: String
    var createdAt: Date
    /// Values and foundations this arrow upholds or works against ("care+,authority-"), confirmed by the learner.
    var tagsRaw: String = ""
    /// Zu-zu's suggested tags, waiting for the learner. "-" means it asked and found none.
    var suggestedTagsRaw: String = ""

    init(bookId: String, from: String, to: String, page: Int) {
        self.id = "arrow." + UUID().uuidString
        self.bookId = bookId
        self.fromCardId = from
        self.toCardId = to
        self.effectRaw = Effect.raises.rawValue
        self.strengthRaw = Strength.medium.rawValue
        self.page = page
        self.feelingRaw = ""
        self.intensityRaw = Intensity.basic.rawValue
        self.createdAt = Date()
        self.tagsRaw = ""
        self.suggestedTagsRaw = ""
    }

    var effect: Effect {
        get { Effect(rawValue: effectRaw) ?? .raises }
        set { effectRaw = newValue.rawValue }
    }

    var strength: Strength {
        get { Strength(rawValue: strengthRaw) ?? .medium }
        set { strengthRaw = newValue.rawValue }
    }

    var feeling: Plutchik? {
        get { Plutchik(rawValue: feelingRaw) }
        set { feelingRaw = newValue?.rawValue ?? "" }
    }

    var intensity: Intensity {
        get { Intensity(rawValue: intensityRaw) ?? .basic }
        set { intensityRaw = newValue.rawValue }
    }
}

/// One session with one book (spec: "Review, calibration, sessions"). Leaving mid-session keeps the step,
/// and the next visit picks up there (Kole, 2026-12-14). A session ends when the learner finishes Reflect.
@Model
final class SessionRecord {
    @Attribute(.unique) var id: String
    var bookId: String
    var frameworkId: String
    var stepRaw: String
    /// The lens prompt on screen.
    var lensIndex: Int
    var promptIndex: Int
    /// The lens prompt the learner was on when testing began: where "the page disagrees" steps back to.
    var backLensIndex: Int
    var backPromptIndex: Int
    /// 1–5; 0 means not given yet.
    var confidenceBefore: Int
    var confidenceAfter: Int
    /// Times Zu-zu was tested, and how many of those found no break.
    var tests: Int
    var cleanTests: Int
    var breaksFound: Int
    /// The open question, kept so it is still there after a restart.
    var breakKindRaw: String
    var breakCardIds: String
    var breakPage: Int
    var breakQuestion: String
    var breakLensId: String
    /// The page check waiting for "agrees / disagrees / not covered".
    var checkPage: Int
    var checkCardIds: String
    var startedAt: Date
    var endedAt: Date?

    init(bookId: String, frameworkId: String) {
        self.id = "session." + UUID().uuidString
        self.bookId = bookId
        self.frameworkId = frameworkId
        self.stepRaw = SessionStep.build.rawValue
        self.lensIndex = 0
        self.promptIndex = 0
        self.backLensIndex = 0
        self.backPromptIndex = 0
        self.confidenceBefore = 0
        self.confidenceAfter = 0
        self.tests = 0
        self.cleanTests = 0
        self.breaksFound = 0
        self.breakKindRaw = ""
        self.breakCardIds = ""
        self.breakPage = 0
        self.breakQuestion = ""
        self.breakLensId = ""
        self.checkPage = 0
        self.checkCardIds = ""
        self.startedAt = Date()
        self.endedAt = nil
    }
}

/// A card about the learner (values, beliefs, interests), for the Mirror's lotus.
/// For now they come from Reflect: what the learner said about their own life arrives as `pending`
/// until the learner keeps it (Principle 1: nothing enters the self graph unless the learner made or accepted it).
@Model
final class SelfCardRecord {
    @Attribute(.unique) var id: String
    var text: String
    /// "reflection" for now; foundation tags come in a later build.
    var kindRaw: String
    /// "pending", "kept" or "dismissed".
    var statusRaw: String
    var bookId: String
    var sessionId: String
    var createdAt: Date
    /// Where the card sits in the Mirror's lotus (a `Petal` raw value). Empty until the learner keeps it somewhere.
    var petalRaw: String = ""
    /// Zu-zu's suggestion, its second guess, and a one-line reason. Suggestions only; the learner decides.
    var suggestedRaw: String = ""
    var secondRaw: String = ""
    var reason: String = ""
    /// The learner promoted this card into My core. Never set automatically.
    var isCore: Bool = false
    /// Values and foundations this card upholds or works against, confirmed by the learner; and Zu-zu's suggestions.
    var tagsRaw: String = ""
    var suggestedTagsRaw: String = ""
    /// Where the thought sits in the Mirror's meaning graph (behind the lotus). 0, 0 means not laid out yet.
    var x: Double = 0
    var y: Double = 0
    /// The Mirror lens whose question the learner answered, when the thought was made in the meaning graph.
    var lensId: String = ""

    init(text: String, bookId: String, sessionId: String) {
        self.id = "self." + UUID().uuidString
        self.text = text
        self.kindRaw = "reflection"
        self.statusRaw = "pending"
        self.bookId = bookId
        self.sessionId = sessionId
        self.createdAt = Date()
        self.petalRaw = ""
        self.suggestedRaw = ""
        self.secondRaw = ""
        self.reason = ""
        self.isCore = false
        self.tagsRaw = ""
        self.suggestedTagsRaw = ""
    }

    var petal: Petal? { Petal(rawValue: petalRaw) }
    var suggested: Petal? { Petal(rawValue: suggestedRaw) }
    var second: Petal? { Petal(rawValue: secondRaw) }
}

/// A connection in the Mirror's meaning graph, between two of the learner's own thoughts (beliefs).
/// It carries a Schwartz value (what it serves or works against) and a feeling (Kole, 2026-12-15/17:
/// thoughts are beliefs; connections carry values and emotions). One Mirror across all books.
@Model
final class MirrorLinkRecord {
    @Attribute(.unique) var id: String
    var fromId: String
    var toId: String
    var effectRaw: String
    var strengthRaw: String
    /// One Schwartz value tag, stored like the other tags: "benevolence+" or "power-". Empty until chosen.
    var valueRaw: String
    var feelingRaw: String
    var intensityRaw: String
    var createdAt: Date

    init(from: String, to: String) {
        self.id = "mlink." + UUID().uuidString
        self.fromId = from
        self.toId = to
        self.effectRaw = Effect.raises.rawValue
        self.strengthRaw = Strength.medium.rawValue
        self.valueRaw = ""
        self.feelingRaw = ""
        self.intensityRaw = Intensity.basic.rawValue
        self.createdAt = Date()
    }

    var effect: Effect {
        get { Effect(rawValue: effectRaw) ?? .raises }
        set { effectRaw = newValue.rawValue }
    }
    var strength: Strength {
        get { Strength(rawValue: strengthRaw) ?? .medium }
        set { strengthRaw = newValue.rawValue }
    }
    var value: FoundationTag? {
        get { FoundationTag(raw: valueRaw) }
        set { valueRaw = newValue?.raw ?? "" }
    }
    var feeling: Plutchik? {
        get { Plutchik(rawValue: feelingRaw) }
        set { feelingRaw = newValue?.rawValue ?? "" }
    }
    var intensity: Intensity {
        get { Intensity(rawValue: intensityRaw) ?? .basic }
        set { intensityRaw = newValue.rawValue }
    }
}

/// A bridge between the two graphs: a Workshop thought (what the PDF says) and a Mirror thought (what it means to me).
/// Made in Reflect, starting from either side (Kole, 2026-12-17). Zu-zu's positionality question,
/// "Where have you felt that?", lives here, and the learner's answer is kept on the bridge.
@Model
final class BridgeRecord {
    @Attribute(.unique) var id: String
    var bookId: String
    /// The Workshop thought (a `CardRecord` id).
    var cardId: String
    /// The Mirror thought (a `SelfCardRecord` id).
    var selfCardId: String
    /// Does the book's thought back the belief (raises) or push against it (lowers)?
    var effectRaw: String
    var feelingRaw: String
    /// The learner's answer to "Where have you felt that?". Empty if they couldn't place it yet.
    var whereFelt: String
    /// "thought" or "belief": which side the learner started from.
    var startedFrom: String
    var sessionId: String
    var createdAt: Date

    init(bookId: String, cardId: String, selfCardId: String, startedFrom: String, sessionId: String) {
        self.id = "bridge." + UUID().uuidString
        self.bookId = bookId
        self.cardId = cardId
        self.selfCardId = selfCardId
        self.effectRaw = Effect.raises.rawValue
        self.feelingRaw = ""
        self.whereFelt = ""
        self.startedFrom = startedFrom
        self.sessionId = sessionId
        self.createdAt = Date()
    }

    var effect: Effect {
        get { Effect(rawValue: effectRaw) ?? .raises }
        set { effectRaw = newValue.rawValue }
    }
    var feeling: Plutchik? {
        get { Plutchik(rawValue: feelingRaw) }
        set { feelingRaw = newValue?.rawValue ?? "" }
    }
}

/// A story told in the Studio (Kole's four beats; the app never shows his acronym for them):
/// what was going on, what got in the way, what you tried and expected ("if I..., then..."), and what happened.
/// The "if I..., then..." is a link between two cards in the book's graph, so the outcome tests the graph,
/// and the story's value tags say what the learner actually did. Both feed the Office's consilience check.
@Model
final class StoryRecord {
    @Attribute(.unique) var id: String
    var bookId: String
    var title: String
    var situation: String
    var obstacle: String
    var attempt: String
    /// The hypothesis as a link: from card, raises or lowers, to card. Empty ids until the learner picks them.
    var expectFromCardId: String
    var expectToCardId: String
    var expectEffectRaw: String
    var outcome: String
    /// "", "yes", "partly" or "no": did it happen as expected?
    var matchedRaw: String
    var tagsRaw: String = ""
    var suggestedTagsRaw: String = ""
    var createdAt: Date

    init(bookId: String) {
        self.id = "story." + UUID().uuidString
        self.bookId = bookId
        self.title = ""
        self.situation = ""
        self.obstacle = ""
        self.attempt = ""
        self.expectFromCardId = ""
        self.expectToCardId = ""
        self.expectEffectRaw = Effect.raises.rawValue
        self.outcome = ""
        self.matchedRaw = ""
        self.tagsRaw = ""
        self.suggestedTagsRaw = ""
        self.createdAt = Date()
    }

    var expectEffect: Effect {
        get { Effect(rawValue: expectEffectRaw) ?? .raises }
        set { expectEffectRaw = newValue.rawValue }
    }

    /// The words the value tags are read from: what happened and what the learner did about it.
    var tagText: String { [situation, obstacle, attempt].filter { !$0.isEmpty }.joined(separator: " ") }
}

/// Append-only, hash-chained log (spec: "Event log").
/// Note: never name a SwiftData property `hash` or `description`: they clash with NSObject in the store and crash.
@Model
final class EventRecord {
    var seq: Int
    var bookId: String
    var type: String
    var detail: String
    var at: Date
    var prevHash: String
    var chainHash: String

    init(seq: Int, bookId: String, type: String, detail: String, at: Date, prevHash: String, chainHash: String) {
        self.seq = seq
        self.bookId = bookId
        self.type = type
        self.detail = detail
        self.at = at
        self.prevHash = prevHash
        self.chainHash = chainHash
    }
}

extension CardRecord {
    var gCard: GCard { GCard(id: id, text: text, page: page, isEnd: isEnd) }
}

extension ArrowRecord {
    var gArrow: GArrow {
        GArrow(id: id, from: fromCardId, to: toCardId, effect: effect, strength: strength,
               page: page, feeling: feeling, intensity: intensity, tags: FoundationTag.list(tagsRaw))
    }
}
