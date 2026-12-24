import SwiftUI

/// The strip along the top of every room: the six steps on the left, the course switcher on the right.
/// A course never changes a room; picking one only narrows what the room shows (v9 mock-ups).
struct RoomStrip: View {
    let courses: [CourseRecord]
    @Binding var courseId: String
    let progress: StepProgress
    /// What the steps are counted for: a course or one PDF.
    let subject: String
    var dark = false
    @State private var openStep: LearningStep?

    private var course: CourseRecord? { courses.first { $0.id == courseId } }

    var body: some View {
        HStack(spacing: 16) {
            // Titles on every step when there's room, otherwise only on the current one.
            ViewThatFits(in: .horizontal) {
                path(allTitles: true)
                path(allTitles: false)
            }
            Spacer(minLength: 0)
            switcher
        }
        .padding(.horizontal, 24).padding(.vertical, 8)
        .background(dark ? Color(hex: 0x0B111C) : Color.white)
        .overlay(alignment: .bottom) {
            Rectangle().fill(dark ? Color(hex: 0x1E2738) : Theme.segment).frame(height: 1)
        }
    }

    private func path(allTitles: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(LearningStep.allCases) { step in
                if step != .senseMaking {
                    Rectangle().fill(dark ? Color.white.opacity(0.2) : Theme.rule).frame(width: 14, height: 2)
                }
                stepButton(step, showTitle: allTitles || step == progress.current)
            }
        }
        .fixedSize()
    }

    private func stepButton(_ step: LearningStep, showTitle: Bool) -> some View {
        let done = progress.isDone(step)
        let current = step == progress.current
        let on = dark ? Theme.tealBright : Theme.teal
        let quiet = dark ? Theme.mutedOnDark : Theme.muted
        return Button { openStep = step } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle().fill(done || current ? on : Color.clear)
                    Circle().stroke(done || current ? on : quiet, lineWidth: 1.5)
                    if done {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy))
                    } else {
                        Text("\(step.number)").font(.system(size: 11, weight: .bold))
                    }
                }
                .foregroundStyle(done || current ? (dark ? Theme.stage : Color.white) : quiet)
                .frame(width: 20, height: 20)
                if showTitle {
                    Text(step.title)
                        .font(.system(size: 13, weight: current ? .bold : .medium))
                        .foregroundStyle(current ? (dark ? Color.white : Theme.ink) : quiet)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Step \(step.number), \(step.title)\(done ? ", done" : "")")
        .popover(isPresented: Binding(get: { openStep == step }, set: { if !$0 && openStep == step { openStep = nil } })) {
            StepCard(step: step, progress: progress, subject: subject)
        }
    }

    private var switcher: some View {
        Menu {
            Button { courseId = "" } label: {
                Label("All courses", systemImage: course == nil ? "checkmark" : "books.vertical")
            }
            ForEach(courses) { c in
                Button { courseId = c.id } label: {
                    Label(c.title, systemImage: c.id == courseId ? "checkmark" : "book.closed")
                }
            }
        } label: {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(course.map { BookCover.color($0.colorIndex) } ?? (dark ? Color.white : Theme.ink))
                    .frame(width: 14, height: 14)
                Text(course?.title ?? "All courses").font(.system(size: 14, weight: .bold)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(dark ? Color.white : Theme.ink)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10).fill(dark ? Color.white.opacity(0.1) : Theme.paper))
            .frame(maxWidth: 240, alignment: .trailing)
        }
        .fixedSize()
    }
}

/// One step explained: Kole's definition, what to do for it here, and what there is so far.
private struct StepCard: View {
    let step: LearningStep
    let progress: StepProgress
    let subject: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Step \(step.number) of 6", color: Theme.teal)
            Text(step.title).font(Theme.serif(24)).foregroundStyle(Theme.ink)
            Text(step.definition).font(.system(size: 15)).foregroundStyle(Theme.ink)
            Divider()
            Text(step.doing).font(.system(size: 14)).foregroundStyle(Theme.ink)
            if step.isBuilt {
                Text(subject.isEmpty ? progress.evidence(step) : "\(subject). \(progress.evidence(step))")
                    .font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
            if let m = step.mastery {
                Text("Mastery it can show: \(m)").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.violetDeep)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(width: 340, alignment: .leading)
        .background(Color.white)
        .presentationCompactAdaptation(.popover)
    }
}
