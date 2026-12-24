import SwiftUI
import SwiftData

/// One course (v9 mock-ups, screen 2): what it is, its sections, and your work in it.
struct CoursePage: View {
    @Bindable var course: CourseRecord
    let books: [BookRecord]
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    let stories: [StoryRecord]
    let takes: [TakeRecord]
    /// Times Zu-zu was tested on a PDF's graph.
    let tests: (String) -> Int
    let triedForceField: Bool
    let onBack: () -> Void
    let onEdit: () -> Void
    let onAddPDF: () -> Void
    let onOpenBook: (BookRecord) -> Void
    let onStudy: (BookRecord, Int?) -> Void
    let go: (Room) -> Void
    @State private var openSection: String?
    @State private var sending = false
    @AppStorage("workshop.board") private var showBoard = false
    @AppStorage(Room.workshop.boardKey) private var boardId = ""
    @Environment(\.modelContext) private var context

    private var color: Color { BookCover.color(course.colorIndex) }

    var body: some View {
        let sections = course.sections
        if let s = sections.first(where: { $0.id == openSection }) {
            SectionPage(section: s, work: work(on: s, in: sections), triedForceField: triedForceField,
                        onBack: { openSection = nil }, onStudy: book(of: s) == nil ? nil : { study(s) }, go: go,
                        onToggleDone: { toggleDone(s) },
                        pages: CourseText.pages(of: s, in: sections, firstBook: books.first?.id ?? ""),
                        onActivity: { start($0, in: s) }, onTick: { tick($0, in: s) })
        } else {
            page(sections)
                .onAppear(perform: linkPDFs)
                .onChange(of: books.count) { linkPDFs() }
        }
    }

    private func page(_ sections: [CourseSection]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            RoomHeader(room: .library, title: course.title) {
                BackLink(text: "Back to the shelves", action: onBack)
                if course.kind == .college {
                    Button("Send my work") { sending = true }.buttonStyle(FillButton(color: Theme.teal))
                }
                Button("Edit course", action: onEdit).buttonStyle(FillButton.quiet)
            }
            HStack(alignment: .top, spacing: 16) {
                about(sections).frame(width: 340)
                sectionList(sections).frame(maxWidth: .infinity)
                VStack(spacing: 14) {
                    adds
                    yourWork
                }
                .frame(width: 440)
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 18)
        .sheet(isPresented: $sending) { SendWorkSheet(course: course, work: courseWork) }
    }

    // MARK: What it is

