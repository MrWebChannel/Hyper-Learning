import SwiftUI
import SwiftData

/// The Mirror: the learner's value system as a Lotus Blossom board (mock-ups v5.1, M1 and M3).
/// The center is Urde & Greyser's identity matrix turned to "I"; each outer square opens into a blossom
/// whose petals hold the learner's own reflection cards. Zu-zu only suggests where a card goes.
struct MirrorView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SelfCardRecord.createdAt, order: .forward) private var selfCards: [SelfCardRecord]
    @Query private var books: [BookRecord]
    @AppStorage("lotus.showOthers") private var showOthers = true
    @AppStorage("lotus.urdeNames") private var urdeNames = false
    /// Kole (2026-12-17): the lotus flips in place to the meaning graph behind it.
    @AppStorage("mirror.showGraph") private var showGraph = false
    @State private var openPetal: Petal?
    @State private var thinking: Set<String> = []

    private var pending: [SelfCardRecord] { selfCards.filter { $0.statusRaw == "pending" } }
    private var kept: [SelfCardRecord] { selfCards.filter { $0.statusRaw == "kept" } }
    private var unplaced: [SelfCardRecord] { kept.filter { $0.petal == nil && !$0.isCore } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if showGraph {
                MirrorGraphView(thoughts: kept)
            } else if let p = openPetal, p != .core {
                BlossomDetail(petal: p, cards: cards(in: p), pending: pending.filter { $0.suggested == p },
                              showOthers: showOthers, urdeNames: urdeNames,
                              bookTitle: bookTitle, onBack: { openPetal = nil },
                              move: move, setCore: setCore, decide: decide)
            } else {
                HStack(alignment: .top, spacing: 28) {
                    GeometryReader { geo in
                        let side = min(geo.size.width, geo.size.height)
                        LotusBoard(side: side, cardsIn: cards(in:), coreCards: kept.filter(\.isCore),
                                   pending: pending, showOthers: showOthers, urdeNames: urdeNames,
                                   open: { openPetal = $0 }, move: move, setCore: setCore)
                            .frame(width: side, height: side)
                    }
                    .frame(minWidth: 420)
                    sidePanel.frame(width: 420)
                }
            }
        }
        .padding(.horizontal, 32).padding(.top, 20).padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.paper)
        .task(id: pending.map(\.id)) { await suggestMissing() }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                SmallCaps("Mirror", color: Theme.violet)
                Text(showGraph ? "What it means to me" : (openPetal.map { $0.name(urde: urdeNames) } ?? "Who you are becoming"))
                    .font(Theme.serif(30)).foregroundStyle(Theme.ink)
                Text(showGraph
                     ? "The graph behind your lotus: your beliefs, and the values and feelings that connect them."
                     : (openPetal == nil
                        ? "Your thoughts about yourself, sorted into the lotus. Flip it to see the graph behind it."
                        : "One blossom, opened. Its petals hold your thoughts."))
                    .font(.system(size: 14)).foregroundStyle(Theme.muted)
            }
            Spacer()
            HStack(spacing: 0) {
                ForEach([false, true], id: \.self) { graph in
                    Button { withAnimation(.easeInOut(duration: 0.3)) { showGraph = graph } } label: {
                        Label(graph ? "Graph" : "Lotus", systemImage: graph ? "point.3.connected.trianglepath.dotted" : "square.grid.3x3")
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .foregroundStyle(showGraph == graph ? Color.white : Theme.ink)
                            .background(Capsule().fill(showGraph == graph ? Theme.violet : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Capsule().fill(Theme.segment))
            .padding(.trailing, 16)
            // Kole is still deciding on these two, so both are switches for now.
            Toggle("How others judge it", isOn: $showOthers)
                .toggleStyle(.switch).font(.system(size: 13)).fixedSize()
            Toggle("Urde & Greyser names", isOn: $urdeNames)
                .toggleStyle(.switch).font(.system(size: 13)).fixedSize()
                .padding(.leading, 16)
        }
    }

    // MARK: Side panel

    private var sidePanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if pending.isEmpty && unplaced.isEmpty {
                    panel {
                        SmallCaps("Waiting for you", color: Theme.violet)
                        Text("Nothing new. Finish a session in the Workshop with Reflect, and say where the book shows up in your own life.")
                            .font(.system(size: 14)).foregroundStyle(Theme.muted)
                    }
                }
                ForEach(pending) { c in pendingCard(c) }
                if !unplaced.isEmpty {
                    panel {
                        SmallCaps("Kept, not placed yet", color: Theme.violet)
                        ForEach(unplaced) { c in
                            HStack(alignment: .top) {
                                Text(c.text).font(.system(size: 14)).foregroundStyle(Theme.ink)
                                Spacer()
                                moveMenu(c, label: "Place")
                            }
                        }
                    }
                }
                panel {
                    SmallCaps("How to read the board")
                    Text("The middle is your identity matrix (Urde & Greyser), turned to \u{201C}I\u{201D}. Each of its 8 squares opens into a blossom around the edge, where your cards land. Click a blossom to open it, or drag a card to another blossom.")
                        .font(.system(size: 13)).foregroundStyle(Theme.ink)
                    Text("My core never fills itself. Drag a card onto My core, or open its blossom and choose Put in My core.")
                        .font(.system(size: 13)).foregroundStyle(Theme.ink)
                }
                panel {
                    HStack(spacing: 24) {
                        stat("\(kept.count)", "cards kept")
                        stat("\(Petal.ring.filter { !cards(in: $0).isEmpty }.count) of 8", "blossoms started")
                        stat("\(kept.filter(\.isCore).count)", "in My core")
                    }
                }
            }
        }
    }

    private func pendingCard(_ c: SelfCardRecord) -> some View {
        panel {
            SmallCaps("Waiting for you", color: Theme.violet)
            Text("\u{201C}\(c.text)\u{201D}").font(.system(size: 16)).foregroundStyle(Theme.ink)
            Text("Reflect \u{00B7} \(bookTitle(c.bookId))").font(.system(size: 12)).foregroundStyle(Theme.muted)
            if let s = c.suggested {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Agent.name) put it in \(Text(s.name(urde: urdeNames)).bold().foregroundStyle(Theme.violet))\(c.reason.isEmpty ? "." : ", \(c.reason).")")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink)
                    if let two = c.second {
                        Text("Second guess: \(two.name(urde: urdeNames))").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.violetPale))
                HStack(spacing: 8) {
                    Button("Keep it there") { move(c, s) }
                        .buttonStyle(VioletButton(filled: true))
                    moveMenu(c, label: "Move it\u{2026}")
                    Button("Let it go") { decide(c, "dismissed") }
                        .buttonStyle(VioletButton(filled: false))
                }
            } else {
                Text(thinking.contains(c.id) ? "\(Agent.name) is thinking where it fits\u{2026}" : "Pick a square for it.")
                    .font(.system(size: 13)).foregroundStyle(Theme.muted)
                HStack(spacing: 8) {
                    moveMenu(c, label: "Place it\u{2026}")
                    Button("Let it go") { decide(c, "dismissed") }
                        .buttonStyle(VioletButton(filled: false))
                }
            }
        }
    }

    private func moveMenu(_ c: SelfCardRecord, label: String) -> some View {
        Menu {
            ForEach(Petal.ring) { p in
                Button(p.name(urde: urdeNames)) { move(c, p) }
            }
        } label: {
            Text(label).font(Theme.label(13))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .foregroundStyle(Theme.ink)
                .background(Capsule().fill(Theme.segment))
        }
        .fixedSize()
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }

    private func stat(_ n: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(n).font(Theme.serif(22)).foregroundStyle(Theme.ink)
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
    }

    // MARK: Data

    private func cards(in p: Petal) -> [SelfCardRecord] { kept.filter { $0.petal == p } }

    private func bookTitle(_ id: String) -> String { id.isEmpty ? "your Mirror" : (books.first { $0.id == id }?.title ?? "a book") }

    /// Cards from before the lotus (v0.1.17) or whose guess was interrupted get a suggestion here.
    private func suggestMissing() async {
        for c in pending where c.suggested == nil && !thinking.contains(c.id) {
            thinking.insert(c.id)
            let g = await AITasks.shared.suggestPetal(for: c.text)
            c.suggestedRaw = g.first.rawValue
            c.secondRaw = g.second?.rawValue ?? ""
            c.reason = g.reason
            thinking.remove(c.id)
            try? context.save()
        }
    }

    private func move(_ c: SelfCardRecord, _ p: Petal) {
        if p == .core { setCore(c, true); return }
        let wasPending = c.statusRaw == "pending"
        let followed = c.suggested == p
        c.petalRaw = p.rawValue
        c.statusRaw = "kept"
        try? context.save()
        if wasPending {
            EventLog.append("self_card_added", detail: "\(p.rawValue) \(followed ? "(suggested)" : "(learner moved)"): \(c.text)", bookId: c.bookId, in: context)
        } else {
            EventLog.append("self_card_moved", detail: "\(p.rawValue): \(c.text)", bookId: c.bookId, in: context)
        }
    }

    private func setCore(_ c: SelfCardRecord, _ on: Bool) {
        c.isCore = on
        if c.statusRaw == "pending" {
            c.statusRaw = "kept"
            if c.petalRaw.isEmpty { c.petalRaw = c.suggestedRaw }
        }
        try? context.save()
        EventLog.append(on ? "self_card_core" : "self_card_uncore", detail: c.text, bookId: c.bookId, in: context)
    }

    private func decide(_ c: SelfCardRecord, _ status: String) {
        c.statusRaw = status
        if status == "dismissed" { c.isCore = false }
        try? context.save()
        EventLog.append(status == "kept" ? "self_card_added" : "self_card_dismissed", detail: c.text, bookId: c.bookId, in: context)
    }
}

