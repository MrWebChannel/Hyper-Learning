import SwiftUI

/// The editor on paper beside the stage: "Edit connection" for an arrow, "Edit thought" for a card (Kole: nodes are thoughts, arrows are connections).
struct InspectorPanel: View {
    @Bindable var ws: Workspace
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    let graph: GraphSnapshot

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Spacer()
                    Button {
                        ws.selectedCardId = nil
                        ws.selectedArrowId = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(Theme.muted)
                    }
                }
                if let id = ws.selectedArrowId, let arrow = arrows.first(where: { $0.id == id }) {
                    ArrowInspector(ws: ws, arrow: arrow, cards: cards)
                } else if let id = ws.selectedCardId, let card = cards.first(where: { $0.id == id }) {
                    CardInspector(ws: ws, card: card, cards: cards, arrows: arrows, graph: graph)
                }
            }
            .padding(20)
        }
        .background(Theme.paper)
    }
}

struct Question: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
    }
}

struct IdeaPill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Theme.ink)
            .lineLimit(2)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.tealPale))
    }
}

struct PageCiteRow: View {
    @Binding var page: Int
    let current: Int
    let onShow: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if page > 0 {
                Button("p. \(page)", action: onShow)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.teal)
                Button { page = 0 } label: { Image(systemName: "xmark.circle.fill") }
                    .foregroundStyle(Theme.muted)
            } else {
                Text("No page yet").font(.system(size: 15)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Button("Use p. \(current)") { page = current }
                .buttonStyle(ChipStyle(selected: false, dark: false))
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
        VStack(alignment: .leading, spacing: 18) {
            SmallCaps("Edit thought")
            HStack {
                TextField("Idea", text: $card.text)
                    .font(.system(size: 20, weight: .bold))
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.tealPale))
                MicButton(text: $card.text)
            }
            HStack(alignment: .top) {
                TextField("Why? In your own words", text: $card.note, axis: .vertical)
                    .lineLimit(2...5)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                MicButton(text: $card.note)
            }

            VStack(alignment: .leading, spacing: 8) {
                Question("Which page backs it?")
                PageCiteRow(page: $card.page, current: ws.currentPage) { ws.currentPage = card.page; ws.showPDF = true }
            }

            // Only offer what has something to point at: arrows need a second card, tests need a graph.
            if cards.count < 2 {
                Text("Add a second thought. Then you can draw a connection between them, and say how one raises or lowers the other.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
            } else {
                Button { ws.connectFromId = card.id } label: {
                    Label("Connect from here", systemImage: "arrow.up.right")
                }
                .buttonStyle(BigButtonStyle())
            }

            if ws.canTest(graph) {
            VStack(alignment: .leading, spacing: 10) {
                Question("Test \(Agent.name)")
                Button { ws.playNova(from: card.id, in: graph) } label: {
                    Label("\(Agent.name), play from here", systemImage: "play.fill")
                }
                .buttonStyle(BigButtonStyle(color: Theme.coral))
                Text("What happens if it…").font(.system(size: 14)).foregroundStyle(Theme.muted)
                HStack {
                    Button { ws.simulate(from: card.id, push: .raises, in: graph) } label: {
                        Label("Goes up", systemImage: "arrow.up").frame(maxWidth: .infinity)
                    }
                    Button { ws.simulate(from: card.id, push: .lowers, in: graph) } label: {
                        Label("Goes down", systemImage: "arrow.down").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(ChipStyle(selected: false, dark: false))
                Text(ws.simMode == .fluid ? "Fluid: plays every connection, hunches too." : "Crystal: plays only connections backed by a page.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
            .disabled(ws.isPlaying)
            } else if cards.count >= 2 {
                Text(ws.whatsMissing(graph)).font(.system(size: 13)).foregroundStyle(Theme.muted)
            }

            arrowList("Connections out", arrows.filter { $0.fromCardId == card.id }) { name($0.toCardId) }
            arrowList("Connections in", arrows.filter { $0.toCardId == card.id }) { name($0.fromCardId) }

            if card.isEnd {
                Toggle("Stories end here", isOn: $card.isEnd).tint(Theme.teal)
            }

            Button(role: .destructive) {
                ws.deleteCard(card, arrows: arrows)
            } label: {
                Label("Delete thought", systemImage: "trash")
            }
            .foregroundStyle(Theme.coral)
        }
    }

    @ViewBuilder
    private func arrowList(_ title: String, _ list: [ArrowRecord], other: @escaping (ArrowRecord) -> String) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SmallCaps(title)
                ForEach(list) { a in
                    Button { ws.selectedArrowId = a.id } label: {
                        HStack {
                            Text(a.effect.symbol).font(.system(size: 16, weight: .heavy))
                                .foregroundStyle(a.effect == .raises ? Theme.teal : Theme.coral)
                            Text(other(a)).foregroundStyle(Theme.ink)
                            Spacer()
                            Text(a.page > 0 ? "crystal" : "fluid").font(.system(size: 12)).foregroundStyle(Theme.muted)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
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
        VStack(alignment: .leading, spacing: 18) {
            SmallCaps("Edit connection")
            HStack(spacing: 8) {
                IdeaPill(text: name(arrow.fromCardId))
                Image(systemName: "arrow.right").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.ink)
                IdeaPill(text: name(arrow.toCardId))
            }

            VStack(alignment: .leading, spacing: 8) {
                Question("Does it push up or down?")
                Segmented(options: Effect.allCases, selection: $arrow.effect) { $0 == .raises ? "+ Raises" : "− Lowers" }
            }

            VStack(alignment: .leading, spacing: 8) {
                Question("How strong, by the book?")
                Segmented(options: Strength.allCases, selection: $arrow.strength) { $0.label }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "diamond.fill")
                        .foregroundStyle(arrow.page > 0 ? Color(hex: 0x9FD3E6) : Theme.rule)
                    Text(arrow.page > 0 ? "Crystal" : "Fluid")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(arrow.page > 0 ? Theme.teal : Theme.muted)
                    Text(arrow.page > 0 ? "· backed by PDF p. \(arrow.page)" : "· a hunch, no page yet")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                }
                PageCiteRow(page: $arrow.page, current: ws.currentPage) { ws.currentPage = arrow.page; ws.showPDF = true }
            }

            VStack(alignment: .leading, spacing: 10) {
                Question("How does it feel to you?")
                FeelingRing(feeling: $arrow.feeling, intensity: $arrow.intensity)
                HStack(spacing: 8) {
                    Button { arrow.feeling = nil } label: {
                        Circle().strokeBorder(Theme.rule, lineWidth: 2)
                            .overlay(Image(systemName: "slash.circle").font(.system(size: 12)).foregroundStyle(Theme.muted))
                            .frame(width: 26, height: 26)
                            .overlay(Circle().stroke(Theme.ink, lineWidth: arrow.feeling == nil ? 2 : 0).padding(-4))
                    }
                    ForEach(Plutchik.allCases) { p in
                        Button { arrow.feeling = p } label: {
                            Circle().fill(p.wheelColor)
                                .frame(width: 26, height: 26)
                                .overlay(Circle().stroke(Theme.ink, lineWidth: arrow.feeling == p ? 2 : 0).padding(-4))
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            // Values and foundations this link argues for or against (read by the Office's consilience check).
            FoundationTagsEditor(
                text: "\(name(arrow.fromCardId)) \(arrow.effect == .raises ? "raises" : "lowers") \(name(arrow.toCardId))",
                tagsRaw: $arrow.tagsRaw, suggestedRaw: $arrow.suggestedTagsRaw
            ) { note in
                if let context = ws.context {
                    EventLog.append("arrow_tagged", detail: note, bookId: arrow.bookId, in: context)
                }
            }

            Button(role: .destructive) {
                ws.deleteArrow(arrow)
            } label: {
                Label("Delete connection", systemImage: "trash")
            }
            .foregroundStyle(Theme.coral)
        }
    }
}

/// The Plutchik ring: inner ring = mild, outer = intense. Tap a ring to set it.
struct FeelingRing: View {
    @Binding var feeling: Plutchik?
    @Binding var intensity: Intensity

    var body: some View {
        let color = feeling?.wheelColor ?? Theme.rule
        HStack(spacing: 14) {
            ZStack {
                ringButton(.intense, size: 76, color: color, opacity: 0.18)
                ringButton(.basic, size: 54, color: color, opacity: 0.55)
                ringButton(.mild, size: 32, color: color, opacity: 1)
            }
            .frame(width: 80, height: 80)
            .disabled(feeling == nil)
            VStack(alignment: .leading, spacing: 4) {
                Text(feeling.map { "\($0.label) · \(intensity.label.lowercased())" } ?? "No feeling yet")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("Inner ring = mild, outer = intense. Tap a ring to set it.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
    }

    private func ringButton(_ level: Intensity, size: CGFloat, color: Color, opacity: Double) -> some View {
        Circle()
            .fill(color.opacity(opacity))
            .overlay(Circle().strokeBorder(Theme.ink, lineWidth: intensity == level && feeling != nil ? 2 : 0))
            .frame(width: size, height: size)
            .onTapGesture { intensity = level }
    }
}
