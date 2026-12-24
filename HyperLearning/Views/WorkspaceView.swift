import SwiftUI
import SwiftData

struct NewCardRequest: Identifiable {
    let id = UUID()
    let text: String
    let note: String
}

/// One book. Paper on the left (the lens question and the PDF), the graph on the right
/// (the learner's graph, with Zu-zu playing it), and the editor on the far right when something is selected.
struct WorkspaceView: View {
    let book: BookRecord
    @Environment(\.modelContext) private var context
    @Query(sort: \CardRecord.createdAt) private var allCards: [CardRecord]
    @Query(sort: \ArrowRecord.createdAt) private var allArrows: [ArrowRecord]
    @State private var ws: Workspace
    @State private var newCard: NewCardRequest?
    @State private var showLog = false
    @State private var offerReflect = false
    /// A movable board covers the graph. Saved, so the Studio can send you straight to one.
    @AppStorage("workshop.board") private var showBoard = false

    init(book: BookRecord) {
        self.book = book
        _ws = State(initialValue: Workspace(bookId: book.id))
    }

    private var cards: [CardRecord] { allCards.filter { $0.bookId == book.id } }
    private var arrows: [ArrowRecord] { allArrows.filter { $0.bookId == book.id } }
    private var graph: GraphSnapshot {
        GraphSnapshot(cards: cards.map(\.gCard), arrows: arrows.map(\.gArrow))
    }

    var body: some View {
        let cards = self.cards
        let arrows = self.arrows
        let graph = self.graph
        HStack(spacing: 0) {
            if ws.showPDF {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(book.title).font(.ui(13, weight: .bold)).foregroundStyle(Theme.muted).lineLimit(1)
                        Spacer(minLength: 8)
                        Button("Arrange a board") { showBoard = true }.buttonStyle(FillButton(color: Theme.teal))
                        CourseSwitcher()
                    }
                    LensPanel(ws: ws) { newCard = NewCardRequest(text: "", note: "") }
                    PDFPane(ws: ws) { selection in
                        let words = selection.split(separator: " ").prefix(6).joined(separator: " ")
                        newCard = NewCardRequest(text: words, note: "“\(selection.prefix(200))”")
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .padding(16)
                .frame(width: 460)
                .background(Theme.paper)
            }
            VStack(spacing: 0) {
                StageBar(ws: ws, title: book.title, graph: graph,
                         onLog: { showLog = true },
                         onBoard: { showBoard = true },
                         onAddCard: { newCard = NewCardRequest(text: "", note: "") })
                ZStack(alignment: .top) {
                    GraphCanvas(ws: ws, cards: cards, arrows: arrows)
                    if ws.step == .reflect {
                        // Reflect happens in Zu-zu's panel below the graph; say so on the stage so it's never missed.
                        HStack(spacing: 10) {
                            Image(systemName: "leaf.fill").foregroundStyle(.white)
                            Text("Reflecting. After the pause, bridge a thought from the book to what it means to you, in the panel below.")
                                .font(.ui(14, weight: .semibold)).foregroundStyle(.white)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(Theme.violet))
                        .padding(.top, 12)
                    }
                    if ws.step == .ask, let b = ws.currentBreak {
                        SkipCallout(brk: b, graph: graph) { ws.currentPage = b.page; ws.showPDF = true }
                            .padding(.horizontal, 24)
                            .padding(.top, 12)
                    }
                    if let result = ws.simResult {
                        VStack {
                            Spacer()
                            SimSummary(result: result, graph: graph)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 10)
                        }
                    }
                }
                NovaPanel(ws: ws, graph: graph, cards: cards)
            }
            .background(Theme.paper)
            if ws.selectedCardId != nil || ws.selectedArrowId != nil {
                InspectorPanel(ws: ws, cards: cards, arrows: arrows, graph: graph)
                    .frame(width: 330)
                    .transition(.move(edge: .trailing))
            }
        }
        .overlay { if showBoard { boardPage } }
        .animation(.easeInOut(duration: 0.25), value: ws.selectedCardId != nil || ws.selectedArrowId != nil)
        .sheet(item: $newCard) { req in
            NewCardSheet(lens: ws.lens, prompt: ws.prompt, currentPage: ws.currentPage,
                         text: req.text, note: req.note) { text, note, cite in
                ws.addCard(text: text, note: note, cite: cite)
            }
        }
        .sheet(isPresented: $showLog) {
            EventLogSheet(bookId: book.id)
        }
        .onAppear {
            ws.context = context
            EventLog.prime(context)
            if ws.document == nil {
                ws.document = PDFStore.document(for: book)
                ws.currentPage = max(1, book.lastPage)
                ws.openSession()          // pick up where the learner left off
                ws.refreshSlot()
            }
        }
        .onChange(of: ws.currentPage) { _, page in
            book.lastPage = page
            ws.touch()
            ws.refreshSlot()
        }
        .onChange(of: ws.answerDraft) { _, _ in ws.touch() }
        .onChange(of: fingerprint(cards, arrows)) { _, _ in ws.touch() }
        .task {
            // Kole: Reflect is the learner's button, but after 60 s of idle the app offers it once.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if newCard == nil && !showLog && !showBoard && !offerReflect && ws.shouldOfferReflect() {
                    ws.idleOffered = true
                    offerReflect = true
                }
            }
        }
        .alert("Ready to reflect?", isPresented: $offerReflect) {
            Button("Reflect now") { ws.pressReflect() }
            Button("Snooze 30 minutes") { ws.snoozeReflectOffer(minutes: 30) }
            Button("Don't ask again this session") { ws.snoozeReflectOffer(minutes: nil) }
            Button("Keep going", role: .cancel) { ws.touch() }
        } message: {
            Text("You've been quiet for a minute. Want to pause and reflect on this session? Snooze it if you're reading or thinking.")
        }
        .alert("Voice input", isPresented: Binding(get: { VoiceInput.shared.errorText != nil },
                                                   set: { if !$0 { VoiceInput.shared.errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(VoiceInput.shared.errorText ?? "")
        }
        .onDisappear {
            ws.stopRun()
            ws.persist()
        }
    }

    /// Covers the graph, so the graph keeps its place underneath.
    private var boardPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoomHeader(room: .workshop, title: Room.workshop.boardQuestion) {
                BackLink(text: "Back to your graph") { showBoard = false }
            }
            BoardsView(room: .workshop, bookId: book.id)
        }
        .padding(.horizontal, 28).padding(.top, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(MockupScale())
        .background(Theme.paper)
    }

    /// Changes whenever the learner edits a card or an arrow, so editing counts as activity.
    private func fingerprint(_ cards: [CardRecord], _ arrows: [ArrowRecord]) -> String {
        cards.map { "\($0.text)\($0.page)\($0.isEnd)" }.joined() + "|" +
        arrows.map { "\($0.effectRaw)\($0.strengthRaw)\($0.feelingRaw)\($0.intensityRaw)\($0.page)" }.joined()
    }
}

