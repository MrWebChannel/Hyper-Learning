import SwiftUI

/// One section of a course (v9 mock-ups, screen 16): Kole's six steps with their tasks, what Zu-zu asks next,
/// and the levels of mastery you have handed in work for.
struct SectionPage: View {
    let section: CourseSection
    let work: StepProgress
    /// The learner has used the Force field mirror. The Mirror isn't split by course, so this isn't either.
    let triedForceField: Bool
    let onBack: () -> Void
    /// Opens the section's PDF in the Workshop. Nil when the course has no PDF.
    let onStudy: (() -> Void)?
    let go: (Room) -> Void
    let onToggleDone: () -> Void
    /// The section's own pages, and what to do with a class's list.
    let pages: Range<Int>?
    let onActivity: (ClassActivity) -> Void
    let onTick: (ClassActivity) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoomHeader(room: .library, title: section.label) {
                BackLink(text: "All sections", action: onBack)
                Button(section.done ? "Mark as not done" : "Mark as done", action: onToggleDone).buttonStyle(FillButton.quiet)
            }
            PathCapsule(progress: work, subject: section.label)
            HStack(alignment: .top, spacing: 16) {
                if let list = section.activities?.filter(\.on), !list.isEmpty {
                    WeekList(activities: list, pages: pages, onStart: onActivity, onTick: onTick)
                } else {
                VStack(spacing: 14) {
                    row([.senseMaking, .scripting, .scenarios])
                    row([.simulations, .scoping, .scaling])
                }
                }
                VStack(spacing: 14) {
                    zuzu
                    mastery
                }
                .frame(width: 340)
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 18)
    }

    // MARK: The steps

    private func row(_ steps: [LearningStep]) -> some View {
        HStack(alignment: .top, spacing: 14) { ForEach(steps) { card($0) } }
    }

    private func card(_ step: LearningStep) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                FlowRow(spacing: 8) {
                    Text("\(step.number). \(step.title)").font(Theme.serif(19)).foregroundStyle(Theme.ink)
                    ForEach(MasteryLevel.allCases.filter { $0.step == step }) { m in
                        Text(m.title).font(.ui(12, weight: .bold)).foregroundStyle(m.color)
                            .padding(.horizontal, 11).padding(.vertical, 4)
                            .background(Capsule().fill(m.paper))
                    }
                }
                .padding(.bottom, 9)
                ForEach(tasks(step)) { t in taskRow(t) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(WhiteCard(padding: 16, fillsHeight: true))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.teal, lineWidth: step == work.current ? 2 : 0))
    }

    private struct StepTask: Identifiable {
        enum Mark { case done, next, open, later }
        let title: String
        let detail: String
        let mark: Mark
        var action: (() -> Void)?
        var id: String { title }
    }

    /// The first task that isn't done is the next one. Steps 3 to 6 can't be done in the app yet, and say so.
    private func tasks(_ step: LearningStep) -> [StepTask] {
        func n(_ count: Int, _ word: String) -> String { "\(count) \(word)\(count == 1 ? "" : "s")" }
        func later(_ titles: [String]) -> [StepTask] {
            titles.map { StepTask(title: $0, detail: "In a later build", mark: .later) }
        }
        func mark(_ done: Bool, after ready: Bool) -> StepTask.Mark { done ? .done : (ready ? .next : .open) }
        let graphed = work.thoughts >= 2, sensed = work.isDone(.senseMaking), tested = work.tests >= 1
        switch step {
        case .senseMaking:
            return [
                StepTask(title: "Build your graph", detail: "Workshop, \(n(work.thoughts, "thought"))",
                         mark: mark(graphed, after: true), action: onStudy),
                StepTask(title: "Connect your thoughts", detail: "Workshop, \(n(work.connections, "connection"))",
                         mark: mark(work.connections >= 1, after: graphed), action: onStudy),
                StepTask(title: "What pushes you, what holds you back?", detail: "Mirror, Force field. Optional.",
                         mark: triedForceField ? .done : .open, action: { go(.mirror) }),
            ]
        case .scripting:
            return [
                StepTask(title: "Watch and listen to \(Agent.name) respond", detail: "Workshop, \(n(work.tests, "test")) in this PDF",
                         mark: mark(tested, after: sensed), action: onStudy),
                StepTask(title: "Say why \(Agent.name) said it", detail: "Studio, 2 minutes on video. \(n(work.takes, "take")) in this PDF",
                         mark: mark(work.takes >= 1, after: sensed && tested), action: { go(.studio) }),
            ]
        case .scenarios: return later(["Face a harder case", "Something changes. Move one piece"])
        case .simulations: return later(["Play a role", "Swap roles"])
        case .scoping: return later(["Set the limits of your solution", "Do it yourself, recorded"])
        case .scaling: return later(["Share your best take", "Show how you got there"])
        }
    }

    private func taskRow(_ t: StepTask) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.rule).frame(height: 1)
            Button { t.action?() } label: {
                HStack(alignment: .top, spacing: 9) {
                    markView(t.mark).frame(width: 14, height: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.ui(14, weight: .bold)).foregroundStyle(t.mark == .later ? Theme.quietInk : Theme.ink)
                        Text(t.detail).font(.ui(13)).foregroundStyle(Theme.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(t.action == nil)
        }
    }

    @ViewBuilder private func markView(_ mark: StepTask.Mark) -> some View {
        switch mark {
        case .done: Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Theme.teal).accessibilityLabel("Done")
        case .next: Circle().fill(Theme.coral).frame(width: 10, height: 10).accessibilityLabel("Next")
        case .open, .later: Circle().stroke(Color(hex: 0xCFC7B8), lineWidth: 1.5).frame(width: 7, height: 7).accessibilityLabel("Not done")
        }
    }

    // MARK: Zu-zu

    private var zuzu: some View {
        ZuzuCard {
            Text(ask).font(Theme.serif(18)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            if onStudy == nil {
                EmptyView()
            } else if !work.isDone(.senseMaking) || work.tests == 0 {
                Button("Open in the Workshop") { onStudy?() }.buttonStyle(FillButton(color: Theme.coral))
            } else if work.takes == 0 {
                Text("Answer on video in the Studio.").font(.ui(13)).foregroundStyle(Color(hex: 0xD9C8C1))
                Button("Explain it now") { go(.studio) }.buttonStyle(FillButton(color: Theme.coral))
            } else if !section.done {
                Button("Mark this section done", action: onToggleDone).buttonStyle(FillButton(color: Theme.coral))
            }
        }
    }

    private var ask: String {
        if onStudy == nil { return "This course has no PDF yet. Add one and I can learn from you." }
        if work.thoughts == 0 { return "I know nothing about this section yet. What matters most in it?" }
        if !work.isDone(.senseMaking) { return "You have a start. Which thought leads to which?" }
        if work.tests == 0 { return "I have your thoughts now. Want to hear what I make of them?" }
        if work.takes == 0 { return "You heard me use your graph. Why do you think I said what I said?" }
        return "You taught me this and explained it. The next steps open in a later build."
    }

    // MARK: Mastery

    private var mastery: some View {
        VStack(alignment: .leading, spacing: 0) {
            SmallCaps("Mastery in this section").padding(.bottom, 8)
            ForEach(MasteryLevel.allCases) { m in
                let state = level(m)
                Rectangle().fill(Theme.rule).frame(height: 1)
                VStack(spacing: 8) {
                    HStack {
                        Text(m.title).font(.ui(15, weight: .bold)).foregroundStyle(m.color)
                        Spacer()
                        Text(state.note).font(.ui(13)).foregroundStyle(Theme.muted)
                    }
                    ProgressBar(value: state.value, color: m.color)
                }
                .padding(.vertical, 11)
            }
            Text("Bars show work handed in, not a grade.").font(.ui(13)).foregroundStyle(Theme.muted).padding(.top, 6)
            Spacer(minLength: 0)
        }
        .modifier(WhiteCard(fillsHeight: true))
    }

    private func level(_ m: MasteryLevel) -> (value: Double, note: String) {
        switch m {
        case .representational:
            if work.isDone(.senseMaking) { return (1, "Graph started") }
            return (work.thoughts > 0 ? 0.5 : 0, work.thoughts > 0 ? "Not connected yet" : "In step 1")
        case .instructional: return work.tests > 0 ? (1, "\(Agent.name) tested") : (0, "In step 2")
        case .interpretive: return work.takes > 0 ? (1, "Take recorded") : (0, "In step 2")
        case .demonstrative: return (0, "In step 5")
        }
    }
}

/// What you can prove, and the step that proves it.
enum MasteryLevel: String, CaseIterable, Identifiable {
    case representational, instructional, interpretive, demonstrative
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var step: LearningStep {
        switch self {
        case .representational: return .senseMaking
        case .instructional, .interpretive: return .scripting
        case .demonstrative: return .scoping
        }
    }
    var color: Color {
        switch self {
        case .representational: return Theme.teal
        case .instructional: return Color(hex: 0xB45309)
        case .interpretive: return Theme.violet
        case .demonstrative: return Theme.coral
        }
    }
    var paper: Color {
        switch self {
        case .representational: return Theme.tealPaper
        case .instructional: return Color(hex: 0xFDEBD3)
        case .interpretive: return Theme.violetPale
        case .demonstrative: return Color(hex: 0xFDE9E3)
        }
    }
}
