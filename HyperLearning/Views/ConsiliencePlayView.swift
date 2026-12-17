import SwiftUI
import SwiftData

/// Consilience Play in the Office: push a bridged thought from a book and watch the argument, the bridges and your
/// values move together. Lanes: Argument (Workshop), Bridges, Values (Mirror), and Story (Studio), greyed out until
/// the story layer arrives (Kole, 2026-12-17). Zu-zu asks one question at the biggest misalignment.
struct ConsiliencePlayView: View {
    @Environment(\.modelContext) private var context
    @Query private var cards: [CardRecord]
    @Query private var arrows: [ArrowRecord]
    @Query(sort: \SelfCardRecord.createdAt) private var selfCards: [SelfCardRecord]
    @Query private var links: [MirrorLinkRecord]
    @Query(sort: \BridgeRecord.createdAt) private var bridges: [BridgeRecord]
    @Query private var books: [BookRecord]

    @State private var startId = ""
    @State private var state: [String: Double] = [:]
    @State private var valueMeters: [ValueFoundation: Double] = [:]
    @State private var playing = false
    @State private var finished = false
    @State private var zuzuLine = "Pick a thought from a book that you've bridged to a belief, then press Play across the bridges."
    @State private var oneQuestion: String?
    @State private var questionContext = ""
    @State private var answer = ""
    @State private var runTask: Task<Void, Never>?
    @State private var voice = NovaVoice()
    @State private var muted = false