// MARK: - Stage bar (above the graph)

struct StageBar: View {
    @Bindable var ws: Workspace
    let title: String
    let graph: GraphSnapshot
    var onLog: () -> Void
    var onBoard: () -> Void
    var onAddCard: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button { ws.showPDF.toggle() } label: {
                Image(systemName: ws.showPDF ? "sidebar.left" : "doc.text")
            }
            .buttonStyle(ChipStyle(selected: false))
            if !ws.showPDF {
                Text(title).font(Theme.label(14)).foregroundStyle(Theme.teal).lineLimit(1)
                Button("Arrange a board", action: onBoard).buttonStyle(ChipStyle(selected: false))
            }
            Spacer(minLength: 8)
            Button("Fluid: what if I flip it?") { ws.simMode = .fluid }
                .buttonStyle(ChipStyle(selected: ws.simMode == .fluid))
            Button("Crystal: does it hold?") { ws.simMode = .crystal }
                .buttonStyle(ChipStyle(selected: ws.simMode == .crystal))
            Spacer(minLength: 8)
            Button(action: onAddCard) { Label("Thought", systemImage: "plus") }
                .buttonStyle(ChipStyle(selected: true))
            Button { ws.pressReflect() } label: { Label("Reflect", systemImage: "leaf") }
                .buttonStyle(ChipStyle(selected: false))
                .opacity(ws.canReflect ? 1 : 0.5)
            Button(action: onLog) { Image(systemName: "list.bullet.rectangle") }
                .buttonStyle(ChipStyle(selected: false))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Lens panel (Kole's Empathic Sense Making questions)

struct LensPanel: View {
    @Bindable var ws: Workspace
    var onAddCard: () -> Void
    @State private var showMap = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Array(ws.framework.steps.enumerated()), id: \.element.id) { i, lens in
                    let on = i == ws.lensIndex
                    Button { ws.selectLens(i) } label: {
                        HStack(spacing: 6) {
                            Text("\(lens.number)")
                                .font(Theme.label(13))
                                .foregroundStyle(on ? Color.white : Color(hex: 0x0F3B3A))
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(on ? Theme.teal : Theme.tealPale))
                            if on {
                                Text(lens.title).font(Theme.label(13)).foregroundStyle(.white).lineLimit(1)
                            }
                        }
                        .padding(.leading, 3)
                        .padding(.trailing, on ? 12 : 3)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(on ? Theme.ink : Color.white))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                Button { showMap.toggle() } label: {
                    Image(systemName: "square.grid.2x2").foregroundStyle(Theme.teal)
                }
                .popover(isPresented: $showMap) {
                    LensMap(ws: ws).padding(16)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SmallCaps("#\(ws.lens.number) \(ws.lens.title) · \(ws.lens.thinker)", color: Theme.teal)
                if let intro = ws.lens.intro {
                    Text(intro).font(.ui(14)).foregroundStyle(Theme.muted)
                }
                HStack(alignment: .top, spacing: 8) {
                    Text(ws.prompt)
                        .font(Theme.serif(21))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .animation(.easeInOut(duration: 0.25), value: ws.prompt)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { ws.readQuestionAloud() } label: {
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(Theme.teal)
                    }
                    .buttonStyle(.plain)
                    .help("Hear the question")
                }
                if let line = ws.pageLine {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("On this page").font(Theme.label(11)).foregroundStyle(Theme.violet)
                        Text(line)
                            .font(.ui(15))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .transition(.opacity)
                }
                slotNote
                HStack {
                    Button("Next question") { ws.nextPrompt() }
                        .buttonStyle(ChipStyle(selected: false))
                    Spacer()
                    Button(action: onAddCard) { Label("Add a thought", systemImage: "plus") }
                        .buttonStyle(ChipStyle(selected: true))
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
        }
    }

    @ViewBuilder
    private var slotNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let q = ws.pageQuote {
                Button { ws.currentPage = ws.quotePage } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Rectangle().fill(Theme.teal).frame(width: 3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("From p. \(ws.quotePage)").font(Theme.label(11)).foregroundStyle(Theme.teal)
                            Text("“\(q)”")
                                .font(.ui(14).italic())
                                .foregroundStyle(Theme.ink.opacity(0.8))
                                .multilineTextAlignment(.leading)
                                .lineLimit(4)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(statusText, systemImage: statusIcon)
                    .font(.ui(12))
                    .foregroundStyle(statusColor)
                if case .failed = ws.slotStatus {
                    Button("Try again") { ws.retrySlot() }
                        .font(.ui(12, weight: .bold))
                        .foregroundStyle(Theme.teal)
                }
            }
        }
    }

