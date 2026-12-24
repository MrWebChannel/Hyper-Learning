import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// The Library: your shelves of courses and PDFs, a page for each course, and a turntable for each PDF
/// (v9 mock-ups, screens 1 and 2). Picking a course in the course switcher opens its page.
struct LibraryView: View {
    @Binding var courseId: String
    /// Opens a PDF in the Workshop, at the given page if there is one.
    var openInWorkshop: (BookRecord, Int?) -> Void
    var go: (Room) -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \CourseRecord.createdAt) private var courses: [CourseRecord]
    @Query(sort: \BookRecord.addedAt, order: .reverse) private var books: [BookRecord]
    @Query(sort: \CardRecord.createdAt) private var cards: [CardRecord]
    @Query private var arrows: [ArrowRecord]
    @Query private var bridges: [BridgeRecord]
    @Query(sort: \SelfCardRecord.createdAt, order: .reverse) private var selfCards: [SelfCardRecord]
    @Query(sort: \StoryRecord.createdAt, order: .reverse) private var stories: [StoryRecord]
    @Query(sort: \TakeRecord.createdAt, order: .reverse) private var takes: [TakeRecord]
    @Query private var sessions: [SessionRecord]
    @Query(sort: \MirrorLookRecord.createdAt, order: .reverse) private var looks: [MirrorLookRecord]
    @Query private var placements: [MirrorPlacementRecord]
    @Query private var myMirrors: [MyMirrorRecord]
    @Query(sort: \ParcelRecord.sentAt, order: .reverse) private var parcels: [ParcelRecord]
    @AppStorage("ui.fullSize") private var fullSize = true

    @AppStorage("office.desk") private var officeDesk = OfficeDesk.work.rawValue
    @AppStorage("coaching.client") private var coachingClient = ""

    @State private var shelf: LibraryShelf = .everything
    /// The PDF whose turntable is open, if any.
    @State private var openBookPage: String?
    @State private var editing: CourseEdit?
    @State private var importing = false
    /// Asking for a file from a coach or a teacher.
    @State private var opening = false
    @State private var errorText: String?
    @State private var showSelfTest = false
    @State private var showBuyerTest = false

    private var course: CourseRecord? { courses.first { $0.id == courseId } }

    var body: some View {
        Group {
            if let b = books.first(where: { $0.id == openBookPage }) {
                BookPage(book: b, courses: courses,
                         cards: cards.filter { $0.bookId == b.id }, arrows: arrows.filter { $0.bookId == b.id },
                         tests: tests(b.id), takes: takes.filter { $0.bookId == b.id }.count,
                         onBack: { openBookPage = nil }, onOpen: { openInWorkshop(b, nil) }, onRemove: { remove(b) })
                    .id(b.id)
            } else if let c = course {
                CoursePage(course: c, books: books(in: c), cards: cards, arrows: arrows, stories: stories, takes: takes,
                           tests: tests, triedForceField: looks.contains { $0.mirrorId == "force" },
                           onBack: { courseId = "" }, onEdit: { editing = CourseEdit(course: c) },
                           onAddPDF: { importing = true }, onOpenBook: { openBookPage = $0.id }, onStudy: openInWorkshop, go: go)
                    .id(c.id)
            } else {
                shelves
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.paper)
        .onAppear { EventLog.prime(context) }
        .modifier(ParcelOpener(isPresented: $opening) { arrived($0) })
        .onChange(of: courseId) { _, _ in openBookPage = nil }
        .sheet(item: $editing) { e in
            CourseEditor(course: e.course, kind: e.kind, books: books) { courseId = $0 }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            switch result {
            case .success(let url): add { try PDFStore.importPDF(from: url, context: context) }
            case .failure(let error): errorText = error.localizedDescription
            }
        }
        .alert("Couldn't add that PDF",
               isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    // MARK: The shelves

    private var shelves: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if shelf == .coaching, let f = focuses.first, let letter = f.letter(FocusLetter.self) {
                CoachingWeek(focus: f, letter: letter, start: focuses.filter { $0.about == f.about }.map(\.sentAt).min() ?? f.sentAt,
                             books: books, cards: cards, openInWorkshop: openInWorkshop, go: go).id(f.id)
            } else {
            GeometryReader { geo in
                HStack(alignment: .top, spacing: 18) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            if shelf == .everything { pickUp }
                            ForEach(shelfNames, id: \.self) { name in courseShelf(name) }
                            if shelf == .everything && courses.isEmpty { firstCourseShelf }
                            if shelf == .everything || shelf == .pdfs { pdfShelf }
                            if shelf != .everything && shelf != .pdfs && shelfNames.isEmpty { emptyShelf }
                        }
                        .padding(.bottom, 18)
                    }
                    if geo.size.width > 960 {
                        DomainPanel(map: map) { shared in
                            if let b = books.first(where: { $0.id == shared.bookId }) { openInWorkshop(b, nil) }
                        }
                        .frame(width: 404)
                        .padding(.bottom, 18)
                    }
                }
            }
            }
        }
        .padding(.horizontal, 28).padding(.top, 18)
    }

    /// Weeks from a coach, newest first.
    private var focuses: [ParcelRecord] { parcels.filter { $0.incoming && $0.kind == .focus } }

    /// Shows what a file brought. Replies and class work belong in the Office.
    private func arrived(_ a: ParcelInbox.Arrival) {
        switch a {
        case .focus: courseId = ""; openBookPage = nil; shelf = .coaching
        case .classPlan(let id): courseId = id
        case .reply(let id): coachingClient = id; officeDesk = OfficeDesk.coaching.rawValue; go(.office)
        case .classWork(let id): courseId = id; officeDesk = OfficeDesk.teaching.rawValue; go(.office)
        }
    }

    private var header: some View {
        RoomHeader(room: .library, title: shelf == .coaching && !focuses.isEmpty ? "This week with your coach" : "Your shelves") {
            testsMenu
            PillTabs(options: LibraryShelf.allCases, selection: $shelf, label: { $0.title }, color: shelf == .coaching ? Theme.blue : Theme.ink)
            Menu {
                Button { opening = true } label: { Label("Open a file from a coach or teacher\u{2026}", systemImage: "envelope.open") }
                Button { editing = CourseEdit(course: nil) } label: { Label("New course\u{2026}", systemImage: "books.vertical") }
                Button { importing = true } label: { Label("Import a PDF\u{2026}", systemImage: "doc.badge.plus") }
                Button { addSample() } label: { Label("Add the sample PDF (5-E paper)", systemImage: "book") }
                Button { addSampleCourse() } label: { Label("Try the sample course", systemImage: "sparkles") }
            } label: {
                Text("+ Add a course or PDF").font(.ui(13.5, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                    .padding(.horizontal, 15).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.teal))
            }
            .fixedSize()
            .sheet(isPresented: $showSelfTest) { SelfTestView() }
        }
    }

    /// Kole's test tools and the build number. Not in the mock-ups, so kept small.
    private var testsMenu: some View {
        Menu {
            Button { showBuyerTest = true } label: { Label("Buyer test", systemImage: "phone.fill") }
            Button { showSelfTest = true } label: { Label("AI self-test", systemImage: "stethoscope") }
            Toggle("Full-size text", isOn: $fullSize)
            Text("Version \(AppVersion.label)")
        } label: {
            Text("Tests").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.quietInk)
                .padding(.vertical, 9).contentShape(Rectangle())
        }
        .fixedSize()
        .sheet(isPresented: $showBuyerTest) { BuyerTestView() }
    }

    // MARK: Pick up where you left off

    /// Always three pictures, as drawn: the last thing you did in the Workshop, the Mirror and the Studio.
    private var pickUp: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Pick up where you left off")
            HStack(alignment: .top, spacing: 14) {
                workshopSnapshot
                mirrorSnapshot
                studioSnapshot
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var workshopSnapshot: some View {
        let book = cards.last.flatMap { c in books.first { $0.id == c.bookId } } ?? books.first
        let mine = cards.filter { $0.bookId == book?.id }
        let hunches = mine.filter { $0.page == 0 }.count
        let gap = hunches == 0 ? "" : (hunches == 1 ? " One has no page yet." : " \(hunches) have no page yet.")
        return Snapshot(room: .workshop, title: book?.title ?? "Your first graph",
                        line: book == nil ? "Add a PDF to start one." : count(mine.count, "thought") + "." + gap,
                        tag: tag(book?.id ?? "")) {
            GraphPreview(cards: mine, arrows: arrows.filter { $0.bookId == book?.id }, detailed: true).background(Theme.paper)
        } action: {
            if let book { openInWorkshop(book, nil) } else { go(.workshop) }
        }
    }

    private var mirrorSnapshot: some View {
        let models = MirrorModel.builtIn + myMirrors.map(\.model)
        let look = looks.first
        let thought = selfCards.first { $0.statusRaw != "dismissed" }
        let model = models.first { $0.id == look?.mirrorId } ?? models.first { $0.id == MirrorModel.lotusId }
        var title = thought?.text ?? "Pick a mirror and look again"
        var line = thought == nil ? "Nothing in the Mirror yet." : (thought?.statusRaw == "pending" ? "Waiting for you to place it." : "Your latest reflection.")
        if let look, let model {
            title = look.title.isEmpty ? model.name : look.title
            line = "\(model.name), " + count(placements.filter { $0.lookId == look.id }.count, "thought") + "."
        }
        return Snapshot(room: .mirror, title: title, line: line, tag: look == nil ? tag(thought?.bookId ?? "") : nil) {
            Group {
                if let model { MirrorIcon(model: model, onViolet: true).padding(.vertical, 8) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.violetPale)
        } action: { go(.mirror) }
    }

    private var studioSnapshot: some View {
        let story = stories.first
        let mine = takes.filter { $0.storyId == story?.id }
        var line = story == nil ? "Tell what you learned as your own story." : "No takes yet."
        if let last = mine.first {
            let s = Int(last.duration.rounded())
            line = "Take \(mine.count) of this story, \(s / 60):\(s % 60 < 10 ? "0" : "")\(s % 60)."
        }
        let title = story.map { $0.title.isEmpty ? "Untitled story" : $0.title } ?? "Your first story"
        return Snapshot(room: .studio, title: title, line: line, tag: tag(story?.bookId ?? "")) {
            TakePicture(cue: "What got in the way?")
        } action: { go(.studio) }
    }

    private func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    /// The course a PDF belongs to, in its kind's color; "Mine" for a PDF without one.
    private func tag(_ bookId: String) -> (text: String, kind: ChipKind)? {
        guard let b = books.first(where: { $0.id == bookId }) else { return nil }
        guard let c = courses.first(where: { $0.id == b.courseId }) else { return ("Mine", .mine) }
        return (c.title, c.kind.chip)
    }

    // MARK: Shelves of courses and PDFs

    private var shelfCourses: [CourseRecord] {
        switch shelf {
        case .everything: return courses
        case .college: return courses.filter { $0.kind == .college }
        case .courses: return courses.filter { $0.kind == .course }
        case .coaching: return courses.filter { $0.kind == .coaching }
        case .pdfs: return []
        }
    }

    /// One shelf per main domain, in the order the courses were made. "" holds courses without a domain.
    private func domains(of list: [CourseRecord]) -> [String] {
        var seen = Set<String>()
        return list.map(\.mainDomain).filter { seen.insert($0.lowercased()).inserted }
    }

    private var shelfNames: [String] { domains(of: shelfCourses) }
    private var domainNames: [String] { domains(of: courses).filter { !$0.isEmpty } }

    private func courseShelf(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ShelfTitle(name.isEmpty ? "Other courses" : name)
            LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 14) {
                ForEach(shelfCourses.filter { $0.mainDomain.lowercased() == name.lowercased() }) { c in
                    let sections = c.sections
                    ShelfCard(title: c.title, blurb: c.blurb, chip: (c.kind.title, c.kind.chip), color: BookCover.color(c.colorIndex),
                              progress: sections.isEmpty ? nil : CourseText.progress(sections),
                              status: status(sections, thoughts: thoughtCount(c))) { courseId = c.id }
                }
            }
        }
    }

    private var loosePDFs: [BookRecord] {
        let ids = Set(courses.map(\.id))
        return books.filter { !ids.contains($0.courseId) }
    }

    private var twoColumns: [GridItem] { [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)] }

    private var pdfShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            ShelfTitle("My PDFs")
            LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 14) {
                ForEach(loosePDFs) { b in
                    let n = cards.filter { $0.bookId == b.id }.count
                    ShelfCard(title: b.title, blurb: count(b.pageCount, "page"), chip: ("Mine", .mine), color: BookCover.slate,
                              progress: nil, status: count(n, "thought")) { openBookPage = b.id }
                }
                DashedCard(title: "+ Add a PDF", line: "Any PDF: a class reading, a paper, a chapter.") { importing = true }
            }
        }
    }

    /// Shown until there is a course, so the shelves aren't bare.
    private var firstCourseShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            ShelfTitle("Courses")
            LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 14) {
                DashedCard(title: "Try the sample course", line: "Seven sections around the 5-E paper. Delete it whenever you like.") { addSampleCourse() }
                DashedCard(title: "+ New course", line: "Name it, list its sections and add its PDF.") { editing = CourseEdit(course: nil) }
            }
        }
    }

    private var emptyShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nothing on this shelf yet").font(Theme.serif(24)).foregroundStyle(Theme.ink)
            Text("Make a course around any PDF: name it, list its sections, and add the PDF.")
                .font(.ui(15)).foregroundStyle(Theme.muted)
            Button("New course\u{2026}") { editing = CourseEdit(course: nil, kind: shelf.kind) }
                .buttonStyle(FillButton(color: Theme.teal))
            if shelf == .coaching || shelf == .college {
                Text(shelf == .coaching ? "Working with a coach? Open the file they sent you, and your week appears here."
                                        : "Taking a class? Open the file your teacher sent you.")
                    .font(.ui(15)).foregroundStyle(Theme.muted).padding(.top, 8)
                Button("Open a file\u{2026}") { opening = true }.buttonStyle(FillButton(color: Theme.blue))
            }
        }
        .padding(.top, 20)
    }

    // MARK: Data

    private func books(in c: CourseRecord) -> [BookRecord] { books.filter { $0.courseId == c.id }.sorted { $0.addedAt < $1.addedAt } }

    private func thoughtCount(_ c: CourseRecord) -> Int {
        let ids = Set(books(in: c).map(\.id))
        return cards.filter { ids.contains($0.bookId) }.count
    }

    /// "Section 0.3 of 8", as on the mock-ups' cards.
    private func status(_ sections: [CourseSection], thoughts: Int) -> String {
        if sections.isEmpty { return count(thoughts, "thought") }
        guard let i = sections.firstIndex(where: { !$0.done }) else { return "All \(sections.count) sections done" }
        return "Section \(sections[i].number.isEmpty ? "\(i + 1)" : sections[i].number) of \(sections.count)"
    }

    private func tests(_ bookId: String) -> Int { sessions.filter { $0.bookId == bookId }.reduce(0) { $0 + $1.tests } }

    private var map: KnowledgeMap {
        let mainDomain = Dictionary(uniqueKeysWithValues: courses.map { ($0.id, $0.mainDomain) })
        var domainOfBook: [String: String] = [:]
        for b in books {
            if let d = mainDomain[b.courseId], !d.isEmpty { domainOfBook[b.id] = d }
        }
        let kept = selfCards.filter { $0.statusRaw == "kept" }
        return KnowledgeMap.make(
            domainNames: domainNames, domainOfBook: domainOfBook,
            thoughts: cards.map { KnowledgeMap.Thought(id: $0.id, text: $0.text, bookId: $0.bookId) },
            bridges: bridges.map { KnowledgeMap.Bridge(bookId: $0.bookId, beliefId: $0.selfCardId) },
            beliefs: Dictionary(uniqueKeysWithValues: kept.map { ($0.id, $0.text) }))
    }

    /// A small course around the bundled 5-E paper, to see how a course looks. Uses your copy of the paper if you have one,
    /// with the thoughts you already made from it.
    private func addSampleCourse() {
        do {
            let paper = try loosePDFs.first { $0.title.hasPrefix(PDFStore.sampleName) || $0.title.hasPrefix(PDFStore.sampleTitle) }
                ?? PDFStore.addSample(context: context)
            let c = CourseRecord(title: "The 5-E conversation", kind: .college)
            c.blurb = "A sample course: a class paper on asking for what you need in a tense meeting."
            c.colorIndex = 2
            c.domainsRaw = "Hard conversations\nLeadership"
            c.goalsRaw = "Open a tense talk without starting a fight.\nSee the other person's pressures before your own.\nLeave with something useful for both of you."
            c.sections = [("1", "The 5-E approach", 3), ("2", "Enclose and envelop", 4), ("3", "Empathize the externalities", 5),
                          ("4", "Empower the expert", 6), ("5", "Beneficial exits", 8), ("6", "Expanding the positive energy", 9),
                          ("7", "The conversation, before and after", 10)]
                .map { CourseSection(number: $0.0, title: $0.1, page: $0.2) }
            context.insert(c)
            paper.courseId = c.id
            try? context.save()
            EventLog.append("course_created", detail: c.title, bookId: "", in: context)
            courseId = c.id
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func addSample() { add { try PDFStore.addSample(context: context) } }

    /// Adds a PDF to the course that is open, or to My PDFs, and shows its turntable.
    private func add(_ make: () throws -> BookRecord) {
        do {
            let book = try make()
            if let c = course {
                book.courseId = c.id
                try? context.save()
            } else {
                openBookPage = book.id
            }
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func remove(_ book: BookRecord) {
        openBookPage = nil
        PDFStore.delete(book, context: context)
    }
}

/// The Library's tabs.
enum LibraryShelf: String, CaseIterable, Identifiable {
    case everything, college, courses, coaching, pdfs
    var id: String { rawValue }
    var title: String {
        switch self {
        case .everything: return "Everything"
        case .college: return "College"
        case .courses: return "Courses"
        case .coaching: return "Coaching"
        case .pdfs: return "My PDFs"
        }
    }
    /// The kind a new course made from this tab starts as.
    var kind: CourseKind {
        switch self {
        case .college: return .college
        case .coaching: return .coaching
        default: return .course
        }
    }
}

private struct ShelfTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(spacing: 12) {
            SmallCaps(text)
            Rectangle().fill(Theme.rule).frame(height: 1)
        }
    }
}

/// A picture of the last thing you did in one room. Click it to go back there.
private struct Snapshot<Picture: View>: View {
    let room: Room
    let title: String
    let line: String
    let tag: (text: String, kind: ChipKind)?
    @ViewBuilder let picture: () -> Picture
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                picture().frame(height: 104).frame(maxWidth: .infinity).clipped()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        SmallCaps(room.title, color: room.color)
                        Spacer(minLength: 4)
                        if let tag { Chip(tag.text, tag.kind) }
                    }
                    .frame(height: 20)
                    Text(title).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                    Text(line).font(.ui(13)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                .padding(.horizontal, 14).padding(.top, 11).padding(.bottom, 13)
            }
            // The three share the height of the tallest one.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

/// A course or a PDF on a shelf: its cover, what it is, and how far you are.
private struct ShelfCard: View {
    let title: String
    let blurb: String
    let chip: (text: String, kind: ChipKind)
    let color: Color
    let progress: Double?
    let status: String
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 13) {
                Text(BookCover.breakable(title)).font(Theme.serif(BookCover.size(title, fits: 66, largest: 14)))
                    .foregroundStyle(.white).lineLimit(4).multilineTextAlignment(.leading)
                    .padding(11)
                    .frame(width: 88, height: 88, alignment: .bottomLeading)
                    .background(RoundedRectangle(cornerRadius: 13).fill(color))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .top) {
                        Text(title).font(.ui(16, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer(minLength: 4)
                        Chip(chip.text, chip.kind)
                    }
                    Text(blurb).font(.ui(13)).foregroundStyle(Color(hex: 0x4B5563))
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    HStack(spacing: 9) {
                        if let progress { ProgressBar(value: progress, color: color).frame(width: 80) }
                        Text(status).font(.ui(13)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                }
                .frame(height: 88)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// An empty place on a shelf, with what could go there.
private struct DashedCard: View {
    let title: String
    let line: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
                Text(line).font(.ui(13)).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color(hex: 0xCFC7B8), style: StrokeStyle(lineWidth: 2, dash: [7, 6])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ProgressBar: View {
    let value: Double
    let color: Color
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule().fill(color).frame(width: geo.size.width * min(1, max(0, value)))
            }
        }
        .frame(height: 6)
    }
}

/// Your knowledge domains as circles sized by your thoughts. A dashed gold line means one of your ideas sits in both.
private struct DomainPanel: View {
    let map: KnowledgeMap
    let openShared: (KnowledgeMap.Shared) -> Void

    /// Six circles fit; the panel says how many more there are.
    private var shown: [KnowledgeMap.Domain] { Array(map.domains.prefix(6)) }

    private var heading: String {
        let n = map.domains.count
        if n == 0 { return "No domains yet" }
        let words = ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]
        let number = n <= words.count ? words[n - 1] : "\(n)"
        return "\(number) domain\(n == 1 ? "" : "s")" + (map.shared.isEmpty ? "" : ", joined by your own ideas")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                SmallCaps("Your knowledge domains")
                Text(heading).font(Theme.serif(19)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            }
            bubbles.frame(minHeight: 160, maxHeight: .infinity)
            if map.domains.count > shown.count {
                Text("and \(map.domains.count - shown.count) more").font(.ui(13)).foregroundStyle(Theme.muted)
            }
            Rectangle().fill(Theme.rule).frame(height: 1)
            if let s = map.shared.first {
                HStack(spacing: 0) {
                    Text("Dashed line").font(.ui(13, weight: .bold)).foregroundStyle(Theme.gold)
                    Text(": one of your thoughts sits in both domains.").font(.ui(13)).foregroundStyle(Theme.ink)
                }
                Text("\u{201C}\(s.text)\u{201D} sits in \(s.domains.joined(separator: " and "))."
                     + (map.shared.count > 1 ? " So do \(map.shared.count - 1) more of your ideas." : ""))
                    .font(.ui(13)).foregroundStyle(Theme.muted).lineLimit(4)
                Button("Open the shared thought") { openShared(s) }.buttonStyle(FillButton.quiet)
            } else {
                Text(map.domains.isEmpty
                     ? "Make a course and give it a knowledge domain. It appears here as a circle that grows with your thoughts."
                     : "When the same thought turns up in two domains, or two domains lead to one belief in your Mirror, a dashed line joins them here.")
                    .font(.ui(13)).foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }

    private var bubbles: some View {
        GeometryReader { geo in
            let spots = DomainLayout.spots(counts: shown.map(\.thoughts), in: geo.size)
            ZStack {
                Path { p in
                    for pair in pairs {
                        p.move(to: spots[pair.0].center)
                        p.addLine(to: spots[pair.1].center)
                    }
                }
                .stroke(Theme.gold, style: StrokeStyle(lineWidth: 3, dash: [7, 6]))
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, d in
                    bubble(d, color: BookCover.domain(i), radius: spots[i].radius).position(spots[i].center)
                }
            }
        }
    }

    private func bubble(_ d: KnowledgeMap.Domain, color: Color, radius: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text(d.name).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7)
            Text("\(d.thoughts) thought\(d.thoughts == 1 ? "" : "s")").font(.ui(11)).foregroundStyle(Theme.muted)
        }
        .padding(8)
        .frame(width: radius * 2, height: radius * 2)
        .background(Circle().fill(color.opacity(0.14)))
        .background(Circle().fill(Color.white))
        .overlay(Circle().stroke(color, lineWidth: 2))
    }

    /// Which shown circles are joined, each pair once.
    private var pairs: [(Int, Int)] {
        var out: [(Int, Int)] = []
        for a in shown.indices {
            for b in shown.indices where b > a {
                let joined = map.shared.contains { $0.domains.contains(shown[a].name) && $0.domains.contains(shown[b].name) }
                if joined { out.append((a, b)) }
            }
        }
        return out
    }
}

