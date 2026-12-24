import Foundation
import CoreGraphics
import SwiftData

/// The locked graphic under the pieces. Every board is drawn on the same 860 x 620 space, whatever its size on screen.
enum BoardShape: String, Codable, CaseIterable, Identifiable {
    /// Two overlapping ovals with a small one in the middle.
    case ovals
    /// Rings around a center.
    case rings
    /// Two by two.
    case boxes
    /// A picture of the author's own, such as a slide saved as an image.
    case picture
    var id: String { rawValue }

    static let size = CGSize(width: 860, height: 620)

    var title: String {
        switch self {
        case .ovals: return "Ovals"
        case .rings: return "Rings"
        case .boxes: return "Four boxes"
        case .picture: return "My picture"
        }
    }

    /// Each area, from the outside in (or in reading order for the boxes). A picture has no areas the app knows of.
    var areas: [CGRect] {
        func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGRect { CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry) }
        switch self {
        case .ovals: return [oval(430, 375, 412, 232), oval(430, 262, 268, 232), oval(430, 262, 112, 78)]
        case .rings: return [oval(430, 310, 420, 300), oval(430, 310, 310, 222), oval(430, 310, 200, 144), oval(430, 310, 88, 56)]
        case .boxes: return [CGRect(x: 10, y: 10, width: 415, height: 295), CGRect(x: 435, y: 10, width: 415, height: 295),
                             CGRect(x: 10, y: 315, width: 415, height: 295), CGRect(x: 435, y: 315, width: 415, height: 295)]
        case .picture: return []
        }
    }

    /// The area under a point: the innermost one that holds it. Nil outside all of them.
    func area(at p: CGPoint) -> Int? {
        areas.indices.last { i in
            let r = areas[i]
            if self == .boxes { return r.contains(p) }
            let dx = (p.x - r.midX) / (r.width / 2), dy = (p.y - r.midY) / (r.height / 2)
            return dx * dx + dy * dy <= 1
        }
    }

    /// A point that is inside an area but not in a smaller one, for placing a piece without dragging. `n` spreads pieces out.
    func spot(in i: Int, _ n: Int) -> CGPoint {
        guard areas.indices.contains(i) else { return CGPoint(x: 430, y: 310) }
        let r = areas[i]
        if self == .boxes { return CGPoint(x: r.midX - 90 + CGFloat(n % 2) * 180, y: r.minY + 90 + CGFloat((n / 2) % 3) * 68) }
        for step in 0..<48 {
            let angle = Double(n) * 2.4 + Double(step) * 0.9
            let reach: CGFloat = step % 2 == 0 ? 0.8 : 0.62
            let p = CGPoint(x: r.midX + r.width / 2 * reach * CGFloat(cos(angle)), y: r.midY + r.height / 2 * reach * CGFloat(sin(angle)))
            if area(at: p) == i { return p }
        }
        return CGPoint(x: r.midX, y: r.midY)
    }
}

/// How a piece looks. A learner's own piece has a dashed edge.
enum PieceLook: String, Codable { case square, round, own }

/// One object on a board, or still waiting beside it.
struct BoardPiece: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var look: PieceLook = .square
    /// The learner's own words on it.
    var line = ""
    /// Its center on the 860 x 620 board. Meaningless while `order` is 0.
    var x: Double = 0
    var y: Double = 0
    /// 1 for the first piece placed, and so on. 0 means it is not on the board yet.
    var order = 0
    /// The thought it stands for in the learner's graph (Workshop only).
    var cardId = ""

    var placed: Bool { order > 0 }
    var point: CGPoint { CGPoint(x: x, y: y) }
    /// What to call it in a question.
    var called: String { name.isEmpty ? (line.isEmpty ? "piece \(order)" : "\u{201C}\(line)\u{201D}") : name }
}

/// A graphic with pieces to move over it. The same one can be opened in every room; each room keeps its own copy.
struct BoardGraphic: Equatable, Identifiable {
    let id: String
    var title: String
    var blurb: String
    var shape: BoardShape
    /// The name of each area, in the order of `BoardShape.areas`.
    var areas: [String]
    var pieces: [BoardPiece]
    /// The learner writes one line on each piece.
    var canWrite = true
    /// The learner can add pieces.
    var canAdd = false
    /// A file name in the Media folder, for `.picture`.
    var picture = ""
    var courseId = ""
    var mine = false

