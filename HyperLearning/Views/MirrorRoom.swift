import SwiftUI
import SwiftData

/// The Mirror (v9 mock-ups, screens 3, 4 and 18): many mirrors for the same thoughts, all of your reflections,
/// and the meaning graph. The Mirror is about the learner, so a course never narrows it.
struct MirrorRoom: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SelfCardRecord.createdAt, order: .reverse) private var allThoughts: [SelfCardRecord]
    @Query(sort: \MirrorLookRecord.createdAt, order: .reverse) private var looks: [MirrorLookRecord]
    @Query(sort: \MirrorPlacementRecord.createdAt) private var placements: [MirrorPlacementRecord]
    @Query(sort: \MyMirrorRecord.createdAt) private var myMirrors: [MyMirrorRecord]
    @Query private var books: [BookRecord]
    @AppStorage("mirror.tab") private var tabRaw = MirrorTab.mirrors.rawValue
    /// A mirror another room asked for. Opened once.
    @AppStorage("mirror.goto") private var goto = ""
    /// The mirror that is open, if any.
    @State private var openId: String?
    /// The thought being looked at.
    @State private var focusId: String?
    /// The page of six mirrors (screen 18). A mirror opened from it goes back to it.
    @State private var showingSix = false
    @State private var making = false
    @State private var deleting: MyMirrorRecord?

    private var tab: MirrorTab { MirrorTab(rawValue: tabRaw) ?? .mirrors }
    private var thoughts: [SelfCardRecord] { allThoughts.filter { $0.statusRaw != "dismissed" } }
    private var kept: [SelfCardRecord] { thoughts.filter { $0.statusRaw == "kept" } }
    private var pending: [SelfCardRecord] { thoughts.filter { $0.statusRaw == "pending" } }
    private var focus: SelfCardRecord? { thoughts.first { $0.id == focusId } ?? thoughts.first }
    private var models: [MirrorModel] { MirrorModel.builtIn + myMirrors.map(\.model) }

    var body: some View {
        Group {
            if openId == MirrorModel.lotusId {
                LotusMirrorView(onBack: { openId = nil })
            } else if let m = models.first(where: { $0.id == openId }) {
                OpenMirror(model: m, thoughts: thoughts, looks: looks.filter { $0.mirrorId == m.id }, focus: focus,
                           sits: { sits($0) },
                           onFocus: { focusId = $0 }, onOpen: { openId = $0 }, onBack: { openId = nil },
                           onGraph: { openId = nil; showingSix = false; tabRaw = MirrorTab.graph.rawValue })
                    .id(m.id)
            } else if showingSix {
                SixMirrors(thoughts: thoughts, looks: looks, placements: placements,
                           onOpen: { openId = $0 }, onBack: { showingSix = false })
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    switch tab {
                    case .mirrors: hall
                    case .reflections:
                        ReflectionList(thoughts: thoughts, bookTitle: bookTitle, sits: { sits($0) },
                                       onLook: { focusId = $0; tabRaw = MirrorTab.mirrors.rawValue }, onOpen: { openId = $0 })
                    case .graph: MirrorGraphView(thoughts: kept)
                    case .boards: BoardsView(room: .mirror)
                    }
                }
                .padding(.horizontal, 28).padding(.top, 18)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.paper)
        .onAppear { if !goto.isEmpty { openId = goto; goto = "" } }
        .sheet(isPresented: $making) { MirrorMaker() }
        .alert("Delete this mirror?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete", role: .destructive) { deleteMirror() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your looks in it are deleted too. Your thoughts stay.")
        }
    }

    private var header: some View {
        RoomHeader(room: .mirror, title: tab.heading) {
            PillTabs(options: MirrorTab.allCases, selection: Binding(get: { tab }, set: { tabRaw = $0.rawValue }), label: { $0.title }, color: Theme.violet)
        }
    }

    // MARK: The hall

    private var hall: some View {
        HStack(alignment: .top, spacing: 18) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SixMirrorsDoor { showingSix = true }
                    ForEach(MirrorGroup.allCases) { g in
                        let mirrors = models.filter { $0.group == g }
                        if !mirrors.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                SmallCaps(g.title, color: Theme.violet)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: 10)], alignment: .leading, spacing: 10) {
                                    ForEach(mirrors) { m in mirrorCard(m) }
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 14)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !pending.isEmpty { waiting }
                    focusPanel
                    suggestion
                    makePanel
                }
                .padding(.bottom, 14)
            }
            .frame(width: 360)
        }
    }

    private func mirrorCard(_ m: MirrorModel) -> some View {
        let count = looks.filter { $0.mirrorId == m.id }.count
        // The mirror Zu-zu suggests is outlined, as drawn.
        return Button { openId = m.id } label: {
            VStack(alignment: .leading, spacing: 2) {
                MirrorIcon(model: m).frame(height: 72).frame(maxWidth: .infinity).padding(.bottom, 8)
                Text(m.name).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
                Text(m.question).font(.ui(13)).foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                if m.group == .mine { Chip("Mine", .mine) } else if count > 0 { Chip("\(count) look\(count == 1 ? "" : "s")", .violet) }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 186, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.violet, lineWidth: m.id == suggested?.id ? 2 : 0))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let mine = myMirrors.first(where: { $0.id == m.id }) {
                Button(role: .destructive) { deleting = mine } label: { Label("Delete this mirror", systemImage: "trash") }
            }
        }
    }

    private var waiting: some View {
        MirrorPanel {
            Text("\(pending.count) thought\(pending.count == 1 ? " is" : "s are") waiting for you to place \(pending.count == 1 ? "it" : "them") in the Lotus.")
                .font(.ui(14)).foregroundStyle(Theme.ink)
            Button("Open the Lotus") { openId = MirrorModel.lotusId }.buttonStyle(VioletButton(filled: true))
        }
    }

    private var focusPanel: some View {
        MirrorPanel {
            SmallCaps("Looking at this thought", color: Theme.violet)
            if let t = focus {
                Text("\u{201C}\(t.text)\u{201D}").font(Theme.serif(21)).foregroundStyle(Theme.ink)
                Text(bookTitle(t.bookId)).font(.ui(13)).foregroundStyle(Theme.muted)
                Menu {
                    ForEach(thoughts) { o in Button(o.text) { focusId = o.id } }
                } label: {
                    Text("Choose another").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink)
                        .padding(.horizontal, 15).padding(.vertical, 9).background(RoundedRectangle(cornerRadius: 12).fill(Theme.quiet))
                }
                .fixedSize()
            } else {
                Text("No thoughts about yourself yet. Open any mirror and write one, or finish a Workshop session with Reflect.")
                    .font(.ui(14)).foregroundStyle(Theme.muted)
            }
        }
    }

    private var suggested: MirrorModel? {
        focus.flatMap { t in MirrorModel.suggestion(for: t.text, tried: Set(sits(t.id).map(\.id))) }
    }

    @ViewBuilder private var suggestion: some View {
        if let t = focus, let m = suggested {
            ZuzuCard {
                Text("\(m.why) Want to try \(m.name)?").font(Theme.serif(18)).foregroundStyle(.white)
                Text("You pick the mirror. I only suggest one.").font(.ui(13)).foregroundStyle(Color(hex: 0xD9C8C1))
                Button("Open \(m.name)") { focusId = t.id; openId = m.id }.buttonStyle(VioletButton(filled: true))
            }
        }
    }

    private var makePanel: some View {
        MirrorPanel {
            SmallCaps("Where mirrors come from")
            source("On by default", .on, "Known models, free for everyone")
            source("Course", .course, "Can come with a course package")
            source("Mine", .mine, "One you draw yourself")
            Text("Add boxes, rings or a grid, and write the question for each part.")
                .font(.ui(13)).foregroundStyle(Theme.muted)
            Button("+ Make a mirror") { making = true }
                .buttonStyle(FillButton(color: Theme.violetPale, text: Theme.violetDeep))
        }
    }

    private func source(_ name: String, _ kind: ChipKind, _ text: String) -> some View {
        HStack(spacing: 10) {
            Chip(name, kind)
            Text(text).font(.ui(13)).foregroundStyle(Theme.ink)
        }
    }

    // MARK: Data

    private func bookTitle(_ id: String) -> String { books.first { $0.id == id }?.title ?? "Written in the Mirror" }

    /// The mirrors a thought already sits in, with the part it is in. Newest look first.
    private func sits(_ thoughtId: String) -> [MirrorSeat] {
        var out: [MirrorSeat] = []
        if let p = thoughts.first(where: { $0.id == thoughtId })?.petal, let lotus = models.first(where: { $0.id == MirrorModel.lotusId }) {
            out.append(MirrorSeat(model: lotus, part: p.info.short))
        }
        let mine = placements.filter { $0.selfCardId == thoughtId }
        for look in looks {
            guard let place = mine.first(where: { $0.lookId == look.id }), !out.contains(where: { $0.id == look.mirrorId }),
                  let m = models.first(where: { $0.id == look.mirrorId }) else { continue }
            out.append(MirrorSeat(model: m, part: m.parts.first { $0.id == place.partId }?.title ?? ""))
        }
        return out
    }

    private func deleteMirror() {
        guard let mine = deleting else { return }
        deleting = nil
        let gone = looks.filter { $0.mirrorId == mine.id }
        let ids = Set(gone.map(\.id))
        EventLog.append("mirror_deleted", detail: mine.name, bookId: "", in: context)
        for p in placements where ids.contains(p.lookId) { context.delete(p) }
        for l in gone { context.delete(l) }
        context.delete(mine)
        try? context.save()
    }
}