/// Where the domain circles go: on a ring, bigger with more thoughts, never overlapping.
enum DomainLayout {
    struct Spot {
        let center: CGPoint
        let radius: CGFloat
    }

    static func spots(counts: [Int], in size: CGSize) -> [Spot] {
        let n = counts.count
        guard n > 0 else { return [] }
        let half: CGFloat = min(size.width, size.height) / 2
        let mid = CGPoint(x: size.width / 2, y: size.height / 2)
        if n == 1 { return [Spot(center: mid, radius: half * 0.6)] }
        // The largest circles that fit a ring of n inside the box: neighbors just clear each other.
        let s: CGFloat = CGFloat(sin(Double.pi / Double(n)))
        let ring: CGFloat = half / (1 + s)
        let largest: CGFloat = ring * s - 4
        let most = Double(max(1, counts.max() ?? 1))
        return counts.enumerated().map { i, count in
            let angle: Double = -Double.pi / 2 + 2 * Double.pi * Double(i) / Double(n)
            let share: CGFloat = CGFloat((Double(count) / most).squareRoot())
            let center = CGPoint(x: mid.x + ring * CGFloat(cos(angle)), y: mid.y + ring * CGFloat(sin(angle)))
            return Spot(center: center, radius: largest * (0.72 + 0.28 * share))
        }
    }
}

