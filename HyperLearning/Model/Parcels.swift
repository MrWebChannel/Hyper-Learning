import Foundation
import SwiftData

/// What passes between a coach and a client, or a teacher and a learner. Every page builds and reads these values only.
/// How they travel is in `ParcelFile` alone, so a mailbox can take the place of files later.
struct Parcel: Codable, Equatable {
    enum Kind: String, Codable { case focus, reply, classPlan, classWork }
    static let format = "hyper-learning.parcel"

    var format = Parcel.format
    var version = 1
    var id = UUID().uuidString
    var kind: Kind
    /// The client's or the course's id, so an answer finds its way back.
    var about: String
    var from: String
    var sentAt = Date()
    /// JSON of the letter inside.
    var body: String
    var signature = ""
    var publicKey = ""

    /// What the signature covers.
    var manifest: String {
        [format, "\(version)", id, kind.rawValue, about, from, "\(Int(sentAt.timeIntervalSince1970))", body].joined(separator: "|")
    }

    static func sealed<L: Encodable>(_ kind: Kind, about: String, from: String, _ letter: L) -> Parcel {
        var p = Parcel(kind: kind, about: about, from: from, body: TakeJSON.encode(letter))
        let s = TakeSigner.sign(p.manifest)
        p.signature = s.signature
        p.publicKey = s.publicKey
        return p
    }

    func letter<L: Decodable>(_ type: L.Type) -> L? { TakeJSON.decode(type, body) }
}

/// Numbers from a file can be anything, and an absurd one would stop the app when it is drawn or added up.
enum Sane {
    static func count(_ n: Int, _ most: Int = 1_000_000) -> Int { min(max(0, n), most) }
    static func seconds(_ s: Double) -> Double { s.isFinite ? min(max(0, s), 86_400) : 0 }
}

/// A sound or video inside a parcel: the file itself when it is small, or its web address.
struct SentClip: Codable, Equatable {
    /// Email often stops at about 20 MB, and a file grows by a third when it is written as text.
    static let limit = 12_000_000
    var title: String
    var isVideo: Bool
    var duration: Double
    var link = ""
    var ext = ""
    var bytes: Data?
}

// MARK: - Coach to client

enum FocusKind: String, Codable {
    case read, mirror, board, prompt, clip, graph

    var room: Room {
        switch self {
        case .read: return .library
        case .mirror, .board: return .mirror
        case .prompt, .clip: return .studio
        case .graph: return .workshop
        }
    }
}

/// One of up to four things in a week's focus.
struct FocusItem: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var kind: FocusKind
    var title: String
    var line: String
    /// A PDF's title, or the id of a mirror, a board or a clip.
    var ref = ""
    /// Where the reading starts. 0 means the coach didn't say.
    var page = 0
    var prompt: ScriptStep?
    /// "On by default", "Mine" or a course's name.
    var source = ""
    var on = true
    /// The clip that travels with it, for `.clip`.
    var clip: SentClip?
}

struct FocusLetter: Codable, Equatable {
    /// Kole's mock-up: one focus, up to four things.
    static let most = 4
    var week: Int
    var title: String
    var note: String
    var items: [FocusItem]
    var voice: SentClip?
}

/// What the client did with a focus. Stays on the client's Mac.
struct FocusState: Codable, Equatable {
    var done: [String] = []
    /// Clips that came with it, by item id ("voice" for the coach's note), as Media ids.
    var media: [String: String] = [:]
    /// "I used to think", "now I think". Private.
    var before = ""
    var after = ""
}

// MARK: - Client to coach

struct SharedGraph: Codable, Equatable {
    var book: String
    var thoughts: [String]
    var connections: [String]
}

/// A take, described. The video is a file of its own; `sha` tells whether a file is that video.
struct VideoNote: Codable, Equatable {
    var title: String
    var duration: Double
    var words: String
    var sha: String
}

struct ReplyLetter: Codable, Equatable {
    struct Step: Codable, Equatable { var title: String; var done: Bool }
    var week: Int
    var message = ""
    /// Nil when the client didn't share it.
    var steps: [Step]?
    var graph: SharedGraph?
    var growth: Growth?
    var video: VideoNote?
    /// One thought from the Mirror, only when the client picked it for this reply.
    var mirrorThought: String?
}

extension VideoNote {
    var checked: VideoNote { VideoNote(title: title, duration: Sane.seconds(duration), words: words, sha: sha) }
}

