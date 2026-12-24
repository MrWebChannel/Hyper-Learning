import SwiftUI
import SwiftData
import UIKit
import UniformTypeIdentifiers

/// Movable boards in the Studio's Media tab (v9 mock-ups, screen 12): the graphics on the left, the chosen one on the right.
struct BoardShelf<Filters: View>: View {
    let courseId: String
    let scripts: [ScriptRecord]
    let onAdd: (ScriptStep, ScriptRecord?) -> Void
    let onTry: (BoardGraphic) -> Void
    let onOpen: (BoardGraphic, Room) -> Void
    let onRooms: (BoardGraphic) -> Void
    @ViewBuilder let filters: () -> Filters
    @Environment(\.modelContext) private var context
    @Query(sort: \BoardRecord.createdAt, order: .reverse) private var made: [BoardRecord]
    @Query private var courses: [CourseRecord]
    @State private var selectedId = ""
    @State private var making = false
    @State private var deleting = false

    private var mine: [BoardRecord] { made.filter { courseId.isEmpty || $0.courseId.isEmpty || $0.courseId == courseId } }
    private var boards: [BoardGraphic] { mine.map(\.graphic) + BoardGraphic.builtIn }
    private var board: BoardGraphic { boards.first { $0.id == selectedId } ?? boards[0] }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                filters()
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], alignment: .leading, spacing: 14) {
                        ForEach(boards) { b in card(b) }
                        makeCard
                    }
                    .padding(2).padding(.bottom, 14)
                }
            }
            .frame(width: 440)
            panel(board).frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $making) { BoardMaker(courseId: courseId) { selectedId = $0 } }
        .alert("Delete this board?", isPresented: $deleting) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every arrangement you made on it is deleted too. Scripts that use it will skip it.")
        }
    }

    private func chip(_ b: BoardGraphic) -> (text: String, kind: ChipKind) {
        guard b.mine else { return ("On by default", .on) }
        guard let c = courses.first(where: { $0.id == b.courseId }) else { return ("Mine", .mine) }
        return (c.title, c.kind.chip)
    }

    /// A few pieces laid out, so a card shows what the board is for.
    private func sample(_ b: BoardGraphic) -> [BoardPiece] {
        var out = b.pieces
        for (i, p) in b.pieces.prefix(4).enumerated() where !b.shape.areas.isEmpty {
            out = BoardRules.place(p.id, at: b.shape.spot(in: i % b.shape.areas.count, i), in: out)
        }
        return out
    }

    private func card(_ b: BoardGraphic) -> some View {
        let tag = chip(b)
        return Button { selectedId = b.id } label: {
            VStack(alignment: .leading, spacing: 0) {
                BoardStill(picture: BoardPicture(board: b, pieces: sample(b), lit: nil), width: 178)
                    .frame(maxWidth: .infinity).padding(.vertical, 8).background(Color(hex: 0xFBF8F2))
                VStack(alignment: .leading, spacing: 4) {
                    Text(b.title).font(.ui(14.5, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                    Text(b.summary).font(.ui(12.5)).foregroundStyle(Theme.muted).lineLimit(1)
                    Chip(tag.text, tag.kind)
                }
                .padding(.horizontal, 13).padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.coral, lineWidth: b.id == board.id ? 2.5 : 0))
        }
        .buttonStyle(.plain)
    }

    private var makeCard: some View {
        Button { making = true } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("+ Your own graphic").font(.ui(14.5, weight: .bold)).foregroundStyle(Theme.ink)
                Text("A slide saved as a picture, or one of our shapes").font(.ui(12.5)).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: 0xC4BBAB), style: StrokeStyle(lineWidth: 2, dash: [7, 6])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func panel(_ b: BoardGraphic) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 10) {
                    Text(b.title).font(Theme.serif(23)).foregroundStyle(Theme.ink)
                    Spacer(minLength: 8)
                    if b.mine {
                        Button { deleting = true } label: { Image(systemName: "trash").foregroundStyle(Theme.muted) }
                            .buttonStyle(.plain).accessibilityLabel("Delete this board")
                    }
                    Button("Try it") { onTry(b) }.buttonStyle(FillButton(color: Theme.ink))
                }
                GeometryReader { g in BoardStill(picture: BoardPicture(board: b, pieces: sample(b), lit: nil), width: g.size.width) }
                    .aspectRatio(BoardShape.size.width / BoardShape.size.height, contentMode: .fit)
                    .frame(maxWidth: 460)
                    .padding(10).background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0xFBF8F2)))
                SmallCaps("Set-up", color: Theme.coralInk)
                setting("Graphic is locked", "Only the pieces move", true)
                setting("You write on each piece", "One line, your own words", b.canWrite)
                setting("You can add pieces", "Name them yourself", b.canAdd)
                SmallCaps("After arranging, you must say", color: Theme.coralInk)
                HStack(alignment: .top, spacing: 12) {
                    must("How", BoardGraphic.how)
                    must("Why", BoardGraphic.why)
                }
                .fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(Theme.rule).frame(height: 1)
                FlowRow(spacing: 8) {
                    SmallCaps("Open it in").padding(.vertical, 10)
                    open(b, .workshop, Theme.tealPaper)
                    open(b, .mirror, Theme.violetPale)
                    open(b, .office, Color(hex: 0xE9E6E0))
                    Button("See all three") { onRooms(b) }.buttonStyle(FillButton.quiet)
                    AddToScript(scripts: scripts, pick: { onAdd(b.step, $0) }) {
                        Text("Add to a script").font(.ui(13.5, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 15).padding(.vertical, 9).background(RoundedRectangle(cornerRadius: 12).fill(Theme.coral))
                    }
                    .fixedSize()
                }
            }
        }
        .modifier(WhiteCard(padding: 18, fillsHeight: true))
    }

    private func setting(_ title: String, _ line: String, _ on: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
                Text(line).font(.ui(12.5)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Text(on ? "Yes" : "No").font(.ui(13.5, weight: .bold)).foregroundStyle(on ? Theme.teal : Theme.muted)
        }
    }

    private func must(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.ui(15, weight: .bold)).foregroundStyle(Theme.coralInk)
            Text(text).font(.ui(13.5)).foregroundStyle(Theme.ink)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.rule, lineWidth: 1.5))
    }

    private func open(_ b: BoardGraphic, _ room: Room, _ fill: Color) -> some View {
        Button(room.title) { onOpen(b, room) }.buttonStyle(FillButton(color: fill, text: room.color))
    }

    private func delete() {
        guard let r = mine.first(where: { $0.id == board.id }) else { return }
        let id = r.id
        EventLog.append("board_deleted", detail: r.title, bookId: "", in: context)
        for a in (try? context.fetch(FetchDescriptor<ArrangementRecord>())) ?? [] where a.boardId == id { context.delete(a) }
        if !r.picture.isEmpty { try? FileManager.default.removeItem(at: MediaStore.folder.appending(path: r.picture)) }
        selectedId = ""
        context.delete(r)
        try? context.save()
    }
}

