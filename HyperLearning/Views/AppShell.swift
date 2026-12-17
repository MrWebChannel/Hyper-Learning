import SwiftUI
import SwiftData

/// The app's frame: the room you're in, with the rooms in the bottom bar (Library, Workshop, Mirror, Studio, Office).
struct AppShell: View {
    @Query(sort: \BookRecord.addedAt, order: .reverse) private var books: [BookRecord]
    @State private var room: Room = .library
    @AppStorage("openBookId") private var openBookId = ""
    @Query private var runs: [QuestionnaireRunRecord]
    @AppStorage("starter.dismissed") private var starterDismissed = false
    @AppStorage("office.tab") private var officeTab = "dash"

    private var openBook: BookRecord? {
        books.first { $0.id == openBookId } ?? books.first
    }

    var body: some View {
        // Kole (v0.1.34/35): the room bar was pushed off the bottom when a room or the banner was taller than the
        // window. The bar and banner are now pinned as a bottom inset; the room gets only the space left above them.
        Group {
                switch room {
                case .library:
                    LibraryView(selectedId: $openBookId) { id in
                        openBookId = id
                        room = .workshop
                    }
                case .workshop:
                    if let book = openBook {
                        WorkspaceView(book: book).id(book.id)
                    } else {
                        PlaceholderRoom(title: "No graph yet",
                                        text: "Drop a book on the turntable in the Library, then press Play the graph.",
                                        icon: "point.3.connected.trianglepath.dotted", dark: true)
                    }
                case .mirror:
                    MirrorView()
                case .studio:
                    StudioView(bookId: openBook?.id ?? "")
                case .office:
                    OfficeView()
                }
            }
        // Top-aligned, so a room that still can't fit loses its bottom edge, never its top row.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .clipped()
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