extension FocusLetter {
    var checked: FocusLetter {
        var out = self
        out.week = Sane.count(week)
        out.items = items.prefix(Self.most).map { i in
            var item = i
            item.page = Sane.count(i.page)
            if let p = i.prompt {
                item.prompt?.seconds = min(max(3, p.seconds), 120)
                item.prompt?.askAt = Sane.seconds(p.askAt)
            }
            return item
        }
        return out
    }
}

extension ReplyLetter {
    var checked: ReplyLetter {
        var out = self
        out.week = Sane.count(week)
        out.video = video?.checked
        out.growth = growth.flatMap { g in
            g.counts.isEmpty ? nil : Growth(firstWeek: Sane.count(g.firstWeek), counts: g.counts.suffix(6).map { Sane.count($0) })
        }
        return out
    }
}

extension ClassWork {
    var checked: ClassWork {
        var out = self
        out.takes = takes.map(\.checked)
        return out
    }
}

/// Thoughts in the learner's own words, added up week by week.
struct Growth: Codable, Equatable {
    /// The number of the first week in `counts`.
    var firstWeek: Int
    var counts: [Int]

    static func weekly(_ dates: [Date], from start: Date, to now: Date = Date(), most: Int = 6) -> Growth {
        let week: TimeInterval = 7 * 24 * 3600
        let current = max(1, Int(now.timeIntervalSince(start) / week) + 1)
        let first = max(1, current - most + 1)
        return Growth(firstWeek: first, counts: (first...current).map { n in
            let end = start.addingTimeInterval(Double(n) * week)
            return dates.filter { $0 < end }.count
        })
    }

    /// A thought is in your own words when it isn't just the words picked in the PDF.
    static func ownWords(text: String, note: String) -> Bool { text.isEmpty || !note.localizedCaseInsensitiveContains(text) }

    /// The week that added the most, if any added something. The first week shown is left out: its total may be older.
    var bestWeek: Int? {
        guard counts.count > 1 else { return nil }
        let gains = zip(counts.dropFirst(), counts).map { $0.0 - $0.1 }
        guard let best = gains.max(), best > 0, let i = gains.firstIndex(of: best) else { return nil }
        return firstWeek + i + 1
    }
}

enum CoachText {
    /// A question to open the next talk with. Plain rules, no AI.
    static func opener(_ r: ReplyLetter?) -> String {
        if let stuck = r?.steps?.first(where: { !$0.done }) { return "What got in the way of \u{201C}\(stuck.title)\u{201D}?" }
        if let w = r?.growth?.bestWeek { return "What helped in week \(w)?" }
        return "What do you want to look at this week?"
    }

    /// One line under a client's name.
    static func status(_ r: ReplyLetter?, replied: Date?, sent: Date?, now: Date = Date()) -> String {
        guard let sent else { return "Nothing sent yet" }
        if let r, let replied, replied >= sent {
            if r.video != nil { return "Sent a video note" }
            if let s = r.steps { return s.allSatisfy(\.done) ? "Finished this week" : "\(s.filter(\.done).count) of \(s.count) done" }
            return "Replied"
        }
        let days = Int(now.timeIntervalSince(sent) / 86_400)
        return days < 1 ? "Sent today" : "Quiet for \(days) day\(days == 1 ? "" : "s")"
    }
}

// MARK: - Classes

/// Something learners do in one week of a class.
struct ClassActivity: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable { case read, graph, board, teach, reasons, video, mirror }
    var id = UUID().uuidString
    var kind: Kind
    var on = true
    /// The board to arrange, for `.board`.
    var ref = ""
    /// The learner ticked it.
    var done = false

    static var standard: [ClassActivity] {
        Kind.allCases.map { ClassActivity(kind: $0, on: $0 != .mirror, ref: $0 == .board ? BoardGraphic.builtIn[0].id : "") }
    }

    var room: Room {
        switch kind {
        case .read: return .library
        case .graph, .board, .teach, .reasons: return .workshop
        case .video: return .studio
        case .mirror: return .mirror
        }
    }

    func title(pages: Range<Int>?, boards: [BoardGraphic]) -> String {
        switch kind {
        case .read:
            guard let p = pages else { return "Read this week's part of the PDF" }
            if p.upperBound == Int.max { return "Read from page \(p.lowerBound)" }
            return p.count == 1 ? "Read page \(p.lowerBound)" : "Read pages \(p.lowerBound) to \(p.upperBound - 1)"
        case .graph: return "Build a graph, one page per thought"
        case .board: return "Arrange a board: \(boards.first { $0.id == ref }?.title ?? "not on this Mac")"
        case .teach: return "Teach \(Agent.name), then test \(Agent.name) on it"
        case .reasons: return "Answer \(Agent.name)'s questions about your own reasons"
        case .video: return "Explain it on video, with a surprise question"
        case .mirror: return "Look at it in a mirror"
        }
    }

    var line: String {
        switch kind {
        case .read: return "Library"
        case .graph: return "Workshop"
        case .board: return "Workshop, then say how and why"
        case .teach: return "Workshop, the prot\u{E9}g\u{E9} step"
        case .reasons: return "Workshop, no multiple choice"
        case .video: return "Studio, 2 minutes"
        case .mirror: return "Mirror, never graded or sent"
        }
    }
}

