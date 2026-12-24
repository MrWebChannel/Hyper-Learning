import SwiftUI
import SwiftData

/// "Mastery" in the Office (v9 mock-ups, screen 17): a course's sections against the four levels.
/// The app only gathers the evidence. Marks come from a professor or coach, and can't be sent or received yet.
struct OfficeMastery: View {
    let openInWorkshop: (BookRecord, Int?) -> Void
    let go: (Room) -> Void
    @AppStorage("courseId") private var courseId = ""
    @Query(sort: \CourseRecord.createdAt) private var courses: [CourseRecord]
    @Query(sort: \BookRecord.addedAt) private var books: [BookRecord]
    @Query(sort: \CardRecord.createdAt) private var cards: [CardRecord]
    @Query private var arrows: [ArrowRecord]
    @Query private var sessions: [SessionRecord]
    @Query(sort: \TakeRecord.createdAt, order: .reverse) private var takes: [TakeRecord]
    @State private var openSection: String?

    private var course: CourseRecord? { courses.first { $0.id == courseId } }

    var body: some View {
        if let c = course {
            let sections = c.sections
            if sections.isEmpty {
                note("\(c.title) has no sections yet.", "Add them on the course's page in the Library. Each one becomes a row here.") {
                    Button("Go to the Library") { go(.library) }.buttonStyle(FillButton())
                }
            } else {
                let work = CourseWork(books: books.filter { $0.courseId == c.id }, cards: cards, arrows: arrows, takes: takes,
                                      tests: { id in sessions.filter { $0.bookId == id }.reduce(0) { $0 + $1.tests } })
                let open = sections.first { $0.id == openSection } ?? CourseText.current(sections) ?? sections[0]
                HStack(alignment: .top, spacing: 18) {
                    table(sections, open: open, work)
                    side(open, sections, work).frame(width: 330)
                }
                .padding(.bottom, 14)
            }
        } else if courses.isEmpty {
            note("Mastery follows a course.", "Add a course in the Library. Its sections become the rows here.") {
                Button("Go to the Library") { go(.library) }.buttonStyle(FillButton())
            }
        } else {
            note("Pick a course to see what you can prove in it.", "You can change it any time, top right.") {
                FlowRow(spacing: 8) {
                    ForEach(courses) { c in Button(c.title) { courseId = c.id }.buttonStyle(FillButton(color: BookCover.color(c.colorIndex))) }
                }
            }
        }
    }