    private var statusText: String {
        switch ws.slotStatus {
        case .idle: return "Open a page to tie the question to the PDF."
        case .filling: return "Reading p. \(ws.currentPage) for an example…"
        case .filled: return "The example is from p. \(ws.slotPage), checked by on-device AI. Answer from the text."
        case .rewritten: return "The example is the sentence from p. \(ws.slotPage), told about the author. Answer from the text."
        case .quoteOnly: return "The quote above is from p. \(ws.quotePage). Answer from the text."
        case .modelOff: return "Apple Intelligence is off. The quote above is picked from the page without AI."
        case .nothingFits: return "Nothing on p. \(ws.currentPage) fits this question yet. Turn the page, or answer from what you've read."
        case .noSentences: return "p. \(ws.currentPage) has no text to tie the question to (a title or reference page). Turn the page."
        case .waiting: return "Your question as written while \(Agent.name) is being tested."
        case .failed(let why): return "No example this time because \(why). The quote above is from the page."
        }
    }

    private var statusIcon: String {
        switch ws.slotStatus {
        case .filled, .rewritten: return "checkmark.circle.fill"
        case .filling: return "ellipsis.circle"
        case .modelOff, .failed: return "exclamationmark.circle"
        case .nothingFits, .noSentences: return "book.closed"
        default: return "doc.text.magnifyingglass"
        }
    }

    private var statusColor: Color {
        switch ws.slotStatus {
        case .filled, .rewritten: return Theme.teal
        case .modelOff: return Theme.coral
        default: return Theme.muted
        }
    }
}