// MARK: - The 9x9 board

private struct LotusBoard: View {
    let side: CGFloat
    let cardsIn: (Petal) -> [SelfCardRecord]
    let coreCards: [SelfCardRecord]
    let pending: [SelfCardRecord]
    let showOthers: Bool
    let urdeNames: Bool
    let open: (Petal) -> Void
    let move: (SelfCardRecord, Petal) -> Void
    let setCore: (SelfCardRecord, Bool) -> Void

    private var gap: CGFloat { 8 }
    private var block: CGFloat { (side - gap * 2) / 3 }

    var body: some View {
        VStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(0..<3, id: \.self) { c in
                        let p = Petal.grid[r][c]
                        Group {
                            if p == .core { coreBlock } else { blossom(p) }
                        }
                        .frame(width: block, height: block)
                    }
                }
            }
        }
    }

    /// The center: the identity matrix itself. My core is the one tile cards can be dropped on to promote them.
    private var coreBlock: some View {
        MiniGrid(size: block, fill: Theme.violet.opacity(0.18), outline: Theme.violet) { petal in
            if petal == .core {
                VStack(spacing: 3) {
                    Text("My core").font(.system(size: 13, weight: .semibold, design: .serif))
                    Text(coreCards.isEmpty ? "Promise + values" : "\(coreCards.count) card\(coreCards.count == 1 ? "" : "s")")
                        .font(.system(size: 9, weight: .bold))
                        .opacity(0.85)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.violet))
                .dropDestination(for: String.self) { ids, _ in
                    for c in allCards where ids.contains(c.id) { setCore(c, true) }
                    return true
                }
            } else {
                Button { open(petal) } label: {
                    VStack(spacing: 2) {
                        Text(petal.name(urde: urdeNames))
                            .font(.system(size: 11, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.violetDeep)
                            .multilineTextAlignment(.center)
                        if !urdeNames {
                            Text(petal.info.urde).font(.system(size: 8)).foregroundStyle(Theme.muted)
                        }
                    }
                    .padding(3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.violetPale))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var allCards: [SelfCardRecord] { Petal.ring.flatMap { cardsIn($0) } + pending }

    /// One outer blossom: its name in the middle, up to 8 cards around it.
    private func blossom(_ p: Petal) -> some View {
        let cards = cardsIn(p)
        let ghosts = pending.filter { $0.suggested == p }
        var slots: [AnyView] = []
        for c in cards.prefix(8) { slots.append(AnyView(PetalChip(card: c, ghost: false))) }
        for g in ghosts where slots.count < 8 { slots.append(AnyView(PetalChip(card: g, ghost: true))) }
        let extra = cards.count + ghosts.count - slots.count
        if extra > 0, !slots.isEmpty { slots[slots.count - 1] = AnyView(MoreChip(count: extra + 1)) }
        while slots.count < 8 { slots.append(AnyView(EmptyPetal())) }
        let filled = slots

        return MiniGrid(size: block, fill: Theme.segment.opacity(0.7), outline: nil) { cell in
            if cell == .core {
                VStack(spacing: 2) {
                    Text(p.name(urde: urdeNames))
                        .font(.system(size: 11, weight: .semibold, design: .serif))
                        .foregroundStyle(Theme.violetDeep)
                        .multilineTextAlignment(.center)
                    if showOthers {
                        Text(p.info.others).font(.system(size: 7.5, weight: .bold)).foregroundStyle(Theme.teal)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .padding(3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.violetPale))
            } else {
                filled[Petal.ring.firstIndex(of: cell) ?? 0]
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { open(p) }
        .dropDestination(for: String.self) { ids, _ in
            for c in allCards where ids.contains(c.id) { move(c, p) }
            return true
        }
    }
}

/// A 3x3 grid that hands each cell the `Petal` at that position (so the middle cell is `.core`).
private struct MiniGrid<Cell: View>: View {
    let size: CGFloat
    let fill: Color
    let outline: Color?
    @ViewBuilder let cell: (Petal) -> Cell

    var body: some View {
        let pad: CGFloat = 5
        let g: CGFloat = 4
        let s = (size - pad * 2 - g * 2) / 3
        VStack(spacing: g) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: g) {
                    ForEach(0..<3, id: \.self) { c in
                        cell(Petal.grid[r][c]).frame(width: s, height: s)
                    }
                }
            }
        }
        .padding(pad)
        .background(RoundedRectangle(cornerRadius: 12).fill(fill))
        .overlay {
            if let outline { RoundedRectangle(cornerRadius: 12).stroke(outline, lineWidth: 2) }
        }
    }
}

private struct PetalChip: View {
    let card: SelfCardRecord
    let ghost: Bool

    var body: some View {
        Text(card.text)
            .font(.system(size: 9, weight: ghost ? .bold : .regular))
            .foregroundStyle(ghost ? Theme.violetDeep : Theme.ink)
            .lineLimit(4)
            .padding(4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 8).fill(ghost ? Theme.violet.opacity(0.1) : Color.white))
            .overlay {
                if ghost {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.violet, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
            }
            .overlay(alignment: .topTrailing) {
                if card.isCore { Circle().fill(Theme.violet).frame(width: 6, height: 6).padding(3) }
            }
            .draggable(card.id)
    }
}

private struct MoreChip: View {
    let count: Int
    var body: some View {
        Text("+\(count)")
            .font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.violetDeep)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white))
    }
}