extension BoardGraphic {
    /// As a script step: time to arrange, then how and why for the pieces Zu-zu picks.
    var step: ScriptStep {
        ScriptStep(kind: .board, text: "Arrange \u{201C}\(title)\u{201D}, then say how and why", cue: "Move a piece, and say what you are doing", seconds: 90, mediaId: id)
    }
}

// MARK: - One graphic, three rooms

/// Screen 13: the same graphic in each room, with that room's own question and copy.
struct BoardRooms: View {
    let board: BoardGraphic
    let onOpen: (Room) -> Void
    @Query(sort: \ArrangementRecord.createdAt, order: .reverse) private var arrangements: [ArrangementRecord]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("The graphic lives in the Studio. Each room opens its own copy and asks its own question, so one arrangement never overwrites another.")
                    .font(.ui(15)).foregroundStyle(Theme.muted)
                HStack(alignment: .top, spacing: 16) {
                    column(.workshop, "Pieces can stand for thoughts in your graph.")
                    column(.mirror, "Same graphic, now about you. What you do there stays there.")
                    column(.office, "Every arrangement you kept, side by side, with what you said.")
                }
            }
            .padding(.bottom, 14)
        }
    }

    private func column(_ room: Room, _ line: String) -> some View {
        let last = arrangements.first {
            $0.boardId == board.id && (room == .office ? $0.keptAt != nil && $0.roomRaw != Room.mirror.rawValue : $0.roomRaw == room.rawValue)
        }
        // The Mirror is private: only the Mirror shows how it was arranged.
        let shown = room == .mirror ? nil : last
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SmallCaps(room.title, color: room.color)
                Spacer(minLength: 6)
                Chip(room.boardNote.text, room.boardNote.kind)
            }
            Text(room.boardQuestion).font(Theme.serif(19)).foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
            GeometryReader { g in
                BoardStill(picture: BoardPicture(board: board, pieces: shown?.pieces ?? [], lit: nil), width: g.size.width, numbered: true)
            }
            .aspectRatio(BoardShape.size.width / BoardShape.size.height, contentMode: .fit)
            Text(last == nil ? "Not arranged yet." : line).font(.ui(13.5)).foregroundStyle(Theme.muted)
            if let a = shown, !a.how.isEmpty { Text("How: \u{201C}\(a.how)\u{201D}").font(.ui(14)).foregroundStyle(Theme.ink) }
            if let a = shown, !a.why.isEmpty { Text("Why: \u{201C}\(a.why)\u{201D}").font(.ui(14)).foregroundStyle(Theme.ink) }
            Button("Open in the \(room.title)") { onOpen(room) }.buttonStyle(FillButton(color: room.color, wide: true))
        }
        .modifier(WhiteCard(padding: 16))
    }
}