    var summary: String {
        let n = pieces.count
        return shape.title + ", " + (n == 0 ? "you add the pieces" : "\(n) piece\(n == 1 ? "" : "s")")
    }

    /// The name of the area a piece sits in, or nil when the board has none there.
    func area(of p: BoardPiece) -> String? {
        guard p.placed, let i = shape.area(at: p.point), areas.indices.contains(i), !areas[i].isEmpty else { return nil }
        return areas[i]
    }

    static let how = "How did you arrange them? What went first, what sits close, what sits apart?"
    static let why = "Why does each one belong there, and what would change if it moved?"

    /// On by default. Own wording, not tied to any course: this repository is public.
    static let builtIn: [BoardGraphic] = [
        BoardGraphic(id: "board.near", title: "Near and far", blurb: "Which moves work close up, and which belong to everyone?",
                     shape: .ovals, areas: ["Everyone", "The team", "Close to me"],
                     pieces: ["Listen", "Ask a question", "Say how I feel"].map { piece($0, .square) }
                         + ["Set a rule", "Give feedback", "Wait"].map { piece($0, .round) }),
        BoardGraphic(id: "board.pull", title: "What pulls on this", blurb: "Name the forces. The closer to the middle, the stronger the pull.",
                     shape: .rings, areas: ["Far away", "Around it", "Close to it", "The middle"],
                     pieces: (1...4).map { BoardPiece(id: "pull.\($0)", name: "", look: .own) }, canAdd: true),
        BoardGraphic(id: "board.effort", title: "Worth my effort?", blurb: "Sort what is on your mind before you act on it.",
                     shape: .boxes, areas: ["Matters, and I can change it", "Matters, but I can't change it", "Small, and I can change it", "Small, and I can't change it"],
                     pieces: (1...4).map { BoardPiece(id: "effort.\($0)", name: "", look: .own) }, canAdd: true),
    ]

    private static func piece(_ name: String, _ look: PieceLook) -> BoardPiece { BoardPiece(id: "near." + name, name: name, look: look) }
}

/// A board the learner, or a teacher, made.
@Model
final class BoardRecord {
    @Attribute(.unique) var id: String
    var title: String
    var shapeRaw: String
    /// One per line, blank lines kept: an area can go without a name.
    var areasRaw: String
    /// JSON of `[BoardPiece]`, none placed.
    var piecesJSON: String
    var canWrite: Bool
    var canAdd: Bool
    var picture: String
    var courseId: String
    var createdAt: Date

    init(title: String, shape: BoardShape, areas: [String], pieces: [BoardPiece], canWrite: Bool, canAdd: Bool, picture: String, courseId: String) {
        self.id = "board." + UUID().uuidString
        self.title = title
        self.shapeRaw = shape.rawValue
        self.areasRaw = areas.joined(separator: "\n")
        self.piecesJSON = TakeJSON.encode(pieces)
        self.canWrite = canWrite
        self.canAdd = canAdd
        self.picture = picture
        self.courseId = courseId
        self.createdAt = Date()
    }

    var graphic: BoardGraphic {
        BoardGraphic(id: id, title: title, blurb: "", shape: BoardShape(rawValue: shapeRaw) ?? .boxes,
                     areas: areasRaw.components(separatedBy: "\n"), pieces: TakeJSON.decode([BoardPiece].self, piecesJSON) ?? [],
                     canWrite: canWrite, canAdd: canAdd, picture: picture, courseId: courseId, mine: true)
    }
}

/// One arrangement of a board in one room. A kept one never changes; moving a piece after that starts a new one from it.
@Model
final class ArrangementRecord {
    @Attribute(.unique) var id: String
    var boardId: String
    /// A `Room` raw value. "mirror" is private: no other room shows it.
    var roomRaw: String
    /// The PDF it was about (Workshop), or empty.
    var bookId: String
    /// The take it was made in, or empty.
    var takeId: String
    /// JSON of `[BoardPiece]`.
    var piecesJSON: String
    var how: String
    var why: String
    var createdAt: Date
    var keptAt: Date?

