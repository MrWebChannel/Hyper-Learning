import SwiftUI
import SwiftData

/// The question each room asks of the same board (v9 mock-ups, screen 13).
extension Room {
    var boardQuestion: String {
        switch self {
        case .workshop: return "What does the reading say goes where?"
        case .mirror: return "Where do these sit in me?"
        case .office: return "How has it changed, and can you defend it?"
        default: return "Say how, then say why"
        }
    }
    var boardNote: (text: String, kind: ChipKind) {
        switch self {
        case .workshop: return ("Goes with your graph", .on)
        case .mirror: return ("Private", .violet)
        case .office: return ("For your review", .gray)
        default: return ("Practice for a take", .coral)
        }
    }
    /// Which board each room has open. Other rooms set it to send you there.
    var boardKey: String { "boards.\(rawValue)" }
}

/// A board in one room: arrange the pieces, then say how and why. Each room keeps its own copy.
struct BoardsView: View {
    let room: Room
    /// The open PDF, in the Workshop. Empty elsewhere.
    var bookId = ""
    @Query(sort: \BoardRecord.createdAt) private var made: [BoardRecord]
    @Query(sort: \ArrangementRecord.createdAt, order: .reverse) private var arrangements: [ArrangementRecord]
    @AppStorage private var boardId: String
    /// The Office starts with the comparison; this shows the board to move instead.
    @State private var again = false

    init(room: Room, bookId: String = "") {
        self.room = room
        self.bookId = bookId
        _boardId = AppStorage(wrappedValue: "", room.boardKey)
    }

    private var boards: [BoardGraphic] { made.map(\.graphic) + BoardGraphic.builtIn }
    private var board: BoardGraphic { boards.first { $0.id == boardId } ?? BoardGraphic.builtIn[0] }
    /// Kept arrangements this room may show, newest first. The Mirror's stay in the Mirror.
    private var kept: [ArrangementRecord] {
        arrangements.filter { a in
            guard a.boardId == board.id, a.keptAt != nil else { return false }
            switch room {
            case .office: return a.roomRaw != Room.mirror.rawValue
            case .workshop: return a.roomRaw == room.rawValue && a.bookId == bookId
            default: return a.roomRaw == room.rawValue
            }
        }
    }
    private var draft: ArrangementRecord? {
        arrangements.first { $0.boardId == board.id && $0.roomRaw == room.rawValue && $0.bookId == bookId && $0.keptAt == nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Menu {
                    ForEach(boards) { b in Button(b.title) { boardId = b.id; again = false } }
                } label: {
                    HStack(spacing: 7) {
                        Text(board.title).font(Theme.serif(20)).foregroundStyle(Theme.ink).lineLimit(1)
                        Image(systemName: "arrowtriangle.down.fill").font(.system(size: 8)).foregroundStyle(Theme.muted)
                    }
                }
                .accessibilityLabel("Board: \(board.title). Choose another")
                Chip(room.boardNote.text, room.boardNote.kind)
                Text(board.blurb).font(.ui(13.5)).foregroundStyle(Theme.muted).lineLimit(1)
                Spacer(minLength: 0)
                if room == .office && !kept.isEmpty {
                    Button(again ? "See what changed" : "Arrange it again") { again.toggle() }
                        .buttonStyle(again ? FillButton.quiet : FillButton(color: Theme.ink))
                }
            }
            if room == .office && !kept.isEmpty && !again {
                BoardCompare(board: board, kept: kept)
            } else {
                BoardEditor(board: board, room: room, bookId: bookId, draft: draft, last: kept.first, onKept: { again = false })
                    .id("\(board.id)|\(bookId)")
            }
        }
        .padding(.bottom, 14)
    }
}

// MARK: - Arranging

