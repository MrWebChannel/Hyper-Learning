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

    init(id: String = "book." + UUID().uuidString, title: String, fileName: String, pageCount: Int) {
        self.id = id
        self.title = title
        self.fileName = fileName
        self.pageCount = pageCount
        self.addedAt = Date()
        self.lastPage = 1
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
               page: page, feeling: feeling, intensity: intensity)
    }
}