// MARK: - One PDF on the turntable

/// Drop a PDF on the turntable: its graph rises above the record, and "Play the graph" speaks its thoughts.
private struct BookPage: View {
    @Bindable var book: BookRecord
    let courses: [CourseRecord]
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    let tests: Int
    let takes: Int
    let onBack: () -> Void
    let onOpen: () -> Void
    let onRemove: () -> Void
    @Environment(\.modelContext) private var context
    @State private var player = LibraryPlayer()
    @State private var confirmRemove = false

    private var courseName: String { courses.first { $0.id == book.courseId }?.title ?? "My PDFs" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoomHeader(room: .library, title: book.title) {
                BackLink(text: "Back", action: onBack)
                Menu {
                    Button("My PDFs") { move(to: "") }
                    ForEach(courses) { c in Button(c.title) { move(to: c.id) } }
                } label: {
                    Text("Shelf: \(courseName)").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                        .padding(.horizontal, 15).padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.quiet))
                }
                .fixedSize()
                Button { confirmRemove = true } label: { Image(systemName: "trash") }
                    .buttonStyle(FillButton.quiet)
                    .accessibilityLabel("Remove from Library")
            }
            PathCapsule(progress: StepProgress(thoughts: cards.count, connections: arrows.count, tests: tests, takes: takes),
                        subject: book.title)
            turntable
            HStack(spacing: 12) {
                Button {
                    if player.isPlaying { player.stop() } else { player.play(cards.map { (id: $0.id, text: $0.text) }) }
                } label: {
                    Label(player.isPlaying ? "Stop" : "Play the graph", systemImage: player.isPlaying ? "stop.fill" : "play.fill")
                }
                .buttonStyle(FillButton(color: Theme.teal, wide: true))
                Button {
                    player.stop()
                    onOpen()
                } label: {
                    Label("Open in the Workshop", systemImage: Room.workshop.icon)
                }
                .buttonStyle(FillButton(color: Theme.ink, wide: true))
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 18)
        .onDisappear { player.stop() }
        .alert("Remove this PDF?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) {
                player.stop()
                onRemove()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This also deletes the \(cards.count) thought\(cards.count == 1 ? "" : "s") you made from it. It can't be undone.")
        }
    }

    private var turntable: some View {
        VStack(spacing: 10) {
            // Kole (v0.1.36): fixed heights pushed the buttons under the banner on a short window,
            // so the graph and the record shrink to fit (down to a minimum) instead.
            GraphPreview(cards: cards, arrows: arrows, activeId: player.activeId)
                .frame(minHeight: 80, idealHeight: 260, maxHeight: .infinity)
                .layoutPriority(-1)
            Turntable(label: book.title)
                .frame(minHeight: 70, idealHeight: 170, maxHeight: 170)
                .layoutPriority(-1)
            if player.isPlaying {
                HStack(alignment: .top, spacing: 10) {
                    NovaFace(size: 30, speaking: true)
                    Text(player.line)
                        .font(.ui(17))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity)
            } else {
                Text("\(book.pageCount) pages \u{00B7} \(cards.count) thought\(cards.count == 1 ? "" : "s")")
                    .font(.ui(16)).foregroundStyle(Theme.muted)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }

    private func move(to id: String) {
        book.courseId = id
        try? context.save()
    }
}

/// The cover colors, for courses, PDFs and domains.
enum BookCover {
    static let palette: [Color] = [Color(hex: 0x5B4BC4), Color(hex: 0xC2410C), Theme.teal, Color(hex: 0x9D174D), Color(hex: 0x1D4ED8)]
    /// PDFs that aren't part of a course.
    static let slate = Color(hex: 0x5A6680)

    static func color(_ index: Int) -> Color { palette[((index % palette.count) + palette.count) % palette.count] }

    /// A file name like "5EMethodConversation" may break between its words, never inside one.
    static func breakable(_ title: String) -> String {
        var out = ""
        for ch in title {
            if ch.isUppercase, let last = out.last, last.isLowercase { out += "\u{200B}" }
            out.append(ch)
        }
        return out
    }

    /// The type size at which the longest word still fits the cover's width.
    static func size(_ title: String, fits width: CGFloat, largest: CGFloat) -> CGFloat {
        let words = breakable(title).split { " -\u{200B}".contains($0) }
        let longest = CGFloat(words.map(\.count).max() ?? 1)
        return max(9, min(largest, width / (longest * 0.55)))
    }

    /// The domain circles, in the mock-ups' order: orange, violet, teal, then the rest.
    static func domain(_ index: Int) -> Color { color([1, 0, 2, 4, 3][index % 5]) }
}

/// The record on the turntable, with the book's name on the label and a tone arm.
struct Turntable: View {
    let label: String

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, 560), h = geo.size.height
            ZStack {
                Ellipse().fill(Theme.ink).frame(width: w, height: h * 0.62).offset(y: h * 0.06)
                Ellipse().fill(Color(hex: 0x2A3344)).frame(width: w * 0.86, height: h * 0.5)
                Ellipse().stroke(Color(hex: 0x3A4558), lineWidth: 1).frame(width: w * 0.64, height: h * 0.36)
                Text(label.uppercased())
                    .font(.ui(13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .frame(maxWidth: w * 0.42)
                    .background(Capsule().fill(Theme.teal))
                Capsule().fill(Color(hex: 0x9A9387)).frame(width: 7, height: h * 0.42)
                    .rotationEffect(.degrees(35))
                    .offset(x: w * 0.42, y: -h * 0.02)
            }
            .frame(width: geo.size.width, height: h)
        }
    }
}

