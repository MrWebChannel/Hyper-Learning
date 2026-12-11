import SwiftUI

/// A framework is a set of prompts for making sense of a text. It never holds answers (I-7).
/// The five lenses are the built-in framework. In a later slice this moves to YAML (spec: "Frameworks").
struct Framework {
    let id: String
    let title: String
    let steps: [FrameworkStep]
}

struct FrameworkStep: Identifiable {
    let id: String
    let title: String
    let thinker: String
    let color: Color
    let prompts: [String]
}

extension Framework {
    static let fiveLenses = Framework(
        id: "fw.five-lenses",
        title: "Five lenses",
        steps: [
            FrameworkStep(
                id: "dervin", title: "Individual", thinker: "Dervin", color: .orange,
                prompts: [
                    "What situation is the author stepping into, and what gap stops people from crossing it?",
                    "What does someone in this text need to know or feel to get across that gap?",
                    "Pick one idea on this page. What does it make go up, or go down, for the person living it?"
                ]),
            FrameworkStep(
                id: "weick", title: "Social", thinker: "Weick", color: .pink,
                prompts: [
                    "Who are the people in this text, and what does each one think is going on?",
                    "Which idea changes how people see themselves?",
                    "When people look back on what happened, what story do they tell, and what does that story raise or lower?"
                ]),
            FrameworkStep(
                id: "russell", title: "Data", thinker: "Russell", color: .blue,
                prompts: [
                    "Which 3 to 5 terms does the author keep coming back to? Make each one a card.",
                    "Which two ideas does the author join with words like because, so, or leads to? Draw that arrow.",
                    "Where does the evidence on this page come from, and how strong is it?"
                ]),
            FrameworkStep(
                id: "klein", title: "Cognitive", thinker: "Klein", color: .purple,
                prompts: [
                    "What frame, story or model does the author use to explain things?",
                    "What anchor idea does everything else hang on?",
                    "What would you have to see to break that frame and need a new one?"
                ]),
            FrameworkStep(
                id: "snowden", title: "Systemic", thinker: "Snowden", color: .teal,
                prompts: [
                    "Is this situation clear, complicated, complex or chaotic? Which cards show it?",
                    "Find a loop: does any card end up raising or lowering itself through other cards?",
                    "What small change could ripple through the whole system?"
                ])
        ])
}