/// A class from its teacher. The PDFs are named, not sent: a teacher may not have the right to pass them on.
struct ClassPlan: Codable, Equatable {
    var title: String
    var blurb: String
    var domains: String
    var goals: String
    var colorIndex: Int
    var sections: [CourseSection]
    var pdfs: [String]
}

/// A learner's work in a class. Nothing from the Mirror is ever in it.
struct ClassWork: Codable, Equatable {
    struct Section: Codable, Equatable {
        var label: String
        var thoughts: Int
        var connections: Int
        var ticked: Int
        var asked: Int
    }
    struct Board: Codable, Equatable { var title: String; var how: String; var why: String }
    var learnerId: String
    var sections: [Section]
    var graphs: [SharedGraph]
    var tests: Int
    var takes: [VideoNote]
    var boards: [Board]
    /// Entries in the change log for the class's PDFs, and whether its chain is intact.
    var logged: Int
    var logIntact: Bool
}

// MARK: - Records

/// Someone the learner coaches.
@Model
final class ClientRecord {
    @Attribute(.unique) var id: String
    var name: String
    var colorIndex: Int
    /// The key the client's first reply was signed with. A reply signed with another one is pointed out.
    var publicKey: String
    /// Next week's focus, while it is being written. JSON of `FocusLetter`, clips left out.
    var draftJSON: String
    /// The Media id of the coach's voice note, or empty.
    var voiceId: String
    var createdAt: Date

    init(name: String, colorIndex: Int) {
        self.id = "client." + UUID().uuidString
        self.name = name
        self.colorIndex = colorIndex
        self.publicKey = ""
        self.draftJSON = ""
        self.voiceId = ""
        self.createdAt = Date()
    }

    var draft: FocusLetter {
        get { TakeJSON.decode(FocusLetter.self, draftJSON) ?? FocusLetter(week: 1, title: "", note: "", items: []) }
        set { draftJSON = TakeJSON.encode(newValue) }
    }
}

/// A parcel that was sent or opened on this Mac.
@Model
final class ParcelRecord {
    /// "in." or "out." and the parcel's own id, so one Mac can hold both ends of a trial.
    @Attribute(.unique) var id: String
    var kindRaw: String
    var about: String
    var from: String
    var incoming: Bool
    var sentAt: Date
    var openedAt: Date
    /// The letter, without the files that came with it.
    var body: String
    var signedOK: Bool
    /// Signed with a different key than this person's earlier ones.
    var newKey: Bool
    /// JSON of `FocusState`, for a focus.
    var stateJSON: String
    /// The teacher's own grade and note on a learner's work. Stays on this Mac.
    var grade: String
    var note: String

    init(_ p: Parcel, body: String, incoming: Bool, signedOK: Bool) {
        self.id = (incoming ? "in." : "out.") + p.id
        self.kindRaw = p.kind.rawValue
        self.about = p.about
        self.from = p.from
        self.incoming = incoming
        self.sentAt = p.sentAt
        self.openedAt = Date()
        self.body = body
        self.signedOK = signedOK
        self.newKey = false
        self.stateJSON = ""
        self.grade = ""
        self.note = ""
    }

    var kind: Parcel.Kind? { Parcel.Kind(rawValue: kindRaw) }
    func letter<L: Decodable>(_ type: L.Type) -> L? { TakeJSON.decode(type, body) }
    var state: FocusState {
        get { TakeJSON.decode(FocusState.self, stateJSON) ?? FocusState() }
        set { stateJSON = TakeJSON.encode(newValue) }
    }
}
