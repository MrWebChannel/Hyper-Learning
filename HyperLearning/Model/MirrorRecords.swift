import Foundation
import SwiftData

/// One look into a mirror: a subject ("Bring up the problem this week") and the thoughts placed in it.
/// Looking again starts a new one, so earlier looks stay as they were.
@Model
final class MirrorLookRecord {
    @Attribute(.unique) var id: String
    /// A `MirrorModel` id, or a `MyMirrorRecord` id.
    var mirrorId: String
    var title: String
    var createdAt: Date
    /// Set when the learner pressed "Keep this look".
    var keptAt: Date?

    init(mirrorId: String) {
        self.id = "look." + UUID().uuidString
        self.mirrorId = mirrorId
        self.title = ""
        self.createdAt = Date()
        self.keptAt = nil
    }
}

/// A thought sitting in one part of a look. The thought itself is never copied: this points at its `SelfCardRecord`,
/// so the same thought can sit in many mirrors, the lotus and the graph.
@Model
final class MirrorPlacementRecord {
    @Attribute(.unique) var id: String
    var lookId: String
    var partId: String
    var selfCardId: String
    /// 1 to 3: how thick the arrow is in the Force field.
    var strength: Int
    /// 0 to 1: where it sits on a scale.
    var position: Double
    /// A Plutchik feeling, or empty.
    var feelingRaw: String
    var createdAt: Date

    init(lookId: String, partId: String, selfCardId: String) {
        self.id = "place." + UUID().uuidString
        self.lookId = lookId
        self.partId = partId
        self.selfCardId = selfCardId
        self.strength = 2
        self.position = 0.5
        self.feelingRaw = ""
        self.createdAt = Date()
    }

    var feeling: Plutchik? {
        get { Plutchik(rawValue: feelingRaw) }
        set { feelingRaw = newValue?.rawValue ?? "" }
    }
}

/// A mirror the learner drew: a name, a question, a shape and its parts.
@Model
final class MyMirrorRecord {
    @Attribute(.unique) var id: String
    var name: String
    var question: String
    var shapeRaw: String
    /// JSON of `[MirrorPart]`.
    var partsJSON: String
    /// Boxes per row; 1 stacks them.
    var columns: Int
    var createdAt: Date

    init(name: String, question: String, shape: MirrorShape, parts: [MirrorPart], columns: Int) {
        self.id = "mymirror." + UUID().uuidString
        self.name = name
        self.question = question
        self.shapeRaw = shape.rawValue
        self.partsJSON = TakeJSON.encode(parts)
        self.columns = columns
        self.createdAt = Date()
    }

    var model: MirrorModel {
        let parts = TakeJSON.decode([MirrorPart].self, partsJSON) ?? []
        let n = max(1, columns)
        return MirrorModel(id: id, name: name, question: question, group: .mine,
                           shape: MirrorShape(rawValue: shapeRaw) ?? .boxes,
                           howTo: "", subject: "What you are looking at", parts: parts,
                           rows: Array(repeating: n, count: (parts.count + n - 1) / n),
                           closing: "What do you see now that you didn't see before?", credit: "A mirror you made.")
    }
}