    private func note<C: View>(_ title: String, _ line: String, @ViewBuilder _ buttons: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.serif(22)).foregroundStyle(Theme.ink)
            Text(line).font(.ui(14.5)).foregroundStyle(Theme.muted)
            buttons()
        }
        .modifier(WhiteCard(padding: 24))
    }

    // MARK: Sections by levels

    private static let nameWidth: CGFloat = 190

    private func table(_ sections: [CourseSection], open: CourseSection, _ work: CourseWork) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 9) {
                Color.clear.frame(width: Self.nameWidth, height: 1)
                ForEach(Array(MasteryLevel.allCases.enumerated()), id: \.element.id) { i, m in
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(i + 1). \(m.title)").font(.ui(14, weight: .bold)).foregroundStyle(m.color).lineLimit(1).minimumScaleFactor(0.7)
                        Text(m.proof).font(.ui(12.5)).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ScrollView {
                VStack(spacing: 9) {
                    ForEach(sections) { s in
                        let p = work.progress(on: s, in: sections)
                        Button { openSection = s.id } label: {
                            HStack(spacing: 9) {
                                Text(s.label).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
                                    .multilineTextAlignment(.leading).lineLimit(3)
                                    .padding(.leading, 10)
                                    .frame(width: Self.nameWidth, alignment: .leading)
                                ForEach(MasteryLevel.allCases) { m in cell(m, m.state(p)) }
                            }
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 14).fill(s.id == open.id ? Theme.paper : Color.clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text("Your professor or coach gives each mark. The app only gathers the evidence. Sending it arrives in a later build.")
                .font(.ui(13)).foregroundStyle(Theme.muted)
        }
        .modifier(WhiteCard(padding: 20, fillsHeight: true))
    }

    private func cell(_ m: MasteryLevel, _ state: MasteryLevel.Evidence) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        return Text(state.title).font(.ui(13, weight: .bold)).foregroundStyle(state == .ready ? m.color : Theme.ink)
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 74)
            .background(shape.fill(state == .started ? m.paper : Color.white))
            .overlay(shape.strokeBorder(state == .ready ? m.color : (state == .started ? Color.clear : Color(hex: 0xCFC7B8)),
                                        style: StrokeStyle(lineWidth: state == .ready ? 2 : 1, dash: state == .none ? [4, 3] : [])))
            .accessibilityLabel("\(m.title): \(state == .none ? "nothing yet" : state.title)")
    }

    // MARK: The evidence for one section

    private func side(_ s: CourseSection, _ sections: [CourseSection], _ work: CourseWork) -> some View {
        let p = work.progress(on: s, in: sections)
        let paged = work.thoughts(on: s, in: sections).filter { $0.page > 0 }.count
        let book = work.book(of: s)
        let study = { if let b = book { openInWorkshop(b, s.page > 0 ? s.page : nil) } else { go(.library) } }
        return ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    SmallCaps("Evidence for \(s.number.isEmpty ? s.title : s.number)").padding(.bottom, 8)
                    evidence(.representational, p.thoughts == 0 ? "No thoughts yet" : "\(n(p.thoughts, "thought")), \(paged) with a page", open: study)
                    evidence(.instructional, p.tests == 0 ? "\(Agent.name) hasn't been tested yet" : "\(Agent.name) tested \(n(p.tests, "time")) on this PDF", open: study)
                    evidence(.interpretive, p.takes == 0 ? "No take yet" : "\(n(p.takes, "take")) from this PDF", open: { go(.studio) })
                    evidence(.demonstrative, "Your own recorded call. In a later build.", open: nil)
                }
                .modifier(WhiteCard())
                nudge(p, hasPDF: book != nil, study: study)
                VStack(alignment: .leading, spacing: 8) {
                    SmallCaps("Beside your three dashboards")
                    Text("Values, morals and interests stay on their own tab. Mastery shows what you can do. The dashboards show who you are becoming.")
                        .font(.ui(14)).foregroundStyle(Color(hex: 0x4B5563))
                }
                .modifier(WhiteCard())
            }
        }
    }

    private func n(_ count: Int, _ word: String) -> String { "\(count) \(word)\(count == 1 ? "" : "s")" }

    private func evidence(_ m: MasteryLevel, _ line: String, open: (() -> Void)?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.rule).frame(height: 1)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.title).font(.ui(14.5, weight: .bold)).foregroundStyle(m.color)
                    Text(line).font(.ui(13.5)).foregroundStyle(Theme.ink)
                }
                Spacer(minLength: 6)
                if let open {
                    Button(action: open) { Text("Open \u{203A}").font(.ui(13, weight: .bold)).foregroundStyle(Theme.ink).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel("Open \(m.title)")
                }
            }
            .padding(.vertical, 10)
        }
    }

    private func nudge(_ p: StepProgress, hasPDF: Bool, study: @escaping () -> Void) -> some View {
        let ask: String, button: String, action: () -> Void
        if !hasPDF {
            ask = "This course has no PDF yet. Want to add one?"; button = "Go to the Library"; action = { go(.library) }
        } else if !p.isDone(.senseMaking) {
            ask = p.thoughts == 0 ? "I know nothing about this section yet. Will you teach me?" : "Your graph has a start. Which thought leads to which?"
            button = "Go to step 1"; action = study
        } else if p.tests == 0 {
            ask = "Your graph is ready. Want to hear what I make of it?"; button = "Go to step 2"; action = study
        } else if p.takes == 0 {
            ask = "I answered from your graph. Can you explain why I said it?"; button = "Explain it on video"; action = { go(.studio) }
        } else {
            ask = "You have evidence for the first three levels here. Which part would you teach differently now?"; button = "Look again"; action = study
        }
        return ZuzuCard {
            Text(ask).font(Theme.serif(18)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            Button(button, action: action).buttonStyle(FillButton(color: Theme.coral))
        }
    }
}

extension MasteryLevel {
    enum Evidence: Equatable {
        case none, started, ready
        var title: String {
            switch self {
            case .none: return ""
            case .started: return "Started"
            case .ready: return "Evidence ready"
            }
        }
    }

    /// What proves this level.
    var proof: String {
        switch self {
        case .representational: return "Your graph"
        case .instructional: return "\(Agent.name)'s answers"
        case .interpretive: return "Explained on video"
        case .demonstrative: return "Your own call"
        }
    }

    /// Whether there is work to show, never how good it is.
    func state(_ p: StepProgress) -> Evidence {
        switch self {
        case .representational: return p.isDone(.senseMaking) ? .ready : (p.thoughts > 0 ? .started : .none)
        case .instructional: return p.tests > 0 ? .ready : .none
        case .interpretive: return p.takes > 0 ? .ready : .none
        case .demonstrative: return .none
        }
    }
}
