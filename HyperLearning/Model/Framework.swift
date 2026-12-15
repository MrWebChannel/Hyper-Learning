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

/// One of Kole's questions, verbatim. It is never reworded (rules doc, rule 1): the page is tied in
/// by a separate "On this page" line under it, never by a blank inside it.
struct LensPrompt {
    let text: String

    init(_ text: String) {
        self.text = text
    }
}

extension FrameworkStep {
    /// What this lens looks for on a page, told to the on-device model so it picks the right kind of sentence.
    var looksFor: String {
        switch id {
        case "dervin": return "how the author felt about their situation, and the gaps or pressures in it"
        case "weick": return "the group or team the author was part of, and how it decided what to focus on"
        case "russell": return "signs of success, progress or evidence the author relied on"
        case "klein": return "stages, steps or frames the author went through"
        default: return "causes and effects in the author's situation, or bigger systems pressing in from outside"
        }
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
                    LensPrompt("How do you feel about the (situation): job, environment, project?"),
                    LensPrompt("Is there feedback you use to understand what is going on? (What's working and what's not working.)"),
                    LensPrompt("Are there any gaps / missing pieces in your approach that might affect how you feel about the working or progress in this situation?"),
                    LensPrompt("What is your motivation for doing the work?")
                ]),
            FrameworkStep(
                id: "weick", number: 2, title: "Map Activity with Players", thinker: "Karl Weick",
                focus: "Activity (social)", quadrant: .internalCollective, color: .pink, intro: nil,
                prompts: [
                    LensPrompt("How would you describe or label the group you are in?"),
                    LensPrompt("How do you/team decide what to focus on?"),
                    LensPrompt("How do you/team decide what to ignore?"),
                    LensPrompt("What are the steps of collaboration?")
                ]),
            FrameworkStep(
                id: "russell", number: 3, title: "Clarify Data Points", thinker: "Daniel Russell",
                focus: "Data - Meaning", quadrant: .externalCollective, color: .blue, intro: nil,
                prompts: [
                    LensPrompt("Are there any representations or examples of successful work or task completion?"),
                    LensPrompt("Are there any signposts / systems / behaviors (encodons) that lead you in the right direction - wrong direction?"),
                    LensPrompt("How do you/team know and understand progress?")
                ]),
            FrameworkStep(
                id: "klein", number: 4, title: "Brain Tool", thinker: "Gary Klein",
                focus: "Mental model", quadrant: .externalIndividual, color: .purple,
                intro: "If you were to break down your typical day, or on this related project:",
                prompts: [
                    LensPrompt("What stages or frames do you go through?"),
                    LensPrompt("Can you name / label these stages?"),
                    LensPrompt("If you were to reframe it, what would you call it, similar to anything else?")
                ]),
            FrameworkStep(
                id: "snowden", number: 5, title: "Understand the System", thinker: "David Snowden, Russ Ackoff",
                focus: "Understanding about", quadrant: .center, color: .teal, intro: nil,
                prompts: [
                    LensPrompt("Can you describe some cause and effects in your current situation?"),
                    LensPrompt("Can you (synthesize) what are the bigger systems outside your work/project focus?"),
                    LensPrompt("What are the possible cause and effects outside poking in?")
                ])
        ])
}
