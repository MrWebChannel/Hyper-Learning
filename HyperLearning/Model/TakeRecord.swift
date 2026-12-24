import Foundation
import SwiftData

/// One recorded Stand & Deliver take: a 2-minute video with its prompts burned in,
/// plus the timing log, the pose points (never a face), the transcript and a signature.
/// There are no retakes: a new take is a new perspective, and every take is kept.
/// Note: never name a SwiftData property `hash` or `description`.
@Model
final class TakeRecord {
    @Attribute(.unique) var id: String
    var bookId: String
    var storyId: String
    /// Which point of view this take was told from (see `Perspective`).
    var perspectiveRaw: String
    /// The connection shown on screen during the take ("" if the graph had none).
    var arrowId: String
    /// File name inside the Takes folder (Application Support/Takes).
    var videoFile: String
    var duration: Double
    var cameraName: String
    /// JSON of `TakeLog`: the prompt rows and every raw event, timed from the first frame.
    var logJSON: String
    /// JSON of `[PoseSample]`: wrists, elbows, shoulders and neck only, about 5 a second.
    var poseJSON: String
    /// JSON of `[TranscriptSegment]`, filled in after the take.
    var transcriptJSON: String
    /// "pending", "done" or "failed: why".
    var transcriptStatus: String
    /// SHA-256 of the video file, hex.
    var videoSHA: String
    /// P-256 signature (base64) over `manifest`, and the public key that checks it.
    var signature: String
    var publicKey: String
    var createdAt: Date
    /// The learner's own script it was told from; empty for the standard one.
    var scriptId: String = ""

    init(id: String, bookId: String, storyId: String, perspective: Perspective, arrowId: String, videoFile: String) {
        self.id = id
        self.bookId = bookId
        self.storyId = storyId
        self.perspectiveRaw = perspective.rawValue
        self.arrowId = arrowId
        self.videoFile = videoFile
        self.duration = 0
        self.cameraName = ""
        self.logJSON = ""
        self.poseJSON = ""
        self.transcriptJSON = ""
        self.transcriptStatus = "pending"
        self.videoSHA = ""
        self.signature = ""
        self.publicKey = ""
        self.createdAt = Date()
    }

    var perspective: Perspective { Perspective(rawValue: perspectiveRaw) ?? .yourself }

    var videoURL: URL { TakeFiles.folder.appending(path: videoFile) }

    var log: TakeLog { TakeJSON.decode(TakeLog.self, logJSON) ?? TakeLog(rows: [], events: []) }
    var transcript: [TranscriptSegment] { TakeJSON.decode([TranscriptSegment].self, transcriptJSON) ?? [] }
    var poseCount: Int { (TakeJSON.decode([PoseSample].self, poseJSON) ?? []).count }

    /// What the signature covers. The transcript isn't in it: it can always be made again from the video,
    /// and its own SHA goes into the event log when it's done.
    var manifest: String {
        [id, bookId, storyId, perspectiveRaw, arrowId, videoSHA, cameraName,
         String(format: "%.2f", duration), logJSON, poseJSON].joined(separator: "|")
    }
}

/// The point of view a take is told from. Each new take of a story takes the next one it hasn't used.
enum Perspective: String, CaseIterable, Codable {
    case yourself, author, skeptic, player, future

    var label: String {
        switch self {
        case .yourself: return "As yourself"
        case .author: return "As the author"
        case .skeptic: return "As someone who disagrees"
        case .player: return "As one of the people in it"
        case .future: return "As you, ten years from now"
        }
    }

    var line: String {
        switch self {
        case .yourself: return "Tell it as something that happened to you."
        case .author: return "Tell it the way the author would explain it."
        case .skeptic: return "Tell it as someone who doesn't buy it. Where does it break?"
        case .player: return "Tell it from inside the situation, as one of the people caught up in it."
        case .future: return "Tell it looking back from ten years on. What mattered?"
        }
    }
}

/// The parts of a take. The story beats are Kole's four; the app never shows them as an acronym.
enum TakeRole: String, Codable {
    case opener, situation, obstacle, change, outcome, curveball, gesture
    /// Steps from a script: a prompt that isn't one of the four beats, and a clip being played.
    case say, clip
    /// Arranging a board, and saying how and why.
    case move

    var label: String {
        switch self {
        case .opener: return "Opener"
        case .situation: return "Situation"
        case .obstacle: return "Obstacle"
        case .change: return "Change"
        case .outcome: return "Outcome"
        case .curveball: return "\(Agent.name) asks"
        case .gesture: return "Gesture"
        case .say: return "Say"
        case .clip: return "Clip"
        case .move: return "Move a piece"
        }
    }

    var isBeat: Bool { [.situation, .obstacle, .change, .outcome].contains(self) }
}

/// One prompt as it appeared in the take, for the review's timing log.
struct PromptRow: Codable, Identifiable {
    var id: Int
    var t: Double              // seconds from the first frame
    var role: TakeRole
    var cue: String
    var full: String
    var reaction: Double?      // seconds until the learner reacted (voice onset, or the gesture seen)
    var expanded = false       // the learner touched the banner to see the fuller prompt
    var gestureSeen: Bool?     // for gesture prompts: did Vision see it?
    var gestureDetail = ""     // e.g. "left wrist above shoulder" or "hands 0.42 apart"
    var advancedBy = ""        // "swipe", "tap/space", "gesture", "time", "" (still showing at the end)
}

/// Every raw event, in order.
struct TakeEvent: Codable {
    var t: Double
    var kind: String
    var detail: String
}

struct TakeLog: Codable {
    var rows: [PromptRow]
    var events: [TakeEvent]
}

/// A few body points at one moment. Normalized Vision coordinates (0...1, y up), face points never kept.
struct PoseSample: Codable {
    var t: Double
    var j: [String: [Double]]
}

struct TranscriptSegment: Codable, Identifiable {
    var id: Double { start }
    var start: Double
    var end: Double
    var text: String
}

enum TakeJSON {
    static func encode<T: Encodable>(_ value: T) -> String {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        guard let d = try? e.encode(value) else { return "" }
        return String(decoding: d, as: UTF8.self)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ s: String) -> T? {
        guard !s.isEmpty else { return nil }
        return try? JSONDecoder().decode(type, from: Data(s.utf8))
    }
}

enum TakeFiles {
    static var folder: URL {
        let url = URL.applicationSupportDirectory.appending(path: "Takes", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
