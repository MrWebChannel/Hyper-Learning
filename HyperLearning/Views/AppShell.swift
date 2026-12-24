import SwiftUI
import SwiftData

/// The app's frame: the six steps and the course switcher on top, the room you're in, and the rooms in the bottom bar (Library, Workshop, Mirror, Studio, Office).
struct AppShell: View {
    @Query(sort: \BookRecord.addedAt, order: .reverse) private var books: [BookRecord]
    @State private var room: Room = .library
    @AppStorage("openBookId") private var openBookId = ""
    @Query private var runs: [QuestionnaireRunRecord]
    @AppStorage("starter.dismissed") private var starterDismissed = false
    @AppStorage("office.tab") private var officeTab = "dash"

    /// The course picked in the strip. Empty means all courses.
    @AppStorage("courseId") private var courseId = ""
    @Query(sort: \CourseRecord.createdAt) private var courses: [CourseRecord]
    @Query private var cards: [CardRecord]
    @Query private var arrows: [ArrowRecord]
    @Query private var sessions: [SessionRecord]
    @Query private var takes: [TakeRecord]

    private var course: CourseRecord? { courses.first { $0.id == courseId } }

    /// The PDFs the rooms show: the chosen course's, or all of them.
    private var shownBooks: [BookRecord] {
        guard let c = course else { return books }
        return books.filter { $0.courseId == c.id }
    }

    private var courseBooks: Set<String>? { course == nil ? nil : Set(shownBooks.map(\.id)) }

    private var openBook: BookRecord? {
        shownBooks.first { $0.id == openBookId } ?? shownBooks.first
    }

    /// The six steps are counted for the chosen course, or for the open PDF when all courses are shown.
    private var progress: StepProgress {
        let ids = courseBooks ?? Set([openBook?.id].compactMap { $0 })
        return StepProgress(thoughts: cards.filter { ids.contains($0.bookId) }.count,
                            connections: arrows.filter { ids.contains($0.bookId) }.count,
                            tests: sessions.filter { ids.contains($0.bookId) }.reduce(0) { $0 + $1.tests },
                            takes: takes.filter { ids.contains($0.bookId) }.count)
    }

    /// Opens a PDF in the Workshop. A PDF from outside the chosen course goes back to all courses.
    private func openInWorkshop(_ book: BookRecord, page: Int?) {
        if let c = course, book.courseId != c.id { courseId = "" }
        if let page, page > 0 { book.lastPage = min(page, max(1, book.pageCount)) }
        openBookId = book.id
        room = .workshop
    }

    var body: some View {
        // Kole (v0.1.34/35): the room bar was pushed off the bottom when a room or the banner was taller than the
        // window. The bar and banner are now pinned as a bottom inset; the room gets only the space left above them.
        Group {
                switch room {
                case .library:
                    LibraryView(courseId: $courseId, openInWorkshop: { openInWorkshop($0, page: $1) }, go: { room = $0 })
                case .workshop:
                    if let book = openBook {
                        WorkspaceView(book: book).id(book.id)
                    } else {
                        PlaceholderRoom(title: course == nil ? "No graph yet" : "No PDF in this course yet",
                                        text: course == nil ? "Add a PDF in the Library, then open it in the Workshop."
                                                            : "Add its PDF on the course's page in the Library, or choose All courses above.",
                                        icon: "point.3.connected.trianglepath.dotted", dark: true)
                    }
                case .mirror:
                    MirrorView()
                case .studio:
                    StudioView(bookId: openBook?.id ?? "", courseBooks: courseBooks)
                case .office:
                    OfficeView(courseBooks: courseBooks)
                }
            }
        // Top-aligned, so a room that still can't fit loses its bottom edge, never its top row.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .clipped()
        .safeAreaInset(edge: .top, spacing: 0) {
            RoomStrip(courses: courses, courseId: $courseId, progress: progress,
                      subject: course?.title ?? openBook?.title ?? "", dark: room == .workshop)
                .fixedSize(horizontal: false, vertical: true)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
            // Signup: the starter sheets come first (Kole, 2026-12-17). Offered until taken or dismissed.
            if runs.isEmpty && !starterDismissed && !(room == .office && officeTab == "sheets") {
                HStack(spacing: 12) {
                    Image(systemName: "list.clipboard").foregroundStyle(Theme.violet)
                    Text("Start with your starter sheets: interests, then values. About 15 minutes, and you can retake them in each course.")
                        .font(.system(size: 14)).foregroundStyle(Theme.ink)
                    Spacer()
                    Button("Take them") { officeTab = "sheets"; room = .office }
                        .buttonStyle(VioletButton(filled: true))
                    Button("Later") { starterDismissed = true }
                        .buttonStyle(VioletButton(filled: false))
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(Theme.violetPale)
            }
            RoomBar(room: $room, dark: room == .workshop)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(room == .workshop ? Theme.stage : Theme.paper)
    }
}

struct PlaceholderRoom: View {
    let title: String
    let text: String
    let icon: String
    let dark: Bool

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 54))
                .foregroundStyle(dark ? Theme.tealBright : Theme.violet)
            Text(title)
                .font(Theme.serif(34))
                .foregroundStyle(dark ? Color.white : Theme.ink)
            Text(text)
                .font(.system(size: 17))
                .multilineTextAlignment(.center)
                .foregroundStyle(dark ? Theme.mutedOnDark : Theme.muted)
                .frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(dark ? Theme.stage : Theme.paper)
    }
}
