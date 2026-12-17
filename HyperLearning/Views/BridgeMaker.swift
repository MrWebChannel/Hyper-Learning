import SwiftUI
import SwiftData

/// Reflect's bridge maker (Kole, 2026-12-17: Reflect is its own step, and it's where bridges are made).
/// A bridge joins a thought from this book's comprehension graph to a belief in the Mirror's meaning graph,
/// starting from either side. Once both ends are picked, Zu-zu asks "Where have you felt that?" and the answer
/// stays on the bridge: the human part of the link that is easy to tell and hard to fake.
struct BridgeMaker: View {
    @Bindable var ws: Workspace
    /// This book's Workshop thoughts.
    let cards: [CardRecord]
    @Query(sort: \SelfCardRecord.createdAt) private var selfCards: [SelfCardRecord]
    @Query(sort: \BridgeRecord.createdAt) private var bridges: [BridgeRecord]

    @State private var fromBelief = false
    @State private var cardId = ""
    @State private var beliefId = ""
    @State private var newBelief = ""
    @State private var writingNew = false
    @State private var effect: Effect = .raises
    @State private var feeling: Plutchik?
    @State private var whereFelt = ""
    @State private var asked = false

    private var beliefs: [SelfCardRecord] { selfCards.filter { $0.statusRaw == "kept" } }
    private var thisSession: [BridgeRecord] {
        let sid = ws.session?.id ?? "-"
        return bridges.filter { $0.sessionId == sid }
    }
    private var card: CardRecord? { cards.first { $0.id == cardId } }
    private var belief: SelfCardRecord? { beliefs.first { $0.id == beliefId } }
    private var beliefText: String { writingNew ? newBelief.trimmingCharacters(in: .whitespacesAndNewlines) : (belief?.text ?? "") }
    private var ready: Bool { card != nil && !beliefText.isEmpty }

    /// Shared words first: a simple, explainable ordering, never a hidden match.
    private func overlap(_ a: String, _ b: String) -> Int {
        Set(PageFinder.keywords([a])).intersection(PageFinder.keywords([b])).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SmallCaps("Make a bridge: the book \u{21C4} you", color: Color(hex: 0xC9BBFF))
                Spacer()
                if !thisSession.isEmpty {
                    Text("\(thisSession.count) bridge\(thisSession.count == 1 ? "" : "s") this session")
                        .font(.system(size: 12)).foregroundStyle(Theme.mutedOnDark)
                }
            }
            HStack(spacing: 8) {
                Button("Start from a thought") { fromBelief = false; reset() }
                    .buttonStyle(ChipStyle(selected: !fromBelief))
                Button("Start from a belief") { fromBelief = true; reset() }
                    .buttonStyle(ChipStyle(selected: fromBelief))
            }
            HStack(spacing: 8) {
                if fromBelief {
                    beliefPicker
                    Image(systemName: "arrow.left.arrow.right").foregroundStyle(Theme.mutedOnDark)
                    thoughtPicker
                    if !beliefText.isEmpty {
                        Button("Find the page") { ws.findPage(for: beliefText) }
                            .buttonStyle(ChipStyle(selected: false))
                    }
                } else {
                    thoughtPicker
                    Image(systemName: "arrow.left.arrow.right").foregroundStyle(Theme.mutedOnDark)
                    beliefPicker
                }
            }
            if writingNew {
                DarkField(placeholder: "Your belief, in your own words", text: $newBelief) {}
            }
            if ready {
                HStack(spacing: 8) {
                    Text("The book's thought").font(.system(size: 13)).foregroundStyle(Theme.mutedOnDark)
                    Button("backs my belief") { effect = .raises }.buttonStyle(ChipStyle(selected: effect == .raises))
                    Button("challenges it") { effect = .lowers }.buttonStyle(ChipStyle(selected: effect == .lowers))
                }
                HStack(alignment: .top, spacing: 10) {
                    NovaFace(size: 30)
                    Text(Workspace.whereFeltQuestion).font(Theme.serif(18)).foregroundStyle(.white)
                }
                HStack(spacing: 10) {
                    DarkField(placeholder: "A time, a place, a person: where it showed up for you", text: $whereFelt) {}
                    MicButton(text: $whereFelt)
                }
                HStack(spacing: 6) {
                    Text("It felt like").font(.system(size: 13)).foregroundStyle(Theme.mutedOnDark)
                    ForEach(Plutchik.allCases) { p in
                        Button { feeling = feeling == p ? nil : p } label: {
                            Circle().fill(p.wheelColor).frame(width: 20, height: 20)
                                .overlay(Circle().stroke(Color.white, lineWidth: feeling == p ? 2 : 0).padding(-3))
                        }
                        .buttonStyle(.plain)
                        .help(p.label)
                    }
                }
                HStack(spacing: 8) {
                    Button("Build the bridge") { build() }
                        .buttonStyle(ChipStyle(selected: true))
                        .disabled(whereFelt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("I can't place it yet") { whereFelt = ""; build() }
                        .buttonStyle(ChipStyle(selected: false))
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.violet.opacity(0.14)))
        .onChange(of: ready) { _, isReady in
            // Zu-zu asks once both ends are picked (fixed words: Reflect asks the AI for nothing).
            if isReady && !asked { asked = true; ws.say(Workspace.whereFeltQuestion) }
        }
    }

    private var thoughtPicker: some View {
        let sorted = fromBelief && !beliefText.isEmpty
            ? cards.sorted { overlap($0.text, beliefText) > overlap($1.text, beliefText) }
            : cards.sorted { $0.createdAt > $1.createdAt }
        return Menu {
            if cards.isEmpty { Text("No thoughts in this book yet") }
            ForEach(sorted) { c in
                Button(c.page > 0 ? "\(c.text) (p.\(c.page))" : c.text) { cardId = c.id }
            }
        } label: {
            pill(card?.text ?? "A thought from the book\u{2026}", color: Theme.tealBright)
        }
        .fixedSize()
    }

    private var beliefPicker: some View {
        let anchor = card?.text ?? ""
        let sorted = !fromBelief && !anchor.isEmpty
            ? beliefs.sorted { overlap($0.text, anchor) > overlap($1.text, anchor) }
            : beliefs.sorted { $0.createdAt > $1.createdAt }
        return Menu {
            Button("A new belief\u{2026}") { writingNew = true; beliefId = "" }
            ForEach(sorted) { b in
                Button(b.text) { beliefId = b.id; writingNew = false }
            }
        } label: {
            pill(writingNew ? "A new belief" : (belief?.text ?? "A belief of yours\u{2026}"), color: Color(hex: 0xC9BBFF))
        }
        .fixedSize()
    }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text).font(Theme.label(13)).lineLimit(1)
            .frame(maxWidth: 220)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(color)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(color.opacity(0.5), lineWidth: 1))
    }

    private func build() {
        guard let card else { return }
        ws.makeBridge(cardId: card.id, selfCardId: writingNew ? nil : belief?.id, newBelief: newBelief,
                      effect: effect, feeling: feeling, whereFelt: whereFelt,
                      startedFrom: fromBelief ? "belief" : "thought")
        reset()
    }

    private func reset() {
        cardId = ""
        beliefId = ""
        newBelief = ""
        writingNew = false
        effect = .raises
        feeling = nil
        whereFelt = ""
        asked = false
    }
}