// MARK: - Making a board

private struct BoardMaker: View {
    let courseId: String
    let onMade: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var shape: BoardShape = .ovals
    @State private var areas = ["", "", "", ""]
    @State private var names = ["", "", ""]
    @State private var canWrite = true
    @State private var canAdd = false
    @State private var choosing = false
    @State private var picture = ""
    @State private var problem: String?

    private var clean: [String] { names.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    private var ready: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && (!clean.isEmpty || canAdd) && (shape != .picture || !picture.isEmpty)
    }
    private var preview: BoardGraphic {
        BoardGraphic(id: "preview", title: title, blurb: "", shape: shape, areas: areas, pieces: [], picture: picture)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Your own graphic").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Cancel") { MediaStore.discard(picture); dismiss() }.buttonStyle(FillButton.quiet)
                Button("Save") { save() }.buttonStyle(FillButton(color: Theme.coral)).disabled(!ready)
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    label("Name")
                    box("What is it called?", $title)
                    label("The graphic under the pieces. It never moves.")
                    Segmented(options: BoardShape.allCases, selection: $shape, label: { $0.title }, color: Theme.coral)
                    BoardStill(picture: BoardPicture(board: preview, pieces: [], lit: nil), width: 320)
                        .padding(10).background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
                    if shape == .picture {
                        Button(picture.isEmpty ? "Choose a picture" : "Choose another") { choosing = true }.buttonStyle(FillButton())
                        Text("In PowerPoint or Keynote, take the objects off the slide, then export it as a PNG or JPEG.")
                            .font(.ui(13)).foregroundStyle(Theme.muted)
                        if let problem { Text(problem).font(.ui(13)).foregroundStyle(Theme.coralInk) }
                    } else {
                        label(shape == .boxes ? "Name each box, in reading order" : "Name each area, from the outside in")
                        ForEach(0..<shape.areas.count, id: \.self) { i in box("Area \(i + 1)", $areas[i]) }
                    }
                    label("Pieces to move")
                    ForEach(names.indices, id: \.self) { i in box("Piece \(i + 1)", $names[i]) }
                    if names.count < 12 { Button("+ Another piece") { names.append("") }.buttonStyle(FillButton.quiet) }
                    Toggle("You write one line on each piece", isOn: $canWrite).font(.ui(15)).tint(Theme.coral)
                    Toggle("You can add pieces of your own", isOn: $canAdd).font(.ui(15)).tint(Theme.coral)
                    if !ready { Text("Give it a name and at least one piece\(shape == .picture ? ", and choose a picture" : "").").font(.ui(13)).foregroundStyle(Theme.muted) }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 540, idealHeight: 700)
        .background(Theme.paper)
        .interactiveDismissDisabled()
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.image]) { result in
            do {
                let new = try MediaStore.importPicture(try result.get())
                MediaStore.discard(picture)
                picture = new
                problem = nil
            } catch { problem = error.localizedDescription }
        }
    }

    private func label(_ t: String) -> some View { Text(t).font(.ui(13, weight: .bold)).foregroundStyle(Theme.muted) }

    private func box(_ hint: String, _ text: Binding<String>) -> some View {
        TextField(hint, text: text).textFieldStyle(.plain).font(.ui(16)).foregroundStyle(Theme.ink)
            .padding(11).background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
    }

    private func save() {
        if shape != .picture { MediaStore.discard(picture) }
        let pieces = clean.enumerated().map { i, n in BoardPiece(name: n, look: i % 2 == 0 ? .square : .round) }
        let r = BoardRecord(title: title.trimmingCharacters(in: .whitespaces), shape: shape,
                            areas: areas.prefix(shape.areas.count).map { $0.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces) },
                            pieces: pieces, canWrite: canWrite, canAdd: canAdd, picture: shape == .picture ? picture : "", courseId: courseId)
        context.insert(r)
        try? context.save()
        EventLog.append("board_made", detail: r.title, bookId: "", in: context)
        onMade(r.id)
        dismiss()
    }
}

extension MediaStore {
    struct NotAPicture: LocalizedError { var errorDescription: String? { "That file can't be opened as a picture. Try a PNG or JPEG." } }

    /// Copies a picture into the app's Media folder and returns its new file name.
    static func importPicture(_ url: URL) throws -> String {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard UIImage(data: data) != nil else { throw NotAPicture() }
        let name = "board-" + UUID().uuidString + "." + (url.pathExtension.isEmpty ? "png" : url.pathExtension)
        try data.write(to: folder.appending(path: name))
        return name
    }

    /// Removes a picture that was chosen but not used.
    static func discard(_ file: String) {
        guard !file.isEmpty else { return }
        try? FileManager.default.removeItem(at: folder.appending(path: file))
    }
}