/// Kole's lens map: Internal ↔ External across, Individual (bottom) ↔ Collective (top), Snowden in the centre.
struct LensMap: View {
    @Bindable var ws: Workspace

    var body: some View {
        let w: CGFloat = 300, h: CGFloat = 200
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(Color.white)
            RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: 0x4A6FA5), lineWidth: 1.5)
            Path { p in
                p.move(to: CGPoint(x: w / 2, y: 18)); p.addLine(to: CGPoint(x: w / 2, y: h - 18))
                p.move(to: CGPoint(x: 10, y: h / 2)); p.addLine(to: CGPoint(x: w - 10, y: h / 2))
            }
            .stroke(Theme.muted.opacity(0.5), lineWidth: 1)
            axis("Collective").position(x: w / 2, y: 10)
            axis("Individual").position(x: w / 2, y: h - 10)
            axis("Internal").position(x: 32, y: h / 2 - 10)
            axis("External").position(x: w - 32, y: h / 2 - 10)
            ForEach(Array(ws.framework.steps.enumerated()), id: \.element.id) { i, lens in
                Button { ws.selectLens(i) } label: {
                    VStack(spacing: 1) {
                        Text(lastName(lens.thinker)).font(.ui(14, weight: .bold))
                        Text(lens.focus).font(.ui(11)).italic()
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 6).fill(i == ws.lensIndex ? Theme.tealPale : Color.white))
                }
                .buttonStyle(.plain)
                .position(spot(lens.quadrant, w: w, h: h))
            }
        }
        .frame(width: w, height: h)
    }

    private func axis(_ s: String) -> some View {
        Text(s).font(.ui(11, weight: .semibold)).foregroundStyle(Color(hex: 0x3B82C4))
    }

    private func lastName(_ s: String) -> String {
        let first = s.components(separatedBy: ",").first ?? s
        return first.split(separator: " ").last.map(String.init) ?? first
    }

    private func spot(_ q: LensQuadrant, w: CGFloat, h: CGFloat) -> CGPoint {
        switch q {
        case .internalCollective: return CGPoint(x: w * 0.26, y: h * 0.28)
        case .externalCollective: return CGPoint(x: w * 0.74, y: h * 0.28)
        case .internalIndividual: return CGPoint(x: w * 0.26, y: h * 0.74)
        case .externalIndividual: return CGPoint(x: w * 0.74, y: h * 0.74)
        case .center: return CGPoint(x: w * 0.5, y: h * 0.5 + 14)
        }
    }
}

// MARK: - Skip callout and simulation summary (on the stage)

struct SkipCallout: View {
    let brk: Break
    let graph: GraphSnapshot
    var onShowPage: () -> Void

    private var detail: String {
        switch brk.kind {
        case .deadEnd:
            let name = graph.name(brk.cardIds.first ?? "")
            return "Your graph has no connection out of \(name)." + (brk.page > 0 ? " The PDF may cover it on p. \(brk.page)." : "")
        case .bookDisagrees:
            return "You said page \(brk.page) disagrees with what your graph predicted."
        case .feelingGap:
            return "This connection's feeling and its evidence are far apart."
        case .missingBridge:
            return "Nothing in this graph connects to what you value yet."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let lens = Framework.empathicSenseMaking.steps.first(where: { $0.id == brk.lensId }) {
                SmallCaps("Lens \(lens.number) · \(lens.title)", color: Theme.coralInk)
            }
            Text("Skip: \(brk.question)")
                .font(.ui(16, weight: .bold))
                .foregroundStyle(Theme.coralInk)
            HStack {
                Text(detail).font(.ui(14)).foregroundStyle(Theme.muted)
                if brk.page > 0 {
                    Button("Show p. \(brk.page)", action: onShowPage)
                        .font(.ui(14, weight: .bold))
                        .foregroundStyle(Theme.coralInk)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: 620, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.coralPale))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.coral.opacity(0.6), lineWidth: 1))
    }
}

/// After Play: the level line of the card that moved most, and how the run ended.
struct SimSummary: View {
    let result: SimResult
    let graph: GraphSnapshot

    private var focusId: String {
        let movers = result.movers(in: graph)
        return movers.count > 1 ? movers[1] : result.start
    }

