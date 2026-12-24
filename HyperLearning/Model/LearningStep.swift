import Foundation

/// Kole's six steps (2026-12-23). Steps are what you do; levels of mastery are what you can prove.
/// `definition` is Kole's own wording: change it only when Kole does.
enum LearningStep: Int, CaseIterable, Identifiable {
    case senseMaking, scripting, scenarios, simulations, scoping, scaling

    var id: Int { rawValue }
    var number: Int { rawValue + 1 }

    var title: String {
        switch self {
        case .senseMaking: return "Sense-Making"
        case .scripting: return "Scripting"
        case .scenarios: return "Scenarios"
        case .simulations: return "Simulations"
        case .scoping: return "Scoping"
        case .scaling: return "Scaling"
        }
    }

    var definition: String {
        switch self {
        case .senseMaking: return "Helping define the problem space, supporting and restraining forces"
        case .scripting: return "Reviewing interaction snippets, watching or reading aloud and analyzing"
        case .scenarios: return "Solving challenging situations, characters, and disruptions"
        case .simulations: return "Practicing roles and responsibilities to imagine reactions & solutions"
        case .scoping: return "Owning the parameters and production of a solution"
        case .scaling: return "Sharing the product and process of immersion with others"
        }
    }

    /// What the learner does in the app for this step today.
    var doing: String {
        switch self {
        case .senseMaking: return "Build your graph: at least two thoughts and a connection between them."
        case .scripting: return "Test \(Agent.name) on your graph, listen to the answers, then explain them in a Studio take."
        default: return "This step opens in a later build."
        }
    }

    /// The level of mastery this step gives evidence for, if any.
    var mastery: String? {
        switch self {
        case .senseMaking: return "Representational"
        case .scripting: return "Instructional and Interpretive"
        case .scoping: return "Demonstrative"
        default: return nil
        }
    }

    var isBuilt: Bool { self == .senseMaking || self == .scripting }
}

/// Which steps a course (or one PDF) has evidence for. Counted from the learner's own work, never from AI.
struct StepProgress: Equatable {
    var thoughts = 0
    var connections = 0
    /// Times Zu-zu was tested on the graph.
    var tests = 0
    var takes = 0

    func isDone(_ step: LearningStep) -> Bool {
        switch step {
        case .senseMaking: return thoughts >= 2 && connections >= 1
        case .scripting: return tests >= 1 && takes >= 1
        default: return false
        }
    }

    /// The first step without its evidence yet.
    var current: LearningStep { LearningStep.allCases.first { !isDone($0) } ?? .scaling }

    /// What is there so far, in plain words.
    func evidence(_ step: LearningStep) -> String {
        func n(_ count: Int, _ word: String) -> String { "\(count) \(word)\(count == 1 ? "" : "s")" }
        switch step {
        case .senseMaking: return "So far: \(n(thoughts, "thought")), \(n(connections, "connection"))."
        case .scripting: return "So far: \(n(tests, "test")) of \(Agent.name), \(n(takes, "take"))."
        default: return ""
        }
    }
}
