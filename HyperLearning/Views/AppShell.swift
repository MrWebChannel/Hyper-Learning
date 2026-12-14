import SwiftUI
import SwiftData

/// The app's frame: the room you're in, with the rooms in the bottom bar (Library, Workshop, Mirror, Studio, Office).
struct AppShell: View {
    @Query(sort: \BookRecord.addedAt, order: .reverse) private var books: [BookRecord]
    @State private var room: Room = .library
    @AppStorage("openBookId") private var openBookId = ""

    private var openBook: BookRecord? {
        books.first { $0.id == openBookId } ?? books.first
    }

    var body: some View {
        VStack(spacing: 0) {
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
                    PlaceholderRoom(title: "Studio",
                                    text: "Tell a story from what you learned: what was going on, what got in the way, what you tried and what happened. Coming in a later build.",
                                    icon: "play.rectangle.fill", dark: false)
                case .office:
                    PlaceholderRoom(title: "Office",
                                    text: "Three dashboards (values, moral foundations, interests) that check whether your Mirror, Workshop and Studio agree. Coming in a later build.",
                                    icon: "chart.bar.doc.horizontal", dark: false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            RoomBar(room: $room, dark: room == .workshop)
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