    var body: some View {
        let values = result.beats.map { $0[focusId] ?? 0 }
        VStack(alignment: .leading, spacing: 6) {
            Text("\(graph.name(focusId)) level")
                .font(.ui(13))
                .foregroundStyle(Theme.muted)
            Canvas { gc, size in
                guard values.count > 1 else { return }
                var p = Path()
                for (i, v) in values.enumerated() {
                    let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
                    let y = size.height * (1 - CGFloat((v + 1) / 2))
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
                gc.stroke(p, with: .color(Theme.coral), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 50)
            HStack {
                Text("loop 1")
                Spacer()
                Text("loop \(max(1, values.count - 1))")
            }
            .font(.ui(12))
            .foregroundStyle(Theme.muted)
            HStack {
                legend("Settles", on: { if case .settles = result.ending { return true }; return false }())
                Spacer()
                legend("Oscillates", on: result.ending == .swings)
                Spacer()
                legend("Runs away", on: { if case .runsAway = result.ending { return true }; return false }())
            }
        }
        .padding(14)
        .frame(maxWidth: 520)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.rule, lineWidth: 1))
    }

    private func legend(_ s: String, on: Bool) -> some View {
        Text("● \(s)")
            .font(.ui(13, weight: on ? .bold : .regular))
            .foregroundStyle(on ? Theme.coralInk : Theme.muted)
    }
}

// MARK: - PDF pane

struct PDFPane: View {
    @Bindable var ws: Workspace
    var onCardFromSelection: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let doc = ws.document {
                PDFKitView(document: doc, controller: ws.pdfController, currentPage: $ws.currentPage)
            } else {
                ContentUnavailableView("PDF not found", systemImage: "doc.questionmark",
                                       description: Text("Remove this book and import the PDF again."))
            }
            if let hit = ws.pageCheck?.hit, !hit.snippet.isEmpty {
                Text(hit.snippet)
                    .font(.footnote)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.gold.opacity(0.18))
            }
            HStack(spacing: 12) {
                Button { ws.currentPage = max(1, ws.currentPage - 1) } label: {
                    Image(systemName: "chevron.left")
                }
                Text("p. \(ws.currentPage) of \(ws.document?.pageCount ?? 0)")
                    .monospacedDigit()
                    .font(.ui(14, weight: .semibold))
                Button { ws.currentPage = min(ws.document?.pageCount ?? 1, ws.currentPage + 1) } label: {
                    Image(systemName: "chevron.right")
                }
                Spacer()
                Button {
                    if let s = ws.pdfController.selectionText { onCardFromSelection(s) }
                } label: {
                    Label("Thought from selection", systemImage: "text.badge.plus")
                }
                .font(.ui(14, weight: .semibold))
            }
            .foregroundStyle(Theme.teal)
            .padding(10)
            .background(Color.white)
        }
    }
}

// MARK: - New card

struct NewCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let lens: FrameworkStep
    let prompt: String
    let currentPage: Int
    @State private var text: String
    @State private var note: String
    @State private var cite = true
    var onSave: (String, String, Bool) -> Void

    init(lens: FrameworkStep, prompt: String, currentPage: Int, text: String, note: String,
         onSave: @escaping (String, String, Bool) -> Void) {
        self.lens = lens
        self.prompt = prompt
        self.currentPage = currentPage
        _text = State(initialValue: text)
        _note = State(initialValue: note)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(prompt)
                } header: {
                    Text("#\(lens.number) \(lens.title) (\(lens.thinker))")
                }
                Section {
                    HStack {
                        TextField("e.g. Empathy is a muscle", text: $text)
                        MicButton(text: $text)
                    }
                } header: {
                    Text("Thought: one belief or idea, in your own words")
                }
                Section("Why? Your note or a quote (optional)") {
                    HStack(alignment: .top) {
                        TextField("Note", text: $note, axis: .vertical)
                            .lineLimit(2...5)
                        MicButton(text: $note)
                    }
                }
                Section {
                    Toggle("Cite page \(currentPage)", isOn: $cite)
                }
            }
            .navigationTitle("New thought")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onSave(text, note, cite)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Event log

struct EventLogSheet: View {
    let bookId: String
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \EventRecord.seq, order: .reverse) private var events: [EventRecord]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let broken = EventLog.verify(events) {
                        Label("Chain broken at event \(broken)", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    } else {
                        Label("Hash chain intact (\(events.count) events)", systemImage: "checkmark.seal")
                            .foregroundStyle(.green)
                    }
                }
                Section("This book") {
                    ForEach(events.filter { $0.bookId == bookId }) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(e.seq). \(e.type)").font(.callout.monospaced())
                            if !e.detail.isEmpty {
                                Text(e.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Event log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
