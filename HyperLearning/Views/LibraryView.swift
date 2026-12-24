import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// The Library: your shelves of courses and PDFs, a page for each course, and a turntable for each PDF
/// (v9 mock-ups, screens 1 and 2). Picking a course in the strip above opens its page.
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
    @Query private var takes: [TakeRecord]

    @State private var shelf: LibraryShelf = .everything
    /// The PDF whose turntable is open, if any.
    @State private var openBookPage: String?
    @State private var editing: CourseEdit?
    @State private var importing = false
    @State private var errorText: String?
    @State private var showSelfTest = false
    @State private var showBuyerTest = false

    private var course: CourseRecord? { courses.first { $0.id == courseId } }

    var body: some View {
        Group {
            if let b = books.first(where: { $0.id == openBookPage }) {
                BookPage(book: b, courses: courses,
                         cards: cards.filter { $0.bookId == b.id }, arrows: arrows.filter { $0.bookId == b.id },
                         onBack: { openBookPage = nil }, onOpen: { openInWorkshop(b, nil) }, onRemove: { remove(b) })
                    .id(b.id)
            } else if let c = course {
                CoursePage(course: c, books: books(in: c), cards: cards, arrows: arrows, stories: stories, takes: takes,
                           onBack: { courseId = "" }, onEdit: { editing = CourseEdit(course: c) },
                           onAddPDF: { importing = true }, onOpenBook: { openBookPage = $0.id }, onStudy: openInWorkshop)
                    .id(c.id)
            } else {
                shelves
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.paper)
        .onAppear { EventLog.prime(context) }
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
            GeometryReader { geo in
                HStack(alignment: .top, spacing: 18) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            if shelf == .everything { pickUp }
                            ForEach(shelfNames, id: \.self) { name in courseShelf(name) }
                            if shelf == .everything || shelf == .pdfs { pdfShelf }
                            if shelf != .everything && shelf != .pdfs && shelfNames.isEmpty { emptyShelf }
                        }
                        .padding(.bottom, 20)
                    }
                    if shelf == .everything && geo.size.width > 960 && !domainNames.isEmpty {
                        DomainPanel(map: map) { shared in
                            if let b = books.first(where: { $0.id == shared.bookId }) { openInWorkshop(b, nil) }
                        }
                        .frame(width: 360)
                    }
                }
            }
        }
        .padding(.horizontal, 32).padding(.top, 16)
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                SmallCaps("Library \u{00B7} \(AppVersion.label)")
                Text("Your shelves").font(Theme.serif(30)).foregroundStyle(Theme.ink)
            }
            Spacer()
            HStack(spacing: 4) {
                ForEach(LibraryShelf.allCases) { s in
                    Button { shelf = s } label: {
                        Text(s.title)
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .foregroundStyle(shelf == s ? Color.white : Theme.ink)
                            .background(Capsule().fill(shelf == s ? Theme.ink : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Capsule().fill(Theme.segment))
            Menu {
                Button { showBuyerTest = true } label: { Label("Buyer test", systemImage: "phone.fill") }
                Button { showSelfTest = true } label: { Label("AI self-test", systemImage: "stethoscope") }
            } label: {
                Label("Tests", systemImage: "stethoscope").modifier(MenuPill(color: Theme.violet))
            }
            .fixedSize()
            .sheet(isPresented: $showBuyerTest) { BuyerTestView() }
            Menu {
                Button { editing = CourseEdit(course: nil) } label: { Label("New course\u{2026}", systemImage: "books.vertical") }
                Button { importing = true } label: { Label("Import a PDF\u{2026}", systemImage: "doc.badge.plus") }
                Button { addSample() } label: { Label("Add the sample (5-E paper)", systemImage: "book") }
            } label: {
                Label("Add a course or PDF", systemImage: "plus").modifier(MenuPill(color: Theme.teal))
            }
            .fixedSize()
            .sheet(isPresented: $showSelfTest) { SelfTestView() }
        }
    }

    // MARK: Pick up where you left off

    @ViewBuilder private var pickUp: some View {
        let recent = cards.last.flatMap { c in books.first { $0.id == c.bookId } }
        let mirror = selfCards.first { $0.statusRaw != "dismissed" }
        let story = stories.first
        if recent != nil || mirror != nil || story != nil {
            VStack(alignment: .leading, spacing: 10) {
                SmallCaps("Pick up where you left off")
                HStack(alignment: .top, spacing: 14) {
                    if let b = recent {
                        let mine = cards.filter { $0.bookId == b.id }
                        Snapshot(room: "Workshop", color: Theme.teal, title: b.title,
                                 line: "\(mine.count) thought\(mine.count == 1 ? "" : "s")", tag: courseTitle(b.id)) {
                            GraphPreview(cards: mine, arrows: arrows.filter { $0.bookId == b.id }, dark: true).background(Theme.stage)
                        } action: { openInWorkshop(b, nil) }
                    }
                    if let m = mirror {
                        Snapshot(room: "Mirror", color: Theme.violet, title: m.text,
                                 line: m.statusRaw == "pending" ? "Waiting for you to place it" : "Your latest reflection",
                                 tag: courseTitle(m.bookId)) {
                            Image(systemName: Room.mirror.icon).font(.system(size: 40)).foregroundStyle(Theme.violet)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.violetPale)
                        } action: { go(.mirror) }
                    }
                    if let s = story {
                        let n = takes.filter { $0.storyId == s.id }.count
                        Snapshot(room: "Studio", color: Theme.coral, title: s.title.isEmpty ? "Untitled story" : s.title,
                                 line: n == 0 ? "No takes yet" : "\(n) take\(n == 1 ? "" : "s")", tag: courseTitle(s.bookId)) {
                            Image(systemName: Room.studio.icon).font(.system(size: 40)).foregroundStyle(Theme.coral)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.coral.opacity(0.14))
                        } action: { go(.studio) }
                    }
                }
            }
        }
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
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], alignment: .leading, spacing: 14) {
                ForEach(shelfCourses.filter { $0.mainDomain.lowercased() == name.lowercased() }) { c in
                    CourseCard(course: c, thoughts: thoughtCount(c)) { courseId = c.id }
                }
            }
        }
    }

    private var loosePDFs: [BookRecord] {
        let ids = Set(courses.map(\.id))
        return books.filter { !ids.contains($0.courseId) }
    }

    private var pdfShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            ShelfTitle("My PDFs")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(loosePDFs) { book in
                        Button { openBookPage = book.id } label: { BookCover(book: book, selected: false) }
                            .buttonStyle(.plain)
                    }
                    addTile
                }
                .padding(.vertical, 6)
            }
        }
    }

    private var addTile: some View {
        Menu {
            Button { importing = true } label: { Label("Import a PDF\u{2026}", systemImage: "doc.badge.plus") }
            Button { addSample() } label: { Label("Add the sample (5-E paper)", systemImage: "book") }
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color(hex: 0xCFC7B8), style: StrokeStyle(lineWidth: 2.5, dash: [7, 6]))
                    .frame(width: 160, height: 160)
                    .overlay(Image(systemName: "plus").font(.system(size: 34)).foregroundStyle(Color(hex: 0x9A9387)))
                Text("Add a PDF").font(.system(size: 14)).foregroundStyle(Theme.muted)
            }
        }
    }

    private var emptyShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nothing on this shelf yet").font(Theme.serif(24)).foregroundStyle(Theme.ink)
            Text("Make a course around any PDF: name it, list its sections, and add the PDF.")
                .font(.system(size: 15)).foregroundStyle(Theme.muted)
            Button("New course\u{2026}") { editing = CourseEdit(course: nil, kind: shelf.kind) }
                .buttonStyle(ChipStyle(selected: true, dark: false))
        }
        .padding(.top, 20)
    }

    // MARK: Data

    private func books(in c: CourseRecord) -> [BookRecord] { books.filter { $0.courseId == c.id }.sorted { $0.addedAt < $1.addedAt } }

    private func thoughtCount(_ c: CourseRecord) -> Int {
        let ids = Set(books(in: c).map(\.id))
        return cards.filter { ids.contains($0.bookId) }.count
    }

    private func courseTitle(_ bookId: String) -> String {
        guard let b = books.first(where: { $0.id == bookId }) else { return "" }
        return courses.first { $0.id == b.courseId }?.title ?? "Mine"
    }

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

