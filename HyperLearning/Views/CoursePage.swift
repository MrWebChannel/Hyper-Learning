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
    let onBack: () -> Void
    let onEdit: () -> Void
    let onAddPDF: () -> Void
    let onOpenBook: (BookRecord) -> Void
    let onStudy: (BookRecord, Int?) -> Void
    @Environment(\.modelContext) private var context

    private var color: Color { BookCover.color(course.colorIndex) }

    var body: some View {
        let sections = course.sections
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    SmallCaps("Library \u{00B7} \(course.kind.title)")
                    Text(course.title).font(Theme.serif(30)).foregroundStyle(Theme.ink).lineLimit(1)
                }
                Spacer()
                Button(action: onBack) { Label("Back to the shelves", systemImage: "chevron.left") }
                    .buttonStyle(ChipStyle(selected: false, dark: false))
                Button(action: onEdit) { Label("Edit course", systemImage: "pencil") }
                    .buttonStyle(ChipStyle(selected: false, dark: false))
            }
            HStack(alignment: .top, spacing: 16) {
                about(sections).frame(width: 300)
                sectionList(sections).frame(maxWidth: .infinity)
                work.frame(width: 340)
            }
        }
        .padding(.horizontal, 32).padding(.top, 16).padding(.bottom, 20)
    }

    // MARK: What it is

    private func about(_ sections: [CourseSection]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    cover
                    if !course.blurb.isEmpty { Text(course.blurb).font(.system(size: 15)).foregroundStyle(Theme.ink) }
                    if !course.domains.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            SmallCaps("Knowledge domains")
                            FlowRow(spacing: 6) { ForEach(course.domains, id: \.self) { Chip(text: $0, color: color) } }
                        }
                    }
                    if !course.goals.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            SmallCaps("What you will be able to do")
                            ForEach(course.goals, id: \.self) { Text($0).font(.system(size: 14)).foregroundStyle(Theme.ink) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let next = CourseText.current(sections) {
                Button(next.number.isEmpty ? "Continue" : "Continue section \(next.number)") { study(next) }
                    .buttonStyle(BigButtonStyle(color: color))
                    .disabled(books.isEmpty)
            } else if let b = books.first {
                Button("Open in the Workshop") { onStudy(b, nil) }.buttonStyle(BigButtonStyle(color: color))
            }
        }
        .modifier(CoursePanel())
    }

    /// The course as a record cover, with the record sliding out.
    private var cover: some View {
        ZStack(alignment: .leading) {
            ZStack {
                Circle().fill(Theme.ink)
                Circle().stroke(Color(hex: 0x3A4558), lineWidth: 1).padding(20)
                Circle().stroke(Color(hex: 0x3A4558), lineWidth: 1).padding(38)
                Circle().fill(color).padding(54)
            }
            .frame(width: 150, height: 150)
            .offset(x: 66)
            Text(course.title).font(Theme.serif(22)).foregroundStyle(.white).lineLimit(4).minimumScaleFactor(0.7)
                .padding(14)
                .frame(width: 160, height: 160, alignment: .bottomLeading)
                .background(RoundedRectangle(cornerRadius: 14).fill(color))
        }
        .frame(width: 220, height: 160, alignment: .leading)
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
                    .font(.system(size: 14)).foregroundStyle(Theme.muted)
            }
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(sections) { s in sectionRow(s, isCurrent: s.id == currentId) }
                }
            }
            if !sections.isEmpty {
                Text("Click a section to open its PDF there. Click its circle when you've finished it.")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
        }
        .modifier(CoursePanel())
    }

    private func sectionRow(_ s: CourseSection, isCurrent: Bool) -> some View {
        HStack(spacing: 12) {
            Button { toggleDone(s) } label: {
                Image(systemName: s.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20)).foregroundStyle(s.done ? Theme.teal : Theme.rule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(s.done ? "Mark as not done" : "Mark as done")
            Button { study(s) } label: {
                HStack(spacing: 12) {
                    if !s.number.isEmpty {
                        Text(s.number).font(.system(size: 13, weight: .bold)).foregroundStyle(color).frame(minWidth: 28, alignment: .leading)
                    }
                    Text(s.title).font(.system(size: 16, weight: isCurrent ? .bold : .regular)).foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    if isCurrent {
                        Text("You are here").font(Theme.label(11)).foregroundStyle(.white)
                            .padding(.horizontal, 9).padding(.vertical, 3).background(Capsule().fill(color))
                    } else if s.page > 0 {
                        Text("p. \(s.page)").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(books.isEmpty)
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 10).fill(isCurrent ? color.opacity(0.12) : Color.clear))
    }

    // MARK: Your work

    private var work: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SmallCaps("Your work in this course")
                ForEach(books) { b in bookWork(b) }
                if books.isEmpty {
                    Text("This course has no PDF yet. Add one to start building its graph.")
                        .font(.system(size: 14)).foregroundStyle(Theme.muted)
                }
                Button(action: onAddPDF) { Label("Add a PDF to this course", systemImage: "doc.badge.plus") }
                    .buttonStyle(ChipStyle(selected: books.isEmpty, dark: false))
                Divider()
                let ids = Set(books.map(\.id))
                let storyCount = stories.filter { ids.contains($0.bookId) }.count
                let takeCount = takes.filter { ids.contains($0.bookId) }.count
                Text("Studio: \(storyCount) stor\(storyCount == 1 ? "y" : "ies"), \(takeCount) take\(takeCount == 1 ? "" : "s")")
                    .font(.system(size: 14)).foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(CoursePanel())
    }

    private func bookWork(_ b: BookRecord) -> some View {
        let mine = cards.filter { $0.bookId == b.id }
        let links = arrows.filter { $0.bookId == b.id }
        return Button { onOpenBook(b) } label: {
            VStack(alignment: .leading, spacing: 6) {
                GraphPreview(cards: mine, arrows: links, dark: true)
                    .frame(height: 120).frame(maxWidth: .infinity)
                    .background(Theme.stage)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Text(b.title).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Text("\(mine.count) thought\(mine.count == 1 ? "" : "s"), \(links.count) connection\(links.count == 1 ? "" : "s")")
                    .font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func study(_ s: CourseSection) {
        guard let b = books.first(where: { $0.id == s.bookId }) ?? books.first else { return }
        onStudy(b, s.page > 0 ? s.page : nil)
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

private struct CoursePanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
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
                Button("Cancel") { dismiss() }.buttonStyle(ChipStyle(selected: false, dark: false))
                Button("Save") { save() }
                    .buttonStyle(ChipStyle(selected: true, dark: false))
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
            Text(name).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.muted)
            content()
        }
    }

    private func box(_ hint: String, _ text: Binding<String>, lines: ClosedRange<Int>) -> some View {
        TextField(hint, text: text, axis: .vertical)
            .textFieldStyle(.plain).lineLimit(lines).font(.system(size: 16)).foregroundStyle(Theme.ink)
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
    }

    @ViewBuilder private var bookPicker: some View {
        if books.isEmpty {
            Text("No PDFs in your Library yet. Save the course, then add its PDF from the course's page.")
                .font(.system(size: 14)).foregroundStyle(Theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(books) { b in
                    Button {
                        if bookIds.contains(b.id) { bookIds.remove(b.id) } else { bookIds.insert(b.id) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: bookIds.contains(b.id) ? "checkmark.square.fill" : "square").foregroundStyle(Theme.teal)
                            Text(b.title).font(.system(size: 15)).foregroundStyle(Theme.ink).lineLimit(1)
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
                        .textFieldStyle(.plain).font(.system(size: 16)).foregroundStyle(Theme.ink)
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
                .buttonStyle(ChipStyle(selected: false, dark: false))
        }
    }

    private func bookMenu(_ s: Binding<CourseSection>) -> some View {
        Menu {
            ForEach(chosenBooks) { b in Button(b.title) { s.wrappedValue.bookId = b.id } }
        } label: {
            Text(chosenBooks.first { $0.id == s.wrappedValue.bookId }?.title ?? "First PDF")
                .font(.system(size: 13, weight: .bold)).lineLimit(1).foregroundStyle(Theme.ink)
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
