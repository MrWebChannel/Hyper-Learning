import SwiftUI
import SwiftData

struct NewCardRequest: Identifiable {
    let id = UUID()
    let text: String
    let note: String
}

/// One book: the PDF beside the learner's graph, the lens prompts on top, Nova underneath.
struct WorkspaceView: View {
    let book: BookRecord
    @Environment(\.modelContext) private var context
    @Query(sort: \CardRecord.createdAt) private var allCards: [CardRecord]
    @Query(sort: \ArrowRecord.createdAt) private var allArrows: [ArrowRecord]
    @State private var ws: Workspace
    @State private var newCard: NewCardRequest?
    @State private var showLog = false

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
        VStack(spacing: 0) {
            LensBar(ws: ws) { newCard = NewCardRequest(text: "", note: "") }
            Divider()
            HStack(spacing: 0) {
                if ws.showPDF {
                    PDFPane(ws: ws) { selection in
                        let words = selection.split(separator: " ").prefix(6).joined(separator: " ")
                        newCard = NewCardRequest(text: words, note: "“\(selection.prefix(200))”")
                    }
                    .frame(width: 430)
                    Divider()
                }
                VStack(spacing: 0) {
                    GraphCanvas(ws: ws, cards: cards, arrows: arrows)
                    Divider()
                    NovaPanel(ws: ws, graph: graph, cards: cards)
                }
                if ws.selectedCardId != nil || ws.selectedArrowId != nil {
                    Divider()
                    InspectorPanel(ws: ws, cards: cards, arrows: arrows, graph: graph)
                        .frame(width: 300)
                }
            }
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { ws.showPDF.toggle() } label: {
                    Label(ws.showPDF ? "Hide PDF" : "Show PDF", systemImage: "sidebar.left")
                }
                Button { showLog = true } label: {
                    Label("Event log", systemImage: "list.bullet.rectangle")
                }
            }
        }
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
                ws.refreshSlot()
            }
        }
        .onChange(of: ws.currentPage) { _, page in
            book.lastPage = page
            ws.refreshSlot()
        }
        .alert("Voice input", isPresented: Binding(get: { VoiceInput.shared.errorText != nil },
                                                   set: { if !$0 { VoiceInput.shared.errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(VoiceInput.shared.errorText ?? "")
        }
        .onDisappear { ws.stopPlaying() }
    }
}

// MARK: - Lens bar (the five-lens framework's prompts)

struct LensBar: View {
    @Bindable var ws: Workspace
    var onAddCard: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            LensMap(ws: ws)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(Array(ws.framework.steps.enumerated()), id: \.element.id) { i, lens in
                        Button { ws.selectLens(i) } label: {
                            VStack(spacing: 1) {
                                Text("#\(lens.number) \(lens.title)").font(.footnote.weight(.semibold))
                                Text(lens.thinker).font(.caption2).foregroundStyle(.secondary)
                            }
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(i == ws.lensIndex ? lens.color.opacity(0.28) : Color(.tertiarySystemFill)))
                            .overlay(Capsule().strokeBorder(i == ws.lensIndex ? lens.color : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "questionmark.bubble.fill")
                        .foregroundStyle(ws.lens.color)
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 3) {
                        if let intro = ws.lens.intro {
                            Text(intro).font(.callout).foregroundStyle(.secondary)
                        }
                        Text(ws.prompt)
                            .font(.body.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                        slotNote
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Next question") { ws.nextPrompt() }
                        .buttonStyle(.bordered)
                    Button(action: onAddCard) {
                        Label("Card", systemImage: "plus.rectangle.on.rectangle")
                    }
                    .buttonStyle(.borderedProminent)
                }
                HStack {
                    Spacer()
                    StepIndicator(step: ws.step)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var slotNote: some View {
        if ws.slotPhrase != nil {
            Button {
                ws.currentPage = ws.slotPage
            } label: {
                Label("“\(ws.slotPhrase ?? "")” is from p. \(ws.slotPage)", systemImage: "doc.text.magnifyingglass")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(ws.lens.color)
        } else if ws.slotLoading {
            Label("Looking at this page…", systemImage: "ellipsis")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// Kole's lens map: Internal ↔ External across, Individual (bottom) ↔ Collective (top), Snowden in the centre.
struct LensMap: View {
    @Bindable var ws: Workspace

    var body: some View {
        let w: CGFloat = 190, h: CGFloat = 112
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color(.secondarySystemBackground))
            RoundedRectangle(cornerRadius: 8).strokeBorder(Color.blue.opacity(0.5), lineWidth: 1)
            Path { p in
                p.move(to: CGPoint(x: w / 2, y: 12)); p.addLine(to: CGPoint(x: w / 2, y: h - 12))
                p.move(to: CGPoint(x: 8, y: h / 2)); p.addLine(to: CGPoint(x: w - 8, y: h / 2))
            }
            .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
            axis("Collective").position(x: w / 2, y: 7)
            axis("Individual").position(x: w / 2, y: h - 7)
            axis("Internal").position(x: 24, y: h / 2 - 7)
            axis("External").position(x: w - 24, y: h / 2 - 7)
            ForEach(Array(ws.framework.steps.enumerated()), id: \.element.id) { i, lens in
                Button { ws.selectLens(i) } label: {
                    VStack(spacing: 0) {
                        Text(lastName(lens.thinker)).font(.caption2.weight(.bold))
                        Text(lens.focus).font(.system(size: 8)).italic()
                    }
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4)
                        .fill(i == ws.lensIndex ? lens.color.opacity(0.35) : Color(.secondarySystemBackground)))
                }
                .buttonStyle(.plain)
                .position(spot(lens.quadrant, w: w, h: h))
            }
        }
        .frame(width: w, height: h)
    }

    private func axis(_ s: String) -> some View {
        Text(s).font(.system(size: 8, weight: .semibold)).foregroundStyle(.blue)
    }

    private func lastName(_ s: String) -> String {
        let first = s.components(separatedBy: ",").first ?? s
        return first.split(separator: " ").last.map(String.init) ?? first
    }

    private func spot(_ q: LensQuadrant, w: CGFloat, h: CGFloat) -> CGPoint {
        switch q {
        case .internalCollective: return CGPoint(x: w * 0.25, y: h * 0.27)
        case .externalCollective: return CGPoint(x: w * 0.75, y: h * 0.27)
        case .internalIndividual: return CGPoint(x: w * 0.25, y: h * 0.75)
        case .externalIndividual: return CGPoint(x: w * 0.75, y: h * 0.75)
        case .center: return CGPoint(x: w * 0.5, y: h * 0.5 + 9)
        }
    }
}

struct StepIndicator: View {
    let step: SessionStep

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SessionStep.allCases) { s in
                Text(s.title)
                    .font(.caption2.weight(s == step ? .bold : .regular))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(s == step ? Color.accentColor.opacity(0.25) : Color.clear))
                    .foregroundStyle(s == step ? Color.primary : Color.secondary)
            }
        }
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
                    .background(Color.yellow.opacity(0.18))
            }
            HStack(spacing: 12) {
                Button { ws.currentPage = max(1, ws.currentPage - 1) } label: {
                    Image(systemName: "chevron.left")
                }
                Text("Page \(ws.currentPage) of \(ws.document?.pageCount ?? 0)")
                    .monospacedDigit()
                    .font(.callout)
                Button { ws.currentPage = min(ws.document?.pageCount ?? 1, ws.currentPage + 1) } label: {
                    Image(systemName: "chevron.right")
                }
                Spacer()
                Button {
                    if let s = ws.pdfController.selectionText { onCardFromSelection(s) }
                } label: {
                    Label("Card from selection", systemImage: "text.badge.plus")
                }
                .font(.callout)
            }
            .padding(10)
            .background(.bar)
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
                    Text("Card: one idea, 1 to 6 words, in your own words")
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
            .navigationTitle("New card")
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
