import SwiftUI

struct InspectorPanel: View {
    @Bindable var ws: Workspace
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    let graph: GraphSnapshot

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let id = ws.selectedArrowId, let arrow = arrows.first(where: { $0.id == id }) {
                    ArrowInspector(ws: ws, arrow: arrow, cards: cards)
                } else if let id = ws.selectedCardId, let card = cards.first(where: { $0.id == id }) {
                    CardInspector(ws: ws, card: card, cards: cards, arrows: arrows, graph: graph)
                }
            }
            .padding(16)
        }
        .background(Color(.systemBackground))
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

struct PageCiteRow: View {
    @Binding var page: Int
    let current: Int
    let onShow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle("Page that backs it")
            HStack {
                if page > 0 {
                    Button("p. \(page)", action: onShow)
                    Button { page = 0 } label: { Image(systemName: "xmark.circle.fill") }
                        .foregroundStyle(.secondary)
                } else {
                    Text("None yet (a hunch)").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Use p. \(current)") { page = current }
                    .buttonStyle(.bordered)
            }
        }
    }
}

struct CardInspector: View {
    @Bindable var ws: Workspace
    @Bindable var card: CardRecord
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    let graph: GraphSnapshot

    private func name(_ id: String) -> String { cards.first { $0.id == id }?.text ?? "?" }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Card")
                TextField("Card", text: $card.text)
                    .textFieldStyle(.roundedBorder)
                    .font(.headline)
                TextField("Why? In your own words", text: $card.note, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...5)
            }

            PageCiteRow(page: $card.page, current: ws.currentPage) { ws.currentPage = card.page }

            Button {
                ws.connectFromId = card.id
            } label: {
                Label("Draw an arrow from here", systemImage: "arrow.up.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("Test Nova")
                Button {
                    ws.playNova(from: card.id, in: graph)
                } label: {
                    Label("Nova, play from here", systemImage: "play.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Text("What happens if this card…")
                    .font(.callout)
                HStack {
                    Button {
                        ws.simulate(from: card.id, push: .raises, in: graph)
                    } label: {
                        Label("Goes up", systemImage: "arrow.up").frame(maxWidth: .infinity)
                    }
                    Button {
                        ws.simulate(from: card.id, push: .lowers, in: graph)
                    } label: {
                        Label("Goes down", systemImage: "arrow.down").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                if !ws.canTest(graph) {
                    Text(ws.whatsMissing(graph))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(ws.isPlaying)

            arrowList("Arrows out", arrows.filter { $0.fromCardId == card.id }) { name($0.toCardId) }
            arrowList("Arrows in", arrows.filter { $0.toCardId == card.id }) { name($0.fromCardId) }

            if card.isEnd {
                Toggle("Stories end here", isOn: $card.isEnd)
            }

            Button(role: .destructive) {
                ws.deleteCard(card, arrows: arrows)
            } label: {
                Label("Delete card", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func arrowList(_ title: String, _ list: [ArrowRecord], other: @escaping (ArrowRecord) -> String) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(title)
                ForEach(list) { a in
                    Button {
                        ws.selectedArrowId = a.id
                    } label: {
                        HStack {
                            Text(a.effect.symbol).fontWeight(.heavy).foregroundStyle(a.effect.color)
                            Text(other(a))
                            Spacer()
                            Text(a.strength.label).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ArrowInspector: View {
    @Bindable var ws: Workspace
    @Bindable var arrow: ArrowRecord
    let cards: [CardRecord]

    private func name(_ id: String) -> String { cards.first { $0.id == id }?.text ?? "?" }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                SectionTitle("Arrow")
                Text("\(name(arrow.fromCardId)) → \(name(arrow.toCardId))")
                    .font(.headline)
                Text("\(name(arrow.fromCardId)) \(arrow.effect == .raises ? "raises" : "lowers") \(name(arrow.toCardId)).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Effect")
                Picker("Effect", selection: $arrow.effect) {
                    ForEach(Effect.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("How strong is the evidence?")
                Picker("Strength", selection: $arrow.strength) {
                    ForEach(Strength.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            PageCiteRow(page: $arrow.page, current: ws.currentPage) { ws.currentPage = arrow.page }

            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("How does it feel? (optional)")
                Picker("Feeling", selection: $arrow.feeling) {
                    Text("No feeling").tag(Plutchik?.none)
                    ForEach(Plutchik.allCases) { Text($0.label).tag(Optional($0)) }
                }
                .pickerStyle(.menu)
                if arrow.feeling != nil {
                    Picker("Intensity", selection: $arrow.intensity) {
                        ForEach(Intensity.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }

            Label(arrow.page > 0 ? "Backed by a page: drawn solid." : "No page yet: drawn dashed, a hunch.",
                  systemImage: arrow.page > 0 ? "checkmark.seal" : "questionmark.diamond")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(role: .destructive) {
                ws.deleteArrow(arrow)
            } label: {
                Label("Delete arrow", systemImage: "trash")
            }
        }
    }
}