    private var beliefs: [SelfCardRecord] { selfCards.filter { $0.statusRaw == "kept" } }
    private var graph: GraphSnapshot {
        ConsiliencePlay.snapshot(cards: cards, arrows: arrows, beliefs: beliefs, links: links, bridges: bridges)
    }
    private var mirrorGraph: GraphSnapshot { MirrorPlay.snapshot(thoughts: beliefs, links: links) }
    private var liveBridges: [BridgeRecord] {
        let c = Set(cards.map(\.id)), b = Set(beliefs.map(\.id))
        return bridges.filter { c.contains($0.cardId) && b.contains($0.selfCardId) }
    }
    /// Book thoughts that have at least one bridge: where a play can start.
    private var starts: [CardRecord] {
        let ids = Set(liveBridges.map(\.cardId))
        return cards.filter { ids.contains($0.id) }
    }
    private var coreValues: Set<ValueFoundation> {
        Set(beliefs.filter(\.isCore).flatMap { FoundationTag.list($0.tagsRaw) }
            .filter { $0.upholds && $0.foundation.framework == .schwartz }.map(\.foundation))
    }
    private func name(_ id: String) -> String { graph.name(id) }
    private func bookTitle(_ id: String) -> String { books.first { $0.id == id }?.title ?? "a book" }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                controls
                if liveBridges.isEmpty {
                    Text("No bridges yet. Finish a Workshop session with Reflect and bridge a thought from the book to one of your beliefs. Then come back and play across them.")
                        .font(.system(size: 14)).foregroundStyle(Theme.muted)
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
                } else {
                    lanes
                }
            }
            zuzuPanel.frame(width: 380)
        }
        .onDisappear { stop() }
        .onAppear { if startId.isEmpty { startId = starts.first?.id ?? "" } }
    }

    // MARK: Controls and lanes

    private var controls: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(starts) { c in
                    Button("\(c.text) \u{00B7} \(bookTitle(c.bookId))") { startId = c.id }
                }
            } label: {
                Text(startId.isEmpty ? "Pick a bridged thought\u{2026}" : "If \u{201C}\(name(startId))\u{201D} goes up")
                    .font(Theme.label(13)).lineLimit(1)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .foregroundStyle(Theme.ink).background(Capsule().fill(Theme.segment))
            }
            .fixedSize()
            .disabled(starts.isEmpty)
            Button(playing ? "Stop" : "Play across the bridges") { if playing { stop() } else { play() } }
                .buttonStyle(VioletButton(filled: true))
            Spacer()
        }
    }

    private var lanes: some View {
        let readings = ConsiliencePlay.readings(state, bridges: liveBridges, in: graph)
        return HStack(alignment: .top, spacing: 12) {
            lane("Argument", "Workshop", Theme.teal) {
                ForEach(liveBridges.map(\.cardId).uniqued(), id: \.self) { id in
                    meterRow(name(id), state[id], color: Theme.teal)
                }
            }
            lane("Bridges", "Reflect", Theme.violetDeep) {
                ForEach(readings) { r in
                    HStack(spacing: 6) {
                        Text(r.effect == .raises ? "backs" : "challenges").font(.system(size: 11)).foregroundStyle(Theme.muted)
                        Spacer()
                        if !finished || r.aligned == nil {
                            Text(finished ? "quiet" : "\u{2014}").font(Theme.label(11)).foregroundStyle(Theme.muted)
                        } else {
                            Text(r.aligned == true ? "Aligned" : "Misaligned").font(Theme.label(11))
                                .foregroundStyle(r.aligned == true ? Color(hex: 0x167A45) : Color(hex: 0xB83A22))
                                .padding(.horizontal, 8).padding(.vertical, 2)
                                .background(Capsule().fill(r.aligned == true ? Color(hex: 0xD9F2E3) : Color(hex: 0xFDE2DC)))
                        }
                    }
                    .help("\(name(r.cardId)) \u{2192} \(name(r.beliefId))")
                    .frame(height: 34)
                }
            }
            lane("Values", "Mirror", Theme.violet) {
                ForEach(liveBridges.map(\.selfCardId).uniqued(), id: \.self) { id in
                    meterRow(name(id), state[id], color: Theme.violet)
                }
                Divider().padding(.vertical, 4)
                ForEach(MirrorPlay.circle) { v in
                    HStack(spacing: 6) {
                        Text(v.title).font(.system(size: 11.5, weight: coreValues.contains(v) ? .bold : .regular))
                            .frame(width: 90, alignment: .leading).foregroundStyle(Theme.ink)
                        ValueMeter(value: valueMeters[v] ?? 0)
                    }
                }
            }
            lane("Story", "Studio \u{00B7} coming", Theme.muted) {
                Text("Your stories will play here too, so you can see whether what you did lines up with what you argue and value.")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
            .opacity(0.45)
        }
        .animation(.easeInOut(duration: 0.6), value: state)
    }

    private func lane<Content: View>(_ title: String, _ sub: String, _ color: Color, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SmallCaps(title, color: color)
            Text(sub).font(.system(size: 11)).foregroundStyle(color)
            content()
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }

    private func meterRow(_ text: String, _ m: Double?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(text).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            ValueMeter(value: m ?? 0)
        }
        .frame(height: 34)
    }

    // MARK: Zu-zu

    private var zuzuPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                NovaFace(size: 34, speaking: playing)
                Text("\(Agent.name): consilience").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                Spacer()
                Button { muted.toggle(); if muted { voice.stop() } } label: {
                    Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                }
                .buttonStyle(.plain).foregroundStyle(Theme.tealBright)
            }
            Text(zuzuLine).font(.system(size: 13)).foregroundStyle(Theme.mutedOnDark)
                .fixedSize(horizontal: false, vertical: true)
            if let q = oneQuestion {
                Text(questionContext).font(.system(size: 13)).foregroundStyle(Theme.mutedOnDark)
                Text(q).font(Theme.serif(20)).foregroundStyle(.white)
                HStack(alignment: .top, spacing: 8) {
                    TextField("Say it in your own words", text: $answer, axis: .vertical)
                        .textFieldStyle(.plain).lineLimit(2...6).padding(10)
                        .foregroundStyle(.white)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
                    MicButton(text: $answer)
                }
                HStack(spacing: 8) {
                    Button("Save to my Mirror") { save(q) }
                        .buttonStyle(ChipStyle(selected: true, dark: true))
                        .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("I don't know yet") { oneQuestion = nil; answer = "" }
                        .buttonStyle(ChipStyle(selected: false, dark: true))
                }
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.stage))
    }

    // MARK: Play

    private func say(_ text: String) {
        zuzuLine = text
        if !muted { voice.speak(text) }
    }

    private func pause(_ line: String) async {
        try? await Task.sleep(for: .seconds(muted ? 1.1 : NovaVoice.duration(line)))
    }

    private func stop() {
        runTask?.cancel()
        runTask = nil
        voice.stop()
        playing = false
    }

    private func play() {
        let g = graph
        if g.card(startId) == nil || !starts.contains(where: { $0.id == startId }) { startId = starts.first?.id ?? "" }
        guard g.card(startId) != nil else {
            say("There's nothing to play yet: no bridges. In the Workshop, press Reflect and bridge a thought from the book to one of your beliefs. Then come back here.")
            return
        }
        stop()
        oneQuestion = nil
        finished = false
        let start = startId
        let mirror = mirrorGraph
        let bridgeList = liveBridges
        let core = coreValues
        let result = Simulator.run(start: start, push: .raises, in: g)
        playing = true
        EventLog.append("consilience_played", detail: "\(g.name(start)): \(result.beats.count - 1) beats, \(bridgeList.count) bridges",
                        bookId: cards.first { $0.id == start }?.bookId ?? "", in: context)
        runTask = Task { @MainActor in
            withAnimation { state = result.beats.first ?? [:]; valueMeters = [:] }
            let intro = "What happens across your bridges if \(g.name(start)) goes up? Watch the three lanes."
            say(intro)
            await pause(intro)
            var previous = result.beats.first ?? [:]
            for (i, s) in result.beats.enumerated().dropFirst() {
                if Task.isCancelled { return }
                withAnimation(.easeInOut(duration: 0.7)) {
                    state = s
                    valueMeters = MirrorPlay.meters(s, in: mirror)
                }
                let line = Simulator.narrate(beat: i, previous: previous, current: s, start: start, in: g)
                previous = s
                say(line)
                await pause(line)
            }
            if Task.isCancelled { return }
            playing = false
            finished = true
            let final = result.beats.last ?? [:]
            let readings = ConsiliencePlay.readings(final, bridges: bridgeList, in: g)
            let tensions = MirrorPlay.tensions(final: final, in: mirror, core: core)
            let aligned = readings.filter { $0.aligned == true }.count
            let judged = readings.filter { $0.aligned != nil }.count
            guard let m = ConsiliencePlay.biggest(readings, tensions: tensions) else {
                say("\(aligned) of \(judged) bridges line up, and your core values hold. The book's argument and your values agree on this run.")
                return
            }
            let q = ConsiliencePlay.question(for: m, start: start, in: g)
            questionContext = q.context
            var mention: [String] = []
            if case .bridge(let r) = m { mention = [g.name(r.beliefId)] }
            let worded = await AITasks.shared.draftQuestion(template: q.question, situation: q.context, mustMention: mention)
            if Task.isCancelled { return }
            oneQuestion = worded
            say("\(aligned) of \(judged) bridges line up. " + worded)
        }
    }

    /// The answer lands in the Mirror like any other reflection.
    private func save(_ q: String) {
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let bookId = cards.first { $0.id == startId }?.bookId ?? ""
        let card = SelfCardRecord(text: text, bookId: bookId, sessionId: "office-play")
        context.insert(card)
        try? context.save()
        EventLog.append("consilience_answered", detail: "play: \(q) -> \(text)", bookId: bookId, in: context)
        answer = ""
        oneQuestion = nil
        say("Thanks. Your answer is waiting in your Mirror.")
    }
}

extension Array where Element: Hashable {
    /// The elements in order, each once.
    func uniqued() -> [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}