private struct EmptyPetal: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .strokeBorder(Theme.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
    }
}

// MARK: - One blossom, opened

private struct BlossomDetail: View {
    @Environment(\.modelContext) private var context
    let petal: Petal
    let cards: [SelfCardRecord]
    let pending: [SelfCardRecord]
    let showOthers: Bool
    let urdeNames: Bool
    let bookTitle: (String) -> String
    let onBack: () -> Void
    let move: (SelfCardRecord, Petal) -> Void
    let setCore: (SelfCardRecord, Bool) -> Void
    let decide: (SelfCardRecord, String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { onBack() } label: { Label("Whole lotus", systemImage: "chevron.left") }
                .buttonStyle(ChipStyle(selected: false, dark: false))
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                        cell.frame(height: 250)
                    }
                }
            }
        }
    }

    /// The petal's question in the middle (fifth cell), cards around it, then any overflow after.
    private var cells: [AnyView] {
        var around: [AnyView] = cards.map { AnyView(card($0, ghost: false)) } + pending.map { AnyView(card($0, ghost: true)) }
        while around.count < 8 { around.append(AnyView(RoundedRectangle(cornerRadius: 16)
            .strokeBorder(Theme.rule, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .overlay(Text("open petal").font(.system(size: 13)).foregroundStyle(Theme.muted)))) }
        around.insert(AnyView(center), at: 4)
        return around
    }

    private var center: some View {
        VStack(spacing: 6) {
            Text(petal.name(urde: urdeNames)).font(Theme.serif(22)).foregroundStyle(Theme.violetDeep)
            Text(urdeNames ? petal.info.short : "\(petal.info.urde) (Urde & Greyser)").font(.system(size: 11)).foregroundStyle(Theme.muted)
            Text(petal.info.question).font(.system(size: 13)).multilineTextAlignment(.center).foregroundStyle(Theme.ink)
            if showOthers {
                Divider()
                Text("OTHERS JUDGE IT BY: \(petal.info.others.uppercased())").font(Theme.label(10)).foregroundStyle(Theme.teal)
                    .multilineTextAlignment(.center)
                Text(petal.info.othersQuestion).font(.system(size: 12)).foregroundStyle(Theme.ink)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.violetPale))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.violet, lineWidth: 2))
    }

    private func card(_ c: SelfCardRecord, ghost: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text("\u{201C}\(c.text)\u{201D}").font(.system(size: 15, weight: ghost ? .bold : .regular))
                    .foregroundStyle(ghost ? Theme.violetDeep : Theme.ink)
                Spacer(minLength: 4)
                if c.isCore { SmallCaps("Core", color: Theme.violet) }
            }
            Text("Reflect \u{00B7} \(bookTitle(c.bookId))").font(.system(size: 11)).foregroundStyle(Theme.muted)
            if !ghost {
                FoundationTagsEditor(text: c.text, tagsRaw: Bindable(c).tagsRaw,
                                     suggestedRaw: Bindable(c).suggestedTagsRaw, compact: true) { note in
                    EventLog.append("self_card_tagged", detail: note, bookId: c.bookId, in: context)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if ghost {
                    Button("Keep") { move(c, petal) }.buttonStyle(VioletButton(filled: true))
                } else {
                    Button(c.isCore ? "Take out of core" : "Put in My core") { setCore(c, !c.isCore) }
                        .buttonStyle(VioletButton(filled: !c.isCore))
                }
                Menu {
                    ForEach(Petal.ring.filter { $0 != petal }) { p in
                        Button(p.name(urde: urdeNames)) { move(c, p) }
                    }
                } label: {
                    Text("Move").font(Theme.label(12)).padding(.horizontal, 10).padding(.vertical, 6)
                        .foregroundStyle(Theme.ink).background(Capsule().fill(Theme.segment))
                }
                .fixedSize()
                Button("Let it go") { decide(c, "dismissed") }.buttonStyle(VioletButton(filled: false))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(ghost ? Theme.violet.opacity(0.08) : Color.white))
        .overlay {
            if ghost { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.violet, style: StrokeStyle(lineWidth: 2, dash: [6, 4])) }
        }
        .draggable(c.id)
    }
}

/// Violet pill buttons for the Mirror (violet is the self's color).
struct VioletButton: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(13))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(filled ? Color.white : Theme.ink)
            .background(Capsule().fill(filled ? Theme.violet : Theme.segment))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