private struct BoardEditor: View {
    let board: BoardGraphic
    let room: Room
    let bookId: String
    let draft: ArrangementRecord?
    let last: ArrangementRecord?
    let onKept: () -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \CardRecord.createdAt, order: .reverse) private var allCards: [CardRecord]
    @State private var pieces: [BoardPiece] = []
    @State private var how = ""
    @State private var why = ""
    @State private var selected: String?
    @State private var record: ArrangementRecord?
    @State private var note = ""
    /// Where the pieces were when this one began. Nothing is saved until something differs.
    @State private var base: [BoardPiece] = []

    private var cards: [CardRecord] { allCards.filter { $0.bookId == bookId } }
    private var piece: BoardPiece? { pieces.first { $0.id == selected } }
    private var placed: Int { pieces.filter(\.placed).count }
    private var ready: Bool {
        placed > 0 && !how.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !why.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                BoardCanvas(board: board, pieces: pieces, selected: selected, hint: board.canWrite ? "your words\u{2026}" : "",
                            onSelect: { selected = $0 }, onChange: { move(to: $0, $1) })
                Text("Drag a piece up onto the board. Numbers show the order you placed them.").font(.ui(13)).foregroundStyle(Theme.muted)
            }
            .modifier(WhiteCard(padding: 14, fillsHeight: true))
            ScrollView {
                VStack(spacing: 12) {
                    if let p = piece { piecePanel(p) }
                    if board.canAdd { addPanel }
                    sayPanel
                }
            }
            .frame(width: 310)
        }
        .onAppear(perform: load)
        .onDisappear { try? context.save() }
        .onChange(of: how) { _, _ in store() }
        .onChange(of: why) { _, _ in store() }
    }

    // MARK: One piece

    private func piecePanel(_ p: BoardPiece) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            SmallCaps(p.placed ? "Piece \(p.order)" : "Not on the board yet", color: Theme.coralInk)
            if p.look == .own {
                field("Name this piece", text(p.id, \.name))
            } else {
                Text(p.name).font(.ui(16, weight: .bold)).foregroundStyle(Theme.ink)
            }
            if board.canWrite { field("One line, in your own words", text(p.id, \.line)) }
            HStack(spacing: 8) {
                if !board.shape.areas.isEmpty {
                    Menu {
                        ForEach(Array(board.areas.enumerated()), id: \.offset) { i, name in
                            if !name.isEmpty { Button(name) { move(to: BoardRules.place(p.id, at: board.shape.spot(in: i, p.order + placed), in: pieces), p.id) } }
                        }
                    } label: { quiet("Put it in\u{2026}") }
                    .fixedSize()
                }
                if p.placed { Button("Take it off") { move(to: BoardRules.takeOff(p.id, in: pieces), p.id) }.buttonStyle(FillButton.quiet) }
                if p.look == .own && !board.pieces.contains(where: { $0.id == p.id }) {
                    Button("Delete") {
                        let rest = BoardRules.takeOff(p.id, in: pieces).filter { $0.id != p.id }
                        selected = nil
                        pieces = rest
                        store()
                    }
                    .buttonStyle(FillButton.quiet)
                }
            }
            if room == .workshop { link(p) }
        }
        .modifier(WhiteCard(padding: 16))
    }

    /// In the Workshop a piece can stand for a thought, which is how Zu-zu gets to know it.
    @ViewBuilder private func link(_ p: BoardPiece) -> some View {
        Rectangle().fill(Theme.rule).frame(height: 1)
        if let c = cards.first(where: { $0.id == p.cardId }) {
            Text("In your graph: \(c.text)" + (c.page > 0 ? ", p. \(c.page)" : "")).font(.ui(13.5)).foregroundStyle(Theme.teal)
            Button("Unlink it") { edit(p.id) { $0.cardId = "" } }.buttonStyle(FillButton.quiet)
        } else {
            Text("\(Agent.name) only knows what is in your graph.").font(.ui(13)).foregroundStyle(Theme.muted)
            HStack(spacing: 8) {
                Button("Make it a thought") { makeThought(p) }.buttonStyle(FillButton(color: Theme.teal)).disabled(p.name.isEmpty && p.line.isEmpty)
                if !cards.isEmpty {
                    Menu {
                        ForEach(cards) { c in Button(c.text) { edit(p.id) { $0.cardId = c.id } } }
                    } label: { quiet("Link one\u{2026}") }
                    .fixedSize()
                }
            }
        }
    }

    private func quiet(_ title: String) -> some View {
        Text(title).font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink)
            .padding(.horizontal, 15).padding(.vertical, 9).background(RoundedRectangle(cornerRadius: 12).fill(Theme.quiet))
    }

    private func field(_ hint: String, _ text: Binding<String>) -> some View {
        TextField(hint, text: text).textFieldStyle(.plain).font(.ui(14.5)).foregroundStyle(Theme.ink)
            .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Theme.paper))
    }

    private var addPanel: some View {
        Button("+ Add a piece") {
            let p = BoardPiece(name: "", look: .own)
            pieces.append(p)
            selected = p.id
            store()
        }
        .buttonStyle(FillButton(color: Color(hex: 0xFDE9E3), text: Theme.coralInk, wide: true))
        .disabled(pieces.count >= 15)
    }

    // MARK: How and why

    private var sayPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            say("How", BoardGraphic.how, $how)
            Rectangle().fill(Theme.rule).frame(height: 1)
            say("Why", BoardGraphic.why, $why)
            Button("Keep this arrangement", action: keep).buttonStyle(FillButton(color: room.color, wide: true)).disabled(!ready)
            Text(note.isEmpty ? "Place at least one piece and say how and why. A kept arrangement never changes; the next move starts a new one." : note)
                .font(.ui(13)).foregroundStyle(note.isEmpty ? Theme.muted : Theme.teal)
        }
        .modifier(WhiteCard(padding: 16))
    }

    private func say(_ title: String, _ question: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            SmallCaps(title, color: Theme.coralInk)
            Text(question).font(.ui(14)).foregroundStyle(Theme.ink)
            HStack(alignment: .top, spacing: 8) {
                TextField("Say it in your own words", text: text, axis: .vertical)
                    .textFieldStyle(.plain).font(.ui(14.5)).foregroundStyle(Theme.ink).lineLimit(2...5)
                    .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Theme.paper))
                MicButton(text: text)
            }
        }
    }

    // MARK: Changes

    /// Picks up the unfinished arrangement, or starts from the last kept one, or from an empty board.
    private func load() {
        guard pieces.isEmpty else { return }
        record = draft
        let from = draft ?? last
        pieces = from?.pieces ?? board.pieces
        // Pieces added to the board since then join the ones waiting.
        pieces += board.pieces.filter { b in !pieces.contains { $0.id == b.id } }
        base = pieces
        how = draft?.how ?? ""
        why = draft?.why ?? ""
    }

    private func store() {
        if record == nil {
            guard pieces != base || !how.isEmpty || !why.isEmpty else { return }
            let r = ArrangementRecord(boardId: board.id, room: room.rawValue, bookId: bookId, pieces: pieces)
            context.insert(r)
            record = r
        }
        record?.pieces = pieces
        record?.how = how
        record?.why = why
        note = ""
    }

    private func move(to new: [BoardPiece], _ id: String) {
        pieces = new
        store()
        try? context.save()
        if let p = new.first(where: { $0.id == id }) {
            EventLog.append("piece_moved", detail: "\(board.title), \(room.rawValue): \(p.called) -> \(p.placed ? (board.area(of: p) ?? "board") : "off")", bookId: bookId, in: context)
        }
    }

    private func edit(_ id: String, _ f: (inout BoardPiece) -> Void) {
        guard let i = pieces.firstIndex(where: { $0.id == id }) else { return }
        f(&pieces[i])
        store()
    }

    private func text(_ id: String, _ key: WritableKeyPath<BoardPiece, String>) -> Binding<String> {
        Binding(get: { pieces.first { $0.id == id }?[keyPath: key] ?? "" }, set: { v in edit(id) { $0[keyPath: key] = v } })
    }

    private func makeThought(_ p: BoardPiece) {
        let words = [p.name, p.line].filter { !$0.isEmpty }.joined(separator: ": ")
        let taken = cards.map { CGPoint(x: $0.x, y: $0.y) }
        let spot = GraphLayout.openSpot(in: CGSize(width: 600, height: 420), avoiding: taken)
        let card = CardRecord(bookId: bookId, text: words, note: "From the board \u{201C}\(board.title)\u{201D}", lensId: "", page: 0, x: Double(spot.x), y: Double(spot.y))
        context.insert(card)
        edit(p.id) { $0.cardId = card.id }
        try? context.save()
        EventLog.append("card_added", detail: words, bookId: bookId, in: context)
    }

    private func keep() {
        store()
        record?.keptAt = Date()
        try? context.save()
        EventLog.append("board_kept", detail: "\(board.title), \(room.rawValue), \(placed) pieces", bookId: bookId, in: context)
        record = nil
        base = pieces
        how = ""
        why = ""
        selected = nil
        note = room == .mirror ? "Kept, and private to your Mirror." : "Kept. The Office shows how it changes over time."
        onKept()
    }
}