/// The book's graph rising from the turntable: the learner's own thoughts and connections, scaled to fit.
/// The thought Zu-zu is speaking lights up in coral.
struct GraphPreview: View {
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    var activeId: String? = nil
    /// With arrowheads and the newest thought in coral (the Library's snapshots).
    var detailed = false

    var body: some View {
        Canvas { gc, size in
            guard !cards.isEmpty else {
                // An empty constellation as a hint.
                let pts = [CGPoint(x: 0.5, y: 0.2), CGPoint(x: 0.35, y: 0.45), CGPoint(x: 0.62, y: 0.4), CGPoint(x: 0.45, y: 0.75)]
                for p in pts {
                    let c = CGPoint(x: p.x * size.width, y: p.y * size.height)
                    gc.stroke(Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)),
                              with: .color(Theme.rule), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                }
                return
            }
            let xs: [CGFloat] = cards.map { CGFloat($0.x) }
            let ys: [CGFloat] = cards.map { CGFloat($0.y) }
            let minX: CGFloat = xs.min() ?? 0, maxX: CGFloat = xs.max() ?? 1
            let minY: CGFloat = ys.min() ?? 0, maxY: CGFloat = ys.max() ?? 1
            let sx: CGFloat = (size.width - 60) / max(1, maxX - minX)
            let sy: CGFloat = (size.height - 40) / max(1, maxY - minY)
            let s: CGFloat = min(sx, sy, 1)
            let ox: CGFloat = (size.width - (maxX - minX) * s) / 2
            let oy: CGFloat = (size.height - (maxY - minY) * s) / 2
            func pt(_ c: CardRecord) -> CGPoint { CGPoint(x: ox + (CGFloat(c.x) - minX) * s, y: oy + (CGFloat(c.y) - minY) * s) }
            // In a snapshot the newest thought, and what leads to it, are coral.
            let newest = detailed && cards.count > 1 ? cards.last?.id : nil
            for a in arrows {
                guard let f = cards.first(where: { $0.id == a.fromCardId }), let t = cards.first(where: { $0.id == a.toCardId }) else { continue }
                var p = Path(); p.move(to: pt(f)); p.addLine(to: pt(t))
                let line = a.toCardId == newest ? Theme.coral : Color(hex: 0x9EC9C5)
                gc.stroke(p, with: .color(line), lineWidth: detailed ? 2 : 1.5)
                if detailed { arrowhead(&gc, from: pt(f), to: pt(t), color: line) }
            }
            for c in cards {
                let p = pt(c)
                if c.id == activeId {
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 16, y: p.y - 16, width: 32, height: 32)), with: .color(Theme.coral.opacity(0.25)))
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22)), with: .color(Theme.coral))
                    let label = gc.resolve(Text(c.text).font(.ui(13, weight: .semibold)).foregroundStyle(Theme.ink))
                    gc.draw(label, at: CGPoint(x: p.x, y: p.y + 24), anchor: .top)
                } else {
                    let color = c.id == newest ? Theme.coral : Theme.teal
                    if detailed {
                        gc.fill(Path(ellipseIn: CGRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28)), with: .color(color.opacity(0.22)))
                    }
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(color))
                }
            }
        }
    }

    /// A small triangle that stops at the edge of the thought it points to.
    private func arrowhead(_ gc: inout GraphicsContext, from a: CGPoint, to b: CGPoint, color: Color) {
        let dx: CGFloat = b.x - a.x, dy: CGFloat = b.y - a.y
        let length: CGFloat = (dx * dx + dy * dy).squareRoot()
        guard length > 34 else { return }
        let ux: CGFloat = dx / length, uy: CGFloat = dy / length
        let tip = CGPoint(x: b.x - ux * 15, y: b.y - uy * 15)
        let back = CGPoint(x: tip.x - ux * 11, y: tip.y - uy * 11)
        var p = Path()
        p.move(to: tip)
        p.addLine(to: CGPoint(x: back.x - uy * 5.5, y: back.y + ux * 5.5))
        p.addLine(to: CGPoint(x: back.x + uy * 5.5, y: back.y - ux * 5.5))
        p.closeSubpath()
        gc.fill(p, with: .color(color))
    }
}
