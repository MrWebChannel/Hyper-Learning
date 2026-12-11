import SwiftUI

/// A framework is a set of prompts for making sense. It never holds answers (I-7).
/// The built-in one is Kole's "Empathic Sense Making": five lenses whose questions are about the
/// learner's own situation, group, data, mental model and system, read in light of the PDF.
/// The questions are Kole's, verbatim apart from small typo fixes. In a later slice this moves to YAML.
struct Framework {
    let id: String
    let title: String
    let steps: [FrameworkStep]
}

/// Where a lens sits on the lens map: Internal ↔ External across, Individual ↔ Collective up and down.
enum LensQuadrant {
    case internalCollective, externalCollective, internalIndividual, externalIndividual, center
}

extension FrameworkStep {
    /// Cue words (stems) for picking a sentence from the page that speaks to this lens, without AI.
    var cues: [String] {
        switch id {
        case "dervin": return ["feel", "stress", "situation", "job", "environment", "project", "gap", "motivat", "feedback", "difficult", "conflict", "frustrat", "pressure", "worry"]
        case "weick": return ["team", "group", "manager", "boss", "colleague", "people", "collaborat", "focus", "ignore", "together", "member", "peer"]
        case "russell": return ["success", "example", "signpost", "behavior", "progress", "evidence", "data", "sign", "measure", "result", "indicat", "outcome"]
        case "klein": return ["stage", "step", "frame", "process", "first", "second", "third", "phase", "model", "reframe", "approach", "protocol"]
        default: return ["cause", "effect", "system", "structur", "organization", "outside", "external", "politic", "restructur", "reorganiz", "market", "economic"]
        }
    }
}

struct FrameworkStep: Identifiable {
    let id: String
    let number: Int
    let title: String
    let thinker: String
    let focus: String          // the lens map label, e.g. "Situation"
    let quadrant: LensQuadrant
    let color: Color
    let intro: String?         // a lead-in shown above every prompt of the lens
    let prompts: [LensPrompt]
}

/// What a prompt's slot is filled with: a short phrase pulled from the PDF page, never an answer.
enum SlotKind: String {
    case situation, group, signposts, activity, outsideSystems

    /// What the on-device model is asked to name, in the passage's own words.
    var ask: String {
        switch self {
        case .situation: return "the situation the people in this passage are in"
        case .group: return "the group, team or players this passage is about"
        case .signposts: return "a signpost, system or behavior in this passage that points people in a right or wrong direction"
        case .activity: return "an activity or process this passage describes, which someone goes through in stages"
        case .outsideSystems: return "a bigger system outside the people's own work that this passage mentions"
        }
    }
}

/// One of Kole's questions. `text` is the verbatim question; `template` is the same wording with `{}`
/// where a phrase from the current PDF page can go. If the model is off or unsure, `text` is shown.
struct LensPrompt {
    let text: String
    let template: String?
    let slot: SlotKind?

    init(_ text: String, template: String? = nil, slot: SlotKind? = nil) {
        self.text = text
        self.template = template
        self.slot = slot
    }

    func filled(with phrase: String?) -> String {
        guard let phrase, let template else { return text }
        return template.replacingOccurrences(of: "{}", with: phrase)
    }
}

extension Framework {
    static let empathicSenseMaking = Framework(
        id: "fw.empathic-sense-making",
        title: "Empathic Sense Making",
        steps: [
            FrameworkStep(
                id: "dervin", number: 1, title: "Probe Situation", thinker: "Brenda Dervin",
                focus: "Situation", quadrant: .internalIndividual, color: .orange, intro: nil,
                prompts: [
                    LensPrompt("How do you feel about the (situation): job, environment, project?",
                               template: "How do you feel about {}?", slot: .situation),
                    LensPrompt("Is there feedback you use to understand what is going on? (What's working and what's not working.)"),
                    LensPrompt("Are there any gaps / missing pieces in your approach that might affect how you feel about the working or progress in this situation?",
                               template: "Are there any gaps / missing pieces in your approach that might affect how you feel about the working or progress in {}?", slot: .situation),
                    LensPrompt("What is your motivation for doing the work?")
                ]),
            FrameworkStep(
                id: "weick", number: 2, title: "Map Activity with Players", thinker: "Karl Weick",
                focus: "Activity (social)", quadrant: .internalCollective, color: .pink, intro: nil,
                prompts: [
                    LensPrompt("How would you describe or label the group you are in?",
                               template: "How would you describe or label the group you are in (like {})?", slot: .group),
                    LensPrompt("How do you/team decide what to focus on?",
                               template: "How do you/team decide what to focus on in {}?", slot: .situation),
                    LensPrompt("How do you/team decide what to ignore?"),
                    LensPrompt("What are the steps of collaboration?")
                ]),
            FrameworkStep(
                id: "russell", number: 3, title: "Clarify Data Points", thinker: "Daniel Russell",
                focus: "Data - Meaning", quadrant: .externalCollective, color: .blue, intro: nil,
                prompts: [
                    LensPrompt("Are there any representations or examples of successful work or task completion?"),
                    LensPrompt("Are there any signposts / systems / behaviors (encodons) that lead you in the right direction - wrong direction?",
                               template: "Are there any signposts / systems / behaviors (encodons), like {}, that lead you in the right direction - wrong direction?", slot: .signposts),
                    LensPrompt("How do you/team know and understand progress?")
                ]),
            FrameworkStep(
                id: "klein", number: 4, title: "Brain Tool", thinker: "Gary Klein",
                focus: "Mental model", quadrant: .externalIndividual, color: .purple,
                intro: "If you were to break down your typical day, or on this related project:",
                prompts: [
                    LensPrompt("What stages or frames do you go through?",
                               template: "What stages or frames do you go through in {}?", slot: .activity),
                    LensPrompt("Can you name / label these stages?"),
                    LensPrompt("If you were to reframe it, what would you call it, similar to anything else?")
                ]),
            FrameworkStep(
                id: "snowden", number: 5, title: "Understand the System", thinker: "David Snowden, Russ Ackoff",
                focus: "Understanding about", quadrant: .center, color: .teal, intro: nil,
                prompts: [
                    LensPrompt("Can you describe some cause and effects in your current situation?",
                               template: "Can you describe some cause and effects in your current situation, and in {}?", slot: .situation),
                    LensPrompt("Can you (synthesize) what are the bigger systems outside your work/project focus?",
                               template: "Can you (synthesize) what are the bigger systems outside your work/project focus, such as {}?", slot: .outsideSystems),
                    LensPrompt("What are the possible cause and effects outside poking in?")
                ])
        ])
}