    init(boardId: String, room: String, bookId: String, pieces: [BoardPiece]) {
        self.id = "arrange." + UUID().uuidString
        self.boardId = boardId
        self.roomRaw = room
        self.bookId = bookId
        self.takeId = ""
        self.piecesJSON = TakeJSON.encode(pieces)
        self.how = ""
        self.why = ""
        self.createdAt = Date()
        self.keptAt = nil
    }

    var pieces: [BoardPiece] {
        get { TakeJSON.decode([BoardPiece].self, piecesJSON) ?? [] }
        set { piecesJSON = TakeJSON.encode(newValue) }
    }
}

/// Moving pieces, comparing arrangements and asking about them. Plain rules, no AI.
enum BoardRules {
    /// Puts a piece somewhere. The first time gives it the next number; later moves keep it.
    static func place(_ id: String, at p: CGPoint, in pieces: [BoardPiece]) -> [BoardPiece] {
        var out = pieces
        guard let i = out.firstIndex(where: { $0.id == id }) else { return pieces }
        if !out[i].placed { out[i].order = (pieces.map(\.order).max() ?? 0) + 1 }
        out[i].x = Double(p.x)
        out[i].y = Double(p.y)
        return out
    }

    /// Takes a piece off the board and closes the gap in the numbers.
    static func takeOff(_ id: String, in pieces: [BoardPiece]) -> [BoardPiece] {
        guard let gone = pieces.first(where: { $0.id == id }), gone.placed else { return pieces }
        return pieces.map { p in
            var q = p
            if p.id == id { q.order = 0 } else if p.order > gone.order { q.order -= 1 }
            return q
        }
    }

    /// The closest other piece on the board, if it is near enough to be called beside it.
    static func neighbor(of piece: BoardPiece, in pieces: [BoardPiece]) -> BoardPiece? {
        func gap(_ p: BoardPiece) -> Double { let dx = p.x - piece.x, dy = p.y - piece.y; return (dx * dx + dy * dy).squareRoot() }
        guard let near = pieces.filter({ $0.placed && $0.id != piece.id }).min(by: { gap($0) < gap($1) }), gap(near) < 260 else { return nil }
        return near
    }

    static func howQuestion(_ p: BoardPiece) -> String { "How did \(p.called) end up there?" }

    static func whyQuestion(_ p: BoardPiece, in pieces: [BoardPiece], on board: BoardGraphic) -> String {
        if let n = neighbor(of: p, in: pieces) { return "Why does \(p.called) sit beside \(n.called)?" }
        if let a = board.area(of: p) { return "Why does \(p.called) belong in \u{201C}\(a)\u{201D}?" }
        return "Why does \(p.called) sit on its own?"
    }

    /// What is different between two kept arrangements, in plain words.
    static func changes(from old: [BoardPiece], to new: [BoardPiece], on board: BoardGraphic) -> [String] {
        new.compactMap { p in
            let was = old.first { $0.id == p.id }
            guard p.placed else { return was?.placed == true ? "\(was?.called ?? p.called), taken off" : nil }
            guard let was, was.placed else { return "\(p.called), added" }
            let a = board.area(of: was), b = board.area(of: p)
            if a != b { return "\(p.called), from \(a ?? "outside") to \(b ?? "outside")" }
            let dx = p.x - was.x, dy = p.y - was.y
            return (dx * dx + dy * dy).squareRoot() > 60 ? "\(p.called), moved a little" : nil
        }
    }
}

// MARK: - In a take

/// What a cue asks about a board. Zu-zu picks which pieces while the take runs, so nobody can prepare for just those.
struct BoardCue: Equatable {
    enum Ask: Equatable { case arrange, how(Int), why(Int) }
    static let picks = 3
    let board: BoardGraphic
    let ask: Ask
    /// The pieces as the take starts: named and written on as in the learner's last try, but all off the board.
    let start: [BoardPiece]
}

/// A small picture of the board, burned into the video.
struct BoardPicture: Equatable {
    let board: BoardGraphic
    let pieces: [BoardPiece]
    let lit: String?
}