private struct MenuPill: ViewModifier {
    let color: Color
    func body(content: Content) -> some View {
        content
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(color))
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
    let room: String
    let color: Color
    let title: String
    let line: String
    let tag: String
    @ViewBuilder let picture: () -> Picture
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                picture().frame(height: 104).frame(maxWidth: .infinity).clipped()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        SmallCaps(room, color: color)
                        Spacer(minLength: 4)
                        if !tag.isEmpty { Chip(text: tag, color: color) }
                    }
                    Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text(line).font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                }
                .padding(12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

struct Chip: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text).font(Theme.label(11)).lineLimit(1).foregroundStyle(color)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

private struct CourseCard: View {
    let course: CourseRecord
    let thoughts: Int
    let open: () -> Void

    var body: some View {
        let color = BookCover.color(course.colorIndex)
        let sections = course.sections
        Button(action: open) {
            HStack(alignment: .top, spacing: 13) {
                Text(course.title).font(Theme.serif(14)).foregroundStyle(.white).lineLimit(4)
                    .multilineTextAlignment(.leading).minimumScaleFactor(0.8)
                    .padding(10)
                    .frame(width: 92, height: 92, alignment: .bottomLeading)
                    .background(RoundedRectangle(cornerRadius: 13).fill(color))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top) {
                        Text(course.title).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer(minLength: 4)
                        Chip(text: course.kind.title, color: color)
                    }
                    Text(course.blurb).font(.system(size: 13)).foregroundStyle(Theme.muted)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    HStack(spacing: 9) {
                        if !sections.isEmpty {
                            ProgressBar(value: CourseText.progress(sections), color: color).frame(width: 80)
                        }
                        Text(status(sections)).font(.system(size: 12.5)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
        }
        .buttonStyle(.plain)
    }

    private func status(_ sections: [CourseSection]) -> String {
        if sections.isEmpty { return "\(thoughts) thought\(thoughts == 1 ? "" : "s")" }
        guard let i = sections.firstIndex(where: { !$0.done }) else { return "All \(sections.count) sections done" }
        return "Section \(sections[i].number.isEmpty ? "\(i + 1)" : sections[i].number), \(i + 1) of \(sections.count)"
    }
}

struct ProgressBar: View {
    let value: Double
    let color: Color
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.segment)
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SmallCaps("Your knowledge domains")
                Text(map.shared.isEmpty ? "What you're learning about" : "Joined by your own ideas")
                    .font(Theme.serif(20)).foregroundStyle(Theme.ink)
                bubbles.frame(height: 320)
                if map.domains.count > shown.count {
                    Text("and \(map.domains.count - shown.count) more").font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
                Divider()
                if map.shared.isEmpty {
                    Text("When the same thought turns up in two domains, or two domains lead to one belief in your Mirror, a dashed line joins them here.")
                        .font(.system(size: 13)).foregroundStyle(Theme.muted)
                } else {
                    Text("Dashed line: one of your ideas sits in both domains.")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.ink)
                    ForEach(map.shared.prefix(4)) { s in
                        Button { openShared(s) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\u{201C}\(s.text)\u{201D}").font(.system(size: 14)).foregroundStyle(Theme.ink)
                                Text((s.isBelief ? "Mirror belief: " : "") + s.domains.joined(separator: " and "))
                                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
                            }
                            .multilineTextAlignment(.leading)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.paper))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(18)
        }
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
        .padding(.bottom, 20)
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
                    bubble(d, color: BookCover.color(i), radius: spots[i].radius).position(spots[i].center)
                }
            }
        }
    }

    private func bubble(_ d: KnowledgeMap.Domain, color: Color, radius: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text(d.name).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7)
            Text("\(d.thoughts) thought\(d.thoughts == 1 ? "" : "s")").font(.system(size: 11)).foregroundStyle(Theme.muted)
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
    let onBack: () -> Void
    let onOpen: () -> Void
    let onRemove: () -> Void
    @Environment(\.modelContext) private var context
    @State private var player = LibraryPlayer()
    @State private var confirmRemove = false

    private var courseName: String { courses.first { $0.id == book.courseId }?.title ?? "My PDFs" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    SmallCaps("Library")
                    Text(book.title).font(Theme.serif(30)).foregroundStyle(Theme.ink).lineLimit(2)
                }
                Spacer()
                Button(action: onBack) { Label("Back", systemImage: "chevron.left") }
                    .buttonStyle(ChipStyle(selected: false, dark: false))
                Menu {
                    Button("My PDFs") { move(to: "") }
                    ForEach(courses) { c in Button(c.title) { move(to: c.id) } }
                } label: {
                    Label("On: \(courseName)", systemImage: "books.vertical")
                        .font(Theme.label(13)).foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(Theme.segment))
                }
                .fixedSize()
                Button { confirmRemove = true } label: { Image(systemName: "trash") }
                    .buttonStyle(ChipStyle(selected: false, dark: false))
                    .accessibilityLabel("Remove from Library")
            }
            turntable
            HStack(spacing: 12) {
                Button {
                    if player.isPlaying { player.stop() } else { player.play(cards.map { (id: $0.id, text: $0.text) }) }
                } label: {
                    Label(player.isPlaying ? "Stop" : "Play the graph", systemImage: player.isPlaying ? "stop.fill" : "play.fill")
                }
                .buttonStyle(BigButtonStyle(color: Theme.teal))
                Button {
                    player.stop()
                    onOpen()
                } label: {
                    Label("Open in the Workshop", systemImage: Room.workshop.icon)
                }
                .buttonStyle(BigButtonStyle(color: Theme.ink))
            }
        }
        .padding(.horizontal, 32).padding(.top, 16).padding(.bottom, 20)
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
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity)
            } else {
                Text("\(book.pageCount) pages \u{00B7} \(cards.count) thought\(cards.count == 1 ? "" : "s")")
                    .font(.system(size: 16)).foregroundStyle(Theme.muted)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 28).fill(Color.white))
    }

    private func move(to id: String) {
        book.courseId = id
        try? context.save()
    }
}