// MARK: - What changed (Office)

private struct BoardCompare: View {
    let board: BoardGraphic
    /// Newest first, never empty.
    let kept: [ArrangementRecord]
    @State private var nowId: String?
    @State private var thenId: String?

    private var now: ArrangementRecord { kept.first { $0.id == nowId } ?? kept[0] }
    private var then: ArrangementRecord? {
        let at = kept.firstIndex { $0.id == now.id } ?? 0
        let earlier = Array(kept.dropFirst(at + 1))
        return earlier.first { $0.id == thenId } ?? earlier.first
    }

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 16) {
                if let t = then { column(t, "Before") { thenId = $0 } }
                column(now, then == nil ? "Your first one" : "Now") { nowId = $0; thenId = nil }
            }
        }
    }

    private func column(_ a: ArrangementRecord, _ title: String, pick: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SmallCaps(title)
                Spacer()
                Menu {
                    ForEach(kept) { k in Button(when(k)) { pick(k.id) } }
                } label: { Text(when(a)).font(.ui(13, weight: .bold)).foregroundStyle(Theme.ink) }
            }
            GeometryReader { g in BoardStill(picture: BoardPicture(board: board, pieces: a.pieces, lit: nil), width: g.size.width, numbered: true) }
                .aspectRatio(BoardShape.size.width / BoardShape.size.height, contentMode: .fit)
                .padding(10).background(RoundedRectangle(cornerRadius: 13).fill(Theme.paper))
            if a.id == now.id, let t = then {
                let list = BoardRules.changes(from: t.pieces, to: a.pieces, on: board)
                part("Moved since \((t.keptAt ?? t.createdAt).formatted(date: .abbreviated, time: .omitted))", list.isEmpty ? "Nothing moved." : list.joined(separator: "\n"))
            }
            if a.takeId.isEmpty {
                part("How", a.how.isEmpty ? "Not said" : "\u{201C}\(a.how)\u{201D}")
                part("Why", a.why.isEmpty ? "Not said" : "\u{201C}\(a.why)\u{201D}")
            } else {
                part("What you said", "It's on video, in a Studio take.")
            }
        }
        .modifier(WhiteCard(padding: 16))
    }

    private func when(_ a: ArrangementRecord) -> String {
        let place = a.takeId.isEmpty ? (Room(rawValue: a.roomRaw)?.title ?? "") : "Take"
        return "\((a.keptAt ?? a.createdAt).formatted(date: .abbreviated, time: .shortened)), \(place)"
    }

    private func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Rectangle().fill(Theme.rule).frame(height: 1)
            SmallCaps(title).padding(.top, 5)
            Text(text).font(.ui(14.5)).foregroundStyle(Theme.ink)
        }
    }
}
