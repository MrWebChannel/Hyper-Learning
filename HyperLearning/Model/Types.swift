import SwiftUI

enum Effect: String, CaseIterable, Identifiable, Codable {
    case raises, lowers
    var id: String { rawValue }
    var sign: Double { self == .raises ? 1 : -1 }
    var label: String { self == .raises ? "Raises" : "Lowers" }
    var symbol: String { self == .raises ? "+" : "−" }
    var color: Color { self == .raises ? .green : .red }
}

enum Strength: String, CaseIterable, Identifiable, Codable {
    case low, medium, high
    var id: String { rawValue }
    /// Spec guess 1: 0.3 / 0.6 / 0.9.
    var weight: Double {
        switch self {
        case .low: return 0.3
        case .medium: return 0.6
        case .high: return 0.9
        }
    }
    var label: String { rawValue.capitalized }
    var short: String {
        switch self {
        case .low: return "L"
        case .medium: return "M"
        case .high: return "H"
        }
    }
}

enum Plutchik: String, CaseIterable, Identifiable, Codable {
    case joy, trust, fear, surprise, sadness, disgust, anger, anticipation
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var color: Color {
        switch self {
        case .joy: return .yellow
        case .trust: return .mint
        case .fear: return .green
        case .surprise: return .cyan
        case .sadness: return .blue
        case .disgust: return .purple
        case .anger: return .red
        case .anticipation: return .orange
        }
    }
}

enum Intensity: String, CaseIterable, Identifiable, Codable {
    case mild, basic, intense
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    /// Spec guess 1: the wheel's three rings.
    var value: Double {
        switch self {
        case .mild: return 0.33
        case .basic: return 0.66
        case .intense: return 1.0
        }
    }
}

/// The session rulebook's steps (spec: "The session rulebook").
enum SessionStep: String, CaseIterable, Identifiable {
    case build, testNova, findBreak, ask, repair, reflect
    var id: String { rawValue }
    var title: String {
        switch self {
        case .build: return "Build"
        case .testNova: return "Test \(Agent.name)"
        case .findBreak: return "Find the break"
        case .ask: return "One question"
        case .repair: return "Repair"
        case .reflect: return "Reflect"
        }
    }
}

enum Verdict: String {
    case agrees, disagrees, notCovered
}

// MARK: - Plain structs the engine runs on (in memory, never touching the store mid-run)

struct GCard: Identifiable, Hashable {
    let id: String
    let text: String
    let page: Int
    let isEnd: Bool
}

struct GArrow: Identifiable, Hashable {
    let id: String
    let from: String
    let to: String
    let effect: Effect
    let strength: Strength
    let page: Int
    let feeling: Plutchik?
    let intensity: Intensity
    /// Values and foundations the learner confirmed on this connection (what it upholds or works against).
    var tags: [FoundationTag] = []

    /// Signed weight used by the simulation.
    var weight: Double { strength.weight * effect.sign }
}

struct GraphSnapshot {
    var cards: [GCard]
    var arrows: [GArrow]

    func card(_ id: String) -> GCard? { cards.first { $0.id == id } }

    /// Strongest first.
    func outgoing(_ id: String) -> [GArrow] {
        arrows.filter { $0.from == id }.sorted { $0.strength.weight > $1.strength.weight }
    }

    func incoming(_ id: String) -> [GArrow] {
        arrows.filter { $0.to == id }
    }

    func name(_ id: String) -> String { card(id)?.text ?? "that thought" }

    /// Only the connections backed by a page: what "Crystal: does it hold?" plays.
    var crystalOnly: GraphSnapshot { GraphSnapshot(cards: cards, arrows: arrows.filter { $0.page > 0 }) }
}

enum SimMode: String {
    case fluid, crystal
}

enum BreakKind: String, Codable {
    case deadEnd, bookDisagrees, feelingGap
    /// No bridge to the learner's values yet. Detected once the self matrix exists; ordered and given a lens now.
    case missingBridge
}

struct Break: Identifiable {
    let id = UUID()
    let kind: BreakKind
    let cardIds: [String]
    let page: Int
    var question: String
    /// The Empathic Sense Making lens the question is asked through (see `Rulebook.lensId(for:)`).
    var lensId: String? = nil
}

/// The teachable agent's display and spoken name, in one place so it is easy to change.
/// "Zu-zu" is Sumerian for "to teach" (Kole, 2026-12-11; formerly Nova).
enum Agent {
    static let name = "Zu-zu"
}