/// A book shown as a cover in the crate.
struct BookCover: View {
    let book: BookRecord
    let selected: Bool

    static let palette: [Color] = [Color(hex: 0x5B4BC4), Color(hex: 0xC2410C), Theme.teal, Color(hex: 0x9D174D), Color(hex: 0x1D4ED8)]

    static func color(_ index: Int) -> Color { palette[((index % palette.count) + palette.count) % palette.count] }

    private var color: Color {
        let n = book.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 997 }
        return Self.palette[n % Self.palette.count]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(book.title)
                .font(Theme.serif(19))
                .foregroundStyle(.white)
                .lineLimit(4)
                .padding(14)
                .frame(width: 160, height: 160, alignment: .bottomLeading)
                .background(RoundedRectangle(cornerRadius: 18).fill(color))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.ink, lineWidth: selected ? 4 : 0))
                .shadow(color: .black.opacity(selected ? 0.25 : 0.08), radius: selected ? 10 : 4, y: 4)
                .scaleEffect(selected ? 1.04 : 1)
            Text("PDF · \(book.pageCount) p").font(.system(size: 14)).foregroundStyle(Theme.muted)
        }
    }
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
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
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
    /// Drawn on the dark stage (the Library's snapshots) instead of on white.
    var dark = false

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
            for a in arrows {
                guard let f = cards.first(where: { $0.id == a.fromCardId }), let t = cards.first(where: { $0.id == a.toCardId }) else { continue }
                var p = Path(); p.move(to: pt(f)); p.addLine(to: pt(t))
                gc.stroke(p, with: .color(dark ? Color(hex: 0x4A7F7B) : Color(hex: 0x9EC9C5)), lineWidth: 1.5)
            }
            for c in cards {
                let p = pt(c)
                if c.id == activeId {
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 16, y: p.y - 16, width: 32, height: 32)), with: .color(Theme.coral.opacity(0.25)))
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22)), with: .color(Theme.coral))
                    let label = gc.resolve(Text(c.text).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink))
                    gc.draw(label, at: CGPoint(x: p.x, y: p.y + 24), anchor: .top)
                } else {
                    gc.fill(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(dark ? Theme.tealBright : Theme.teal))
                }
            }
        }
    }
}