/// Where a thought sits: a mirror, and the part of it.
struct MirrorSeat: Identifiable {
    let model: MirrorModel
    let part: String
    var id: String { model.id }
}

private enum MirrorTab: String, CaseIterable, Identifiable {
    case mirrors, reflections, graph, boards
    var id: String { rawValue }
    var title: String {
        switch self {
        case .mirrors: return "All mirrors"
        case .reflections: return "My reflections"
        case .graph: return "Graph"
        case .boards: return "Boards"
        }
    }
    var heading: String {
        switch self {
        case .mirrors: return "Pick a mirror and look again"
        case .reflections: return "Your thoughts about yourself"
        case .graph: return "What it means to me"
        case .boards: return Room.mirror.boardQuestion
        }
    }
}

struct MirrorPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }
}

// MARK: - My reflections

/// Every thought about yourself, where it came from, and the mirrors it sits in.
private struct ReflectionList: View {
    let thoughts: [SelfCardRecord]
    let bookTitle: (String) -> String
    let sits: (String) -> [MirrorSeat]
    let onLook: (String) -> Void
    let onOpen: (String) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if thoughts.isEmpty {
                    Text("Nothing here yet. What you say in Reflect, and what you write in a mirror, is kept here.")
                        .font(.ui(15)).foregroundStyle(Theme.muted)
                }
                ForEach(thoughts) { t in row(t) }
            }
            .padding(.bottom, 14)
        }
    }

    private func row(_ t: SelfCardRecord) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(t.text).font(.ui(16, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("\(bookTitle(t.bookId)) \u{00B7} \(t.createdAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.ui(12.5)).foregroundStyle(Theme.muted)
                FlowRow(spacing: 6) {
                    if t.statusRaw == "pending" { Chip("Waiting for you to place it", .coral) }
                    ForEach(sits(t.id)) { seat in
                        Button { onOpen(seat.id) } label: { Chip("\(seat.model.name): \(seat.part)", .violet) }
                            .buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
            Button("Look at it") { onLook(t.id) }.buttonStyle(VioletButton(filled: false))
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
    }
}

// MARK: - Making a mirror

/// Draw your own mirror: a name, a question, a shape, and a question for each part.
private struct MirrorMaker: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var question = ""
    @State private var shape: Drawing = .grid
    @State private var parts: [MirrorPart] = [MirrorPart(id: "a", title: "", question: ""), MirrorPart(id: "b", title: "", question: "")]

    private enum Drawing: String, CaseIterable, Identifiable {
        case grid, stack, rings, forces
        var id: String { rawValue }
        var title: String {
            switch self {
            case .grid: return "Grid"
            case .stack: return "Stack"
            case .rings: return "Rings"
            case .forces: return "Two sides"
            }
        }
        var mirror: MirrorShape {
            switch self {
            case .grid, .stack: return .boxes
            case .rings: return .rings
            case .forces: return .forces
            }
        }
        /// The most parts this shape can draw clearly.
        var most: Int {
            switch self {
            case .grid: return 9
            case .stack: return 6
            case .rings: return 4
            case .forces: return 2
            }
        }
    }

    private var clean: [MirrorPart] {
        Array(parts.filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }.prefix(shape.most))
    }
    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && clean.count >= 2
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Make a mirror").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(VioletButton(filled: false))
                Button("Save") { save() }.buttonStyle(VioletButton(filled: true)).disabled(!ready).opacity(ready ? 1 : 0.4)
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    label("Name")
                    box("Before I say yes", $name)
                    label("The question it asks")
                    box("What am I giving up?", $question)
                    label("Shape")
                    Segmented(options: Drawing.allCases, selection: $shape, label: { $0.title }, color: Theme.violet)
                    label(shape == .rings ? "Rings, from the inside out" : (shape == .forces ? "The two sides, left then right" : "Parts, in reading order"))
                    ForEach($parts) { $p in
                        HStack(spacing: 8) {
                            box("Part", $p.title).frame(width: 190)
                            box("The question for this part", $p.question)
                            Button { parts.removeAll { $0.id == p.id } } label: { Image(systemName: "minus.circle").foregroundStyle(Theme.coral) }
                                .buttonStyle(.plain).disabled(parts.count <= 2).accessibilityLabel("Remove part")
                        }
                    }
                    if parts.count < shape.most {
                        Button { parts.append(MirrorPart(id: UUID().uuidString, title: "", question: "")) } label: { Label("Add a part", systemImage: "plus") }
                            .buttonStyle(VioletButton(filled: false))
                    } else if parts.count > shape.most {
                        Text("This shape holds \(shape.most) parts. Only the first \(shape.most) are saved.")
                            .font(.ui(13)).foregroundStyle(Theme.coral)
                    }
                    if !ready { Text("Give it a name and at least two parts.").font(.ui(13)).foregroundStyle(Theme.muted) }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 560, idealWidth: 660, minHeight: 520, idealHeight: 640)
        .background(Theme.paper)
    }

    private func label(_ t: String) -> some View { Text(t).font(.ui(13, weight: .bold)).foregroundStyle(Theme.muted) }

    private func box(_ hint: String, _ text: Binding<String>) -> some View {
        TextField(hint, text: text).textFieldStyle(.plain).font(.ui(16)).foregroundStyle(Theme.ink)
            .padding(11).background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var saved = clean
        for i in saved.indices where saved[i].question.trimmingCharacters(in: .whitespaces).isEmpty {
            saved[i].question = "What belongs under \u{201C}\(saved[i].title)\u{201D}?"
        }
        if shape == .forces, saved.count == 2 { saved[0].tone = .good; saved[1].tone = .bad }
        let columns = shape == .stack ? 1 : (saved.count > 4 ? 3 : 2)
        let m = MyMirrorRecord(name: n, question: question.trimmingCharacters(in: .whitespacesAndNewlines),
                               shape: shape.mirror, parts: saved, columns: columns)
        context.insert(m)
        try? context.save()
        EventLog.append("mirror_made", detail: n, bookId: "", in: context)
        dismiss()
    }
}