    private func about(_ sections: [CourseSection]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    cover
                    if !course.blurb.isEmpty { Text(course.blurb).font(.ui(14.5)).foregroundStyle(Theme.ink) }
                    if !course.teacher.isEmpty { Text("From \(course.teacher)").font(.ui(14, weight: .bold)).foregroundStyle(Theme.teal) }
                    if !course.domains.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            SmallCaps("Knowledge domains")
                            FlowRow(spacing: 6) { ForEach(course.domains, id: \.self) { Chip($0, course.kind.chip) } }
                        }
                    }
                    if !course.goals.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            SmallCaps("What you will be able to do")
                            ForEach(course.goals, id: \.self) { Text($0).font(.ui(13.5)).foregroundStyle(Color(hex: 0x4B5563)) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let next = CourseText.current(sections) {
                Button(next.number.isEmpty ? "Continue" : "Continue section \(next.number)") { openSection = next.id }
                    .buttonStyle(FillButton(color: color, wide: true))
            } else if let b = books.first {
                Button("Open in the Workshop") { onStudy(b, nil) }.buttonStyle(FillButton(color: color, wide: true))
            }
        }
        .modifier(WhiteCard(fillsHeight: true))
    }

    /// The course as a record cover, with the record sliding out.
    private var cover: some View {
        ZStack(alignment: .leading) {
            ZStack {
                Circle().fill(Theme.ink)
                Circle().stroke(Color(hex: 0x3A4558), lineWidth: 1).padding(22)
                Circle().stroke(Color(hex: 0x3A4558), lineWidth: 1).padding(40)
                Circle().fill(color).padding(60)
            }
            .frame(width: 164, height: 164)
            .offset(x: 72)
            Text(BookCover.breakable(course.title)).font(Theme.serif(BookCover.size(course.title, fits: 152, largest: 25)))
                .foregroundStyle(.white).lineLimit(5)
                .padding(12)
                .frame(width: 176, height: 176, alignment: .bottomLeading)
                .background(RoundedRectangle(cornerRadius: 14).fill(color))
        }
        .frame(width: 236, height: 176, alignment: .leading)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    // MARK: Sections

    private func sectionList(_ sections: [CourseSection]) -> some View {
        let currentId = CourseText.current(sections)?.id
        return VStack(alignment: .leading, spacing: 8) {
            SmallCaps("Sections")
            if sections.isEmpty {
                Text("No sections yet. List them with Edit course, and give each one the page it starts on.")
                    .font(.ui(14)).foregroundStyle(Theme.muted)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(sections) { s in sectionRow(s, isCurrent: s.id == currentId) }
                }
            }
        }
        .modifier(WhiteCard(fillsHeight: true))
    }

    private func sectionRow(_ s: CourseSection, isCurrent: Bool) -> some View {
        Button { openSection = s.id } label: {
            HStack(spacing: 12) {
                Text(s.number).font(.ui(13, weight: .bold)).foregroundStyle(color)
                    .frame(minWidth: s.number.isEmpty ? 0 : 26, alignment: .leading)
                Text(s.title).font(.ui(16, weight: isCurrent ? .bold : .regular)).foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if s.done {
                    Text("Done").font(.ui(12.5, weight: .bold)).foregroundStyle(Theme.teal)
                } else if isCurrent {
                    Text("You are here").font(.ui(11, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 3).background(Capsule().fill(color))
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(RoundedRectangle(cornerRadius: 10).fill(isCurrent ? color.opacity(0.13) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: What it adds, and your work

    private var adds: some View {
        VStack(alignment: .leading, spacing: 0) {
            SmallCaps("What this course adds to your rooms").padding(.bottom, 8)
            added(.workshop, books.isEmpty ? "No PDF yet" : "\(books.count) PDF\(books.count == 1 ? "" : "s") to build graphs from",
                  "Each section opens at its own page.")
            added(.mirror, "Nothing yet", "A course package can bring its own mirrors.")
            added(.studio, "Nothing yet", "A course package can bring its own prompts.")
            added(.office, "Dashboards for this course", "They count only the work you do in it.")
        }
        .modifier(WhiteCard())
    }

    private func added(_ room: Room, _ title: String, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.rule).frame(height: 1)
            HStack(alignment: .top, spacing: 0) {
                Text(room.title).font(.ui(14, weight: .bold)).foregroundStyle(room.color).frame(width: 98, alignment: .leading)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(line).font(.ui(13)).foregroundStyle(Theme.muted)
                }
            }
            .padding(.vertical, 11)
        }
    }

    private var yourWork: some View {
        let ids = Set(books.map(\.id))
        let storyCount = stories.filter { ids.contains($0.bookId) }.count
        let takeCount = takes.filter { ids.contains($0.bookId) }.count
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SmallCaps("Your work in this course")
                ForEach(books) { b in bookWork(b) }
                if books.isEmpty {
                    Text(course.pdfNames.isEmpty ? "This course has no PDF yet. Add one to start building its graph."
                         : "This class needs a PDF from \(course.teacher): \(CourseText.lines(course.pdfNames).joined(separator: ", ")). Add it here.")
                        .font(.ui(14)).foregroundStyle(Theme.muted)
                } else {
                    fact("Studio", storyCount + takeCount == 0 ? "None yet"
                         : "\(storyCount) stor\(storyCount == 1 ? "y" : "ies"), \(takeCount) take\(takeCount == 1 ? "" : "s")")
                }
                Button("+ Add a PDF to this course", action: onAddPDF)
                    .buttonStyle(books.isEmpty ? FillButton(color: color) : FillButton.quiet)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(WhiteCard(fillsHeight: true))
    }

    private func fact(_ title: String, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(3).multilineTextAlignment(.leading)
            Text(line).font(.ui(13)).foregroundStyle(Theme.muted)
        }
    }

    private func bookWork(_ b: BookRecord) -> some View {
        let mine = cards.filter { $0.bookId == b.id }
        let links = arrows.filter { $0.bookId == b.id }
        return Button { onOpenBook(b) } label: {
            HStack(alignment: .top, spacing: 16) {
                GraphPreview(cards: mine, arrows: links, detailed: true)
                    .frame(width: 194, height: 138)
                    .background(Theme.paper)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 10) {
                    fact(b.title, "\(b.pageCount) pages")
                    fact("Graph", "\(mine.count) thought\(mine.count == 1 ? "" : "s"), \(links.count) connection\(links.count == 1 ? "" : "s")")
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func book(of s: CourseSection) -> BookRecord? { courseWork.book(of: s) }

    private func linkPDFs() {
        guard !course.teacher.isEmpty else { return }
        let was = course.sections
        let now = CourseText.link(was, to: books.map { ($0.id, $0.title) })
        if now != was { course.sections = now; try? context.save() }
    }

    private func study(_ s: CourseSection) {
        guard let b = book(of: s) else { return }
        onStudy(b, s.page > 0 ? s.page : nil)
    }

    private var courseWork: CourseWork { CourseWork(books: books, cards: cards, arrows: arrows, takes: takes, tests: tests) }

    private func work(on s: CourseSection, in sections: [CourseSection]) -> StepProgress { courseWork.progress(on: s, in: sections) }

    private func start(_ a: ClassActivity, in s: CourseSection) {
        // Back to the course's page, which says which PDF to add.
        if a.room != .studio && a.room != .mirror && book(of: s) == nil { openSection = nil; return }
        switch a.kind {
        case .read, .graph, .teach, .reasons:
            showBoard = false
            study(s)
        case .board:
            boardId = a.ref
            showBoard = true
            study(s)
        case .video: go(.studio)
        case .mirror: go(.mirror)
        }
    }

    private func tick(_ a: ClassActivity, in s: CourseSection) {
        var list = course.sections
        guard let i = list.firstIndex(where: { $0.id == s.id }), let j = list[i].activities?.firstIndex(where: { $0.id == a.id }) else { return }
        list[i].activities?[j].done.toggle()
        course.sections = list
        try? context.save()
    }

    private func toggleDone(_ s: CourseSection) {
        var list = course.sections
        guard let i = list.firstIndex(where: { $0.id == s.id }) else { return }
        list[i].done.toggle()
        course.sections = list
        try? context.save()
        EventLog.append(list[i].done ? "section_done" : "section_reopened", detail: "\(course.title): \(s.label)", bookId: "", in: context)
    }
}

// MARK: - Making and editing a course

/// What the editor sheet opens on: an existing course, or nil for a new one of the given kind.
struct CourseEdit: Identifiable {
    let id = UUID()
    let course: CourseRecord?
    var kind: CourseKind = .course
}

/// Type a course in by hand: name, kind, domains, goals, sections and PDFs. Nothing is saved until Save.
struct CourseEditor: View {
    let course: CourseRecord?
    let books: [BookRecord]
    let onSaved: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var blurb: String
    @State private var kind: CourseKind
    @State private var colorIndex: Int
    @State private var domains: String
    @State private var goals: String
    @State private var sections: [CourseSection]
    @State private var bookIds: Set<String>
    @State private var confirmDelete = false

    init(course: CourseRecord?, kind: CourseKind = .course, books: [BookRecord], onSaved: @escaping (String) -> Void) {
        self.course = course
        self.books = books
        self.onSaved = onSaved
        _title = State(initialValue: course?.title ?? "")
        _blurb = State(initialValue: course?.blurb ?? "")
        _kind = State(initialValue: course?.kind ?? kind)
        _colorIndex = State(initialValue: course?.colorIndex ?? 0)
        _domains = State(initialValue: course?.domainsRaw ?? "")
        _goals = State(initialValue: course?.goalsRaw ?? "")
        _sections = State(initialValue: course?.sections ?? [])
        let mine = books.filter { b in course.map { $0.id == b.courseId } ?? false }
        _bookIds = State(initialValue: Set(mine.map(\.id)))
    }

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var chosenBooks: [BookRecord] { books.filter { bookIds.contains($0.id) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(course == nil ? "New course" : "Edit course").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(ChipStyle(selected: false))
                Button("Save") { save() }
                    .buttonStyle(ChipStyle(selected: true))
                    .disabled(cleanTitle.isEmpty)
                    .opacity(cleanTitle.isEmpty ? 0.4 : 1)
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    field("Name") { box("Hard conversations at work", $title, lines: 1...2) }
                    field("Kind") { Segmented(options: CourseKind.allCases, selection: $kind, label: { $0.title }) }
                    field("In a sentence") { box("Who it is for and what it does for them", $blurb, lines: 2...4) }
                    field("Cover") {
                        HStack(spacing: 10) {
                            ForEach(BookCover.palette.indices, id: \.self) { i in
                                Button { colorIndex = i } label: {
                                    RoundedRectangle(cornerRadius: 8).fill(BookCover.color(i)).frame(width: 40, height: 40)
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.ink, lineWidth: i == colorIndex ? 3 : 0))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Cover color \(i + 1)")
                            }
                        }
                    }
                    field("Knowledge domains, one per line. The first is its shelf.") {
                        box("Leadership", $domains, lines: 2...5)
                    }
                    field("What learners will be able to do, one per line") { box("Ask for what you need in a tense meeting", $goals, lines: 2...8) }
                    field("PDFs") { bookPicker }
                    field("Sections") { sectionEditor }
                    if course != nil {
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete course", systemImage: "trash") }
                            .foregroundStyle(Theme.coral)
                    }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 560, idealWidth: 680, minHeight: 560, idealHeight: 760)
        .background(Theme.paper)
        .alert("Delete this course?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its sections and goals are deleted. Its PDFs and your work in them stay, under My PDFs.")
        }
    }

    private func field<Content: View>(_ name: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(name).font(.ui(13, weight: .bold)).foregroundStyle(Theme.muted)
            content()
        }
    }

    private func box(_ hint: String, _ text: Binding<String>, lines: ClosedRange<Int>) -> some View {
        TextField(hint, text: text, axis: .vertical)
            .textFieldStyle(.plain).lineLimit(lines).font(.ui(16)).foregroundStyle(Theme.ink)
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
    }

    @ViewBuilder private var bookPicker: some View {
        if books.isEmpty {
            Text("No PDFs in your Library yet. Save the course, then add its PDF from the course's page.")
                .font(.ui(14)).foregroundStyle(Theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(books) { b in
                    Button {
                        if bookIds.contains(b.id) { bookIds.remove(b.id) } else { bookIds.insert(b.id) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: bookIds.contains(b.id) ? "checkmark.square.fill" : "square").foregroundStyle(Theme.teal)
                            Text(b.title).font(.ui(15)).foregroundStyle(Theme.ink).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sectionEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach($sections) { $s in
                HStack(spacing: 8) {
                    box("0.1", $s.number, lines: 1...1).frame(width: 74)
                    box("Section title", $s.title, lines: 1...2)
                    TextField("Page", text: Binding(get: { s.page > 0 ? "\(s.page)" : "" },
                                                    set: { s.page = Int($0.filter(\.isNumber)) ?? 0 }))
                        .textFieldStyle(.plain).font(.ui(16)).foregroundStyle(Theme.ink)
                        .padding(11).frame(width: 74)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                    if chosenBooks.count > 1 { bookMenu($s) }
                    Button { sections.removeAll { $0.id == s.id } } label: {
                        Image(systemName: "minus.circle").foregroundStyle(Theme.coral)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove section")
                }
            }
            Button { sections.append(CourseSection()) } label: { Label("Add a section", systemImage: "plus") }
                .buttonStyle(ChipStyle(selected: false))
        }
    }

    private func bookMenu(_ s: Binding<CourseSection>) -> some View {
        Menu {
            ForEach(chosenBooks) { b in Button(b.title) { s.wrappedValue.bookId = b.id } }
        } label: {
            Text(chosenBooks.first { $0.id == s.wrappedValue.bookId }?.title ?? "First PDF")
                .font(.ui(13, weight: .bold)).lineLimit(1).foregroundStyle(Theme.ink)
                .frame(width: 110)
        }
    }

    private func save() {
        let c: CourseRecord
        if let course {
            c = course
        } else {
            c = CourseRecord(title: cleanTitle, kind: kind)
            context.insert(c)
        }
        c.title = cleanTitle
        c.blurb = blurb.trimmingCharacters(in: .whitespacesAndNewlines)
        c.kindRaw = kind.rawValue
        c.colorIndex = colorIndex
        c.domainsRaw = domains
        c.goalsRaw = goals
        c.sections = sections.filter { !$0.label.trimmingCharacters(in: .whitespaces).isEmpty }
        for b in books {
            if bookIds.contains(b.id) {
                b.courseId = c.id
            } else if b.courseId == c.id {
                b.courseId = ""
            }
        }
        try? context.save()
        EventLog.append(course == nil ? "course_created" : "course_edited", detail: c.title, bookId: "", in: context)
        onSaved(c.id)
        dismiss()
    }

    private func remove() {
        guard let course else { return }
        for b in books where b.courseId == course.id { b.courseId = "" }
        EventLog.append("course_deleted", detail: course.title, bookId: "", in: context)
        onSaved("")
        dismiss()
        context.delete(course)
        try? context.save()
    }
}
