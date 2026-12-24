import SwiftUI
import SwiftData

/// The meaning graph behind the lotus ("what does it mean to me?"; Kole, 2026-12-16/17).
/// Thoughts are the learner's beliefs (the same thoughts the lotus sorts), connections carry a Schwartz value and a
/// feeling. Kole's original Empathic Sense Making questions, word for word, are the prompts. One Mirror across all books.
/// Play runs the graph and fills the ten Schwartz meters: do my values hold together?
struct MirrorGraphView: View {
    @Environment(\.modelContext) private var context
    /// Kept thoughts, from the lotus.
    let thoughts: [SelfCardRecord]
    @Query(sort: \MirrorLinkRecord.createdAt) private var allLinks: [MirrorLinkRecord]
    @Query(sort: \BridgeRecord.createdAt) private var bridges: [BridgeRecord]
    @Query private var cards: [CardRecord]
    @Query private var books: [BookRecord]
    @AppStorage("lotus.urdeNames") private var urdeNames = false

    @State private var lensIndex = 0
    @State private var promptIndex = 0
    @State private var draft = ""
    @State private var selectedId: String?
    @State private var selectedLinkId: String?
    @State private var connectFromId: String?
    @State private var drag: [String: CGSize] = [:]
    @State private var canvasSize = CGSize(width: 600, height: 480)

    // Play
    @State private var meters: [String: Double] = [:]
    @State private var valueMeters: [ValueFoundation: Double] = [:]
    @State private var playing = false
    @State private var activeId: String?
    @State private var zuzuLine = "This is the graph behind your lotus: what the book means to you. Answer a question, add a belief, connect beliefs, and give each connection a value and a feeling. Then press Play on a belief."
    @State private var oneQuestion: String?
    @State private var questionContext = ""
    @State private var answer = ""
    @State private var runTask: Task<Void, Never>?
    @State private var voice = NovaVoice()
    @State private var muted = false

    private let framework = Framework.mirrorSenseMaking
    private var lens: FrameworkStep { framework.steps[lensIndex] }
    private var prompt: String { lens.prompts[min(promptIndex, lens.prompts.count - 1)].text }

    private var ids: Set<String> { Set(thoughts.map(\.id)) }
    private var links: [MirrorLinkRecord] { allLinks.filter { ids.contains($0.fromId) && ids.contains($0.toId) } }
    private var graph: GraphSnapshot { MirrorPlay.snapshot(thoughts: thoughts, links: links) }
    private var coreValues: Set<ValueFoundation> {
        Set(thoughts.filter(\.isCore).flatMap { FoundationTag.list($0.tagsRaw) }
            .filter { $0.upholds && $0.foundation.framework == .schwartz }.map(\.foundation))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    lensPanel
                    zuzuPanel
                    valuePanel
                }
            }
            .frame(width: 370)
            canvas
                .clipShape(RoundedRectangle(cornerRadius: 18))
            if let t = thoughts.first(where: { $0.id == selectedId }) {
                ScrollView { BeliefInspector(thought: t, bridges: bridges.filter { $0.selfCardId == t.id },
                                             cardName: cardName, bookTitle: bookTitle, urdeNames: urdeNames,
                                             connect: { connectFromId = t.id; selectedId = nil },
                                             play: { play(from: t.id, push: $0) },
                                             letGo: { letGo(t) }) }
                    .frame(width: 310)
            } else if let l = links.first(where: { $0.id == selectedLinkId }) {
                ScrollView { MirrorLinkInspector(link: l, name: name, delete: { deleteLink(l) }) }
                    .frame(width: 310)
            }
        }
        .onDisappear { stop() }
    }

    // MARK: Left column

    private var lensPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Mirror lens \(lens.number) of 5 \u{00B7} \(lens.thinker)", color: Theme.violet)
            HStack(spacing: 6) {
                ForEach(Array(framework.steps.enumerated()), id: \.offset) { i, s in
                    Button("\(s.number)") { lensIndex = i; promptIndex = 0 }
                        .buttonStyle(VioletButton(filled: i == lensIndex))
                        .help(s.title)
                }
            }
            Text(lens.title).font(Theme.serif(20)).foregroundStyle(Theme.ink)
            if let intro = lens.intro {
                Text(intro).font(.ui(13)).foregroundStyle(Theme.muted)
            }
            HStack(alignment: .top) {
                Text(prompt).font(.ui(16, weight: .semibold)).foregroundStyle(Theme.violetDeep)
                Spacer(minLength: 4)
                Button { say(prompt) } label: { Image(systemName: "speaker.wave.2.fill") }
                    .buttonStyle(.plain).foregroundStyle(Theme.violet)
            }
            HStack(spacing: 8) {
                TextField("A belief, in your own words", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...3)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.violetPale))
                    .onSubmit(addBelief)
                MicButton(text: $draft)
            }
            HStack {
                Button("Add a belief", action: addBelief)
                    .buttonStyle(VioletButton(filled: true))
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Next question") { nextPrompt() }
                    .buttonStyle(VioletButton(filled: false))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }

    private var zuzuPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Button { if playing { stop() } } label: { NovaFace(size: 38, speaking: playing) }
                    .buttonStyle(.plain)
                Text(zuzuLine).font(.ui(14)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { muted.toggle(); if muted { voice.stop() } } label: {
                    Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                }
                .buttonStyle(.plain).foregroundStyle(Theme.teal)
            }
            if let q = oneQuestion {
                Text(questionContext).font(.ui(12.5)).foregroundStyle(Theme.muted)
                Text(q).font(Theme.serif(18)).foregroundStyle(Theme.ink)
                HStack(alignment: .top, spacing: 8) {
                    TextField("Say it in your own words", text: $answer, axis: .vertical)
                        .textFieldStyle(.plain).lineLimit(2...5).padding(10)
                        .foregroundStyle(Theme.ink)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                    MicButton(text: $answer)
                }
                HStack(spacing: 8) {
                    Button("Save to my Mirror") { saveAnswer(q) }
                        .buttonStyle(ChipStyle(selected: true))
                        .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("I don't know yet") { oneQuestion = nil; answer = "" }
                        .buttonStyle(ChipStyle(selected: false))
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.coralPale))
    }

    private var valuePanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            SmallCaps("Values (Schwartz)", color: Theme.violet)
            Text(valueMeters.isEmpty ? "Press Play on a belief to see which values fill and which drain."
                                     : "Fills right when your beliefs serve a value, drains left when they work against it.")
                .font(.ui(12)).foregroundStyle(Theme.muted)
            ForEach(MirrorPlay.circle) { v in
                HStack(spacing: 8) {
                    Text(v.title).font(.ui(12.5, weight: coreValues.contains(v) ? .bold : .regular))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 100, alignment: .leading)
                        .help(v.gloss + (coreValues.contains(v) ? " (in My core)" : ""))
                    ValueMeter(value: valueMeters[v] ?? 0)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
        .animation(.easeInOut(duration: 0.6), value: valueMeters)
    }

    // MARK: Canvas

    private var canvas: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Theme.canvas
                    .contentShape(Rectangle())
                    .onTapGesture { selectedId = nil; selectedLinkId = nil; connectFromId = nil }
                Canvas { gc, _ in
                    for l in links { drawLink(l, in: &gc) }
                }
                .allowsHitTesting(false)
                ForEach(links) { l in linkLabel(l) }
                ForEach(thoughts) { t in node(t, in: geo.size) }
                if thoughts.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "person.crop.circle.badge.questionmark").font(.system(size: 44)).foregroundStyle(Theme.violet)
                        Text("Your meaning graph is empty").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                        Text("Answer a Mirror question on the left and add a belief.\nBeliefs you keep from Reflect show up here too.")
                            .multilineTextAlignment(.center).font(.ui(14)).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                }
                if connectFromId != nil {
                    Text("Now tap the belief this connection points to.")
                        .font(Theme.label(14))
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(Capsule().fill(Theme.gold))
                        .foregroundStyle(Theme.ink)
                        .padding(14)
                }
            }
            .coordinateSpace(name: "mirrorGraph")
            .onAppear { canvasSize = geo.size; layoutMissing() }
            .onChange(of: geo.size) { _, s in canvasSize = s }
            .onChange(of: thoughts.count) { _, _ in layoutMissing() }
        }
    }

    private static let hit = GraphLayout.hit
    private static let radius = GraphLayout.radius

    private func center(_ t: SelfCardRecord) -> CGPoint {
        let d = drag[t.id] ?? .zero
        let p = placed(t)
        return CGPoint(x: p.x + d.width, y: p.y + d.height)
    }

    /// Where a belief is drawn before any drag: its saved spot, drawn in when the canvas is smaller than the graph.
    private func placed(_ t: SelfCardRecord) -> CGPoint {
        let f = GraphLayout.fit(thoughts.map { CGPoint(x: $0.x, y: $0.y) }, in: canvasSize)
        return GraphLayout.inside(CGPoint(x: CGFloat(t.x) * f.width, y: CGFloat(t.y) * f.height), canvasSize)
    }

    private func labelSize(_ t: SelfCardRecord) -> CGSize {
        GraphLayout.labelSize(t.text, footer: t.isCore || meters[t.id] != nil || bridges.contains { $0.selfCardId == t.id })
    }

    private func bothWays(_ l: MirrorLinkRecord) -> Bool {
        links.contains { $0.fromId == l.toId && $0.toId == l.fromId }
    }

    private func endpoints(_ l: MirrorLinkRecord) -> (CGPoint, CGPoint)? {
        guard let f = thoughts.first(where: { $0.id == l.fromId }), let t = thoughts.first(where: { $0.id == l.toId }) else { return nil }
        return GraphLayout.ends(from: center(f), label: labelSize(f), to: center(t), label: labelSize(t), apart: bothWays(l))
    }

    private func drawLink(_ l: MirrorLinkRecord, in gc: inout GraphicsContext) {
        guard let pts = endpoints(l) else { return }
        let start = pts.0, end = pts.1
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        let width = CGFloat(1 + l.strength.weight * 2.5)
        let color: Color = selectedLinkId == l.id ? Theme.violetDeep : (l.value == nil ? Theme.violet.opacity(0.55) : Theme.violet)
        gc.stroke(line, with: .color(Theme.violet.opacity(0.1)), style: StrokeStyle(lineWidth: width + 7, lineCap: .round))
        gc.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: width + 1, lineCap: .round,
                                                                 dash: l.value == nil ? [7, 6] : []))
        let angle = atan2(end.y - start.y, end.x - start.x)
        let size: CGFloat = 11 + width
        var head = Path()
        head.move(to: end)
        head.addLine(to: CGPoint(x: end.x - size * cos(angle - .pi / 7), y: end.y - size * sin(angle - .pi / 7)))
        head.addLine(to: CGPoint(x: end.x - size * cos(angle + .pi / 7), y: end.y - size * sin(angle + .pi / 7)))
        head.closeSubpath()
        gc.fill(head, with: .color(color))
    }

    @ViewBuilder
    private func linkLabel(_ l: MirrorLinkRecord) -> some View {
        if let pts = endpoints(l) {
            let mid = GraphLayout.labelSpot(pts, apart: bothWays(l))
            HStack(spacing: 4) {
                Text(l.effect.symbol).font(.ui(14, weight: .heavy))
                    .foregroundStyle(l.effect == .raises ? Theme.teal : Theme.coralInk)
                Text(l.strength.short).font(.ui(12, weight: .bold)).foregroundStyle(Theme.ink)
                if let v = l.value {
                    Text(v.foundation.title + (v.upholds ? "" : " \u{2212}"))
                        .font(.ui(10.5, weight: .bold)).foregroundStyle(Theme.violetDeep)
                }
                if let f = l.feeling { Circle().fill(f.wheelColor).overlay(Circle().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1)).frame(width: 10, height: 10) }
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().strokeBorder(selectedLinkId == l.id ? Theme.ink : Theme.rule,
                                            lineWidth: selectedLinkId == l.id ? 2 : 1))
            .contentShape(Capsule())
            .onTapGesture { selectedLinkId = l.id; selectedId = nil; connectFromId = nil }
            .position(mid)
        }
    }

    private func clamped(_ t: SelfCardRecord, _ d: CGSize, in size: CGSize) -> CGSize {
        let p = placed(t)
        let to = GraphLayout.inside(CGPoint(x: p.x + d.width, y: p.y + d.height), size)
        return CGSize(width: to.x - p.x, height: to.y - p.y)
    }

    private func node(_ t: SelfCardRecord, in size: CGSize) -> some View {
        let bridged = bridges.filter { $0.selfCardId == t.id }.count
        return BeliefNode(text: t.text, isCore: t.isCore, bridges: bridged, meter: meters[t.id],
                          selected: selectedId == t.id, active: activeId == t.id, isSource: connectFromId == t.id)
            .frame(width: Self.hit.width, height: Self.hit.height, alignment: .top)
            .contentShape(Rectangle())
            .onTapGesture { tap(t.id) }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("mirrorGraph"))
                    .onChanged { v in
                        var tr = Transaction(); tr.disablesAnimations = true
                        withTransaction(tr) { drag[t.id] = clamped(t, v.translation, in: size) }
                    }
                    .onEnded { v in
                        let d = clamped(t, v.translation, in: size)
                        var tr = Transaction(); tr.disablesAnimations = true
                        withTransaction(tr) {
                            // Save every belief where it is drawn, so nothing else jumps when this one lands.
                            let spots = thoughts.map { ($0, placed($0)) }
                            for (belief, p) in spots { belief.x = Double(p.x); belief.y = Double(p.y) }
                            t.x += Double(d.width)
                            t.y += Double(d.height)
                            drag[t.id] = nil
                        }
                    }
            )
            .position(x: center(t).x, y: center(t).y + Self.hit.height / 2 - (Self.radius + 4))
    }

    // MARK: Data

    private func name(_ id: String) -> String { thoughts.first { $0.id == id }?.text ?? "?" }
    private func cardName(_ id: String) -> String { cards.first { $0.id == id }?.text ?? "a thought that's gone" }
    private func bookTitle(_ id: String) -> String { books.first { $0.id == id }?.title ?? "a book" }

    /// Thoughts that have never been on the graph (from the lotus or Reflect) get a spot on a ring.
    private func layoutMissing() {
        let missing = thoughts.filter { $0.x == 0 && $0.y == 0 }
        guard !missing.isEmpty else { return }
        let w = max(300, canvasSize.width), h = max(260, canvasSize.height)
        let cx = w / 2, cy = h / 2
        let rx = w / 2 - Self.hit.width / 2 - 10, ry = h / 2 - Self.hit.height / 2 - 10
        let n = thoughts.count
        for t in missing {
            let i = thoughts.firstIndex { $0.id == t.id } ?? 0
            let angle = Double(i) / Double(max(1, n)) * 2 * .pi - .pi / 2
            t.x = Double(cx) + Double(rx) * cos(angle)
            t.y = Double(cy) + Double(ry) * sin(angle)
        }
        try? context.save()
    }

    private func nextPrompt() {
        if promptIndex + 1 < lens.prompts.count { promptIndex += 1 }
        else { lensIndex = (lensIndex + 1) % framework.steps.count; promptIndex = 0 }
    }

    private func addBelief() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let t = SelfCardRecord(text: text, bookId: "", sessionId: "mirror")
        t.kindRaw = "belief"
        t.statusRaw = "kept"           // the learner wrote it: it's theirs; only its lotus square is a suggestion
        t.lensId = lens.id
        let spot = GraphLayout.openSpot(in: canvasSize, avoiding: thoughts.map { CGPoint(x: $0.x, y: $0.y) })
        t.x = Double(spot.x)
        t.y = Double(spot.y)
        context.insert(t)
        try? context.save()
        EventLog.append("mirror_thought_added", detail: "\(lens.id): \(text)", bookId: "", in: context)
        draft = ""
        selectedId = t.id
        nextPrompt()
        Task { @MainActor in
            let guess = await AITasks.shared.suggestPetal(for: text)
            t.suggestedRaw = guess.first.rawValue
            t.secondRaw = guess.second?.rawValue ?? ""
            t.reason = guess.reason
            try? context.save()
        }
    }

    private func tap(_ id: String) {
        guard let from = connectFromId else { selectedId = id; selectedLinkId = nil; return }
        connectFromId = nil
        guard from != id else { return }
        if let existing = allLinks.first(where: { $0.fromId == from && $0.toId == id }) {
            selectedLinkId = existing.id; selectedId = nil; return
        }
        let l = MirrorLinkRecord(from: from, to: id)
        context.insert(l)
        try? context.save()
        EventLog.append("mirror_link_added", detail: "\(name(from)) -> \(name(id))", bookId: "", in: context)
        selectedLinkId = l.id
        selectedId = nil
    }

    private func deleteLink(_ l: MirrorLinkRecord) {
        selectedLinkId = nil
        EventLog.append("mirror_link_retired", detail: "\(name(l.fromId)) -> \(name(l.toId))", bookId: "", in: context)
        context.delete(l)
        try? context.save()
    }

    /// "Let it go" takes the thought off the board and the lotus; its connections and bridges go with it.
    private func letGo(_ t: SelfCardRecord) {
        selectedId = nil
        for l in allLinks where l.fromId == t.id || l.toId == t.id { context.delete(l) }
        for b in bridges where b.selfCardId == t.id { context.delete(b) }
        t.statusRaw = "dismissed"
        t.isCore = false
        try? context.save()
        EventLog.append("self_card_dismissed", detail: t.text, bookId: t.bookId, in: context)
    }

    private func saveAnswer(_ q: String) {
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let card = SelfCardRecord(text: text, bookId: "", sessionId: "mirror-play")
        context.insert(card)
        try? context.save()
        EventLog.append("mirror_question_answered", detail: "\(q) -> \(text)", bookId: "", in: context)
        answer = ""
        oneQuestion = nil
        say("Thanks. Your answer is waiting in the lotus. Keep it where it fits.")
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
        activeId = nil
    }

    private func play(from start: String, push: Effect) {
        let g = graph
        guard g.cards.count >= 2, !g.arrows.isEmpty else {
            say("To play your values, add at least two beliefs and one connection between them.")
            return
        }
        guard g.arrows.contains(where: { !$0.tags.isEmpty }) else {
            say("None of your connections carries a value yet. Select a connection and pick the value it serves or works against.")
            return
        }
        stop()
        oneQuestion = nil
        let result = Simulator.run(start: start, push: push, in: g)
        let core = coreValues
        playing = true
        activeId = start
        EventLog.append("mirror_played", detail: "\(g.name(start)) \(push.rawValue): \(result.beats.count - 1) beats", bookId: "", in: context)
        runTask = Task { @MainActor in
            var previous = MirrorPlay.meters(result.beats.first ?? [:], in: g)
            withAnimation(.easeInOut(duration: 0.5)) {
                meters = result.beats.first ?? [:]
                valueMeters = previous
            }
            let intro = "What happens to your values if \(g.name(start)) goes \(push == .raises ? "up" : "down")? Watch the meters."
            say(intro)
            await pause(intro)
            for (i, state) in result.beats.enumerated().dropFirst() {
                if Task.isCancelled { return }
                let now = MirrorPlay.meters(state, in: g)
                withAnimation(.easeInOut(duration: 0.7)) { meters = state; valueMeters = now }
                let line = MirrorPlay.narrate(beat: i, previous: previous, current: now)
                previous = now
                say(line)
                await pause(line)
            }
            if Task.isCancelled { return }
            playing = false
            activeId = nil
            let final = result.beats.last ?? [:]
            guard let t = MirrorPlay.tensions(final: final, in: g, core: core).first else {
                say(result.ending.sentence(in: g) + " Your values hold together on this run.")
                return
            }
            let q = MirrorPlay.question(for: t, start: start, push: push, in: g)
            questionContext = q.context
            let worded = await AITasks.shared.draftQuestion(template: q.question, situation: q.context)
            if Task.isCancelled { return }
            oneQuestion = worded
            say(worded)
        }
    }
}

// MARK: - Pieces

/// One belief on the meaning graph: a violet node with its label underneath.
private struct BeliefNode: View {
    let text: String
    let isCore: Bool
    let bridges: Int
    let meter: Double?
    let selected: Bool
    let active: Bool
    let isSource: Bool

    private var fill: Color {
        guard let m = meter else { return Theme.violet }
        if m > 0.05 { return Theme.coral }
        if m < -0.05 { return Color(hex: 0x4F7BD9) }
        return Theme.violet
    }

    var body: some View {
        let r: CGFloat = 17 * (1 + CGFloat(min(1, abs(meter ?? 0))) * 0.35)
        VStack(spacing: 5) {
            ZStack {
                if active {
                    Circle().fill(RadialGradient(colors: [Theme.coral.opacity(0.7), Theme.coral.opacity(0)],
                                                 center: .center, startRadius: 0, endRadius: r * 2.6))
                        .frame(width: r * 5.2, height: r * 5.2)
                }
                Circle().fill(fill).frame(width: r * 2, height: r * 2)
                    .shadow(color: fill.opacity(active ? 0.6 : 0.25), radius: active ? 12 : 4, y: active ? 0 : 1)
                if isCore {
                    Circle().strokeBorder(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                        .frame(width: r * 2 - 6, height: r * 2 - 6)
                }
                if selected || isSource {
                    Circle().strokeBorder(isSource ? Theme.gold : Theme.ink, lineWidth: 3)
                        .frame(width: r * 2 + 8, height: r * 2 + 8)
                }
            }
            .frame(height: 17 * 2 + 8)
            Text(text)
                .font(.ui(14, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.canvas.opacity(0.9)))
            HStack(spacing: 6) {
                if isCore { Text("core") }
                if bridges > 0 { Label("\(bridges)", systemImage: "arrow.left.arrow.right") }
                if let m = meter { Text(String(format: "%+.2f", m)).monospacedDigit() }
            }
            .font(.ui(11))
            .foregroundStyle(Theme.muted)
        }
        .animation(.easeInOut(duration: 0.4), value: meter)
    }
}

/// A bar that fills right (serves the value) or left (works against it).
struct ValueMeter: View {
    let value: Double
    var color: Color = Theme.violet
    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            let w = half * CGFloat(min(1, abs(value)))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.violetPale)
                Rectangle().fill(Theme.rule).frame(width: 2).offset(x: half - 1)
                if value > 0.01 {
                    Capsule().fill(color).frame(width: max(4, w)).offset(x: half)
                } else if value < -0.01 {
                    Capsule().fill(Theme.coral).frame(width: max(4, w)).offset(x: half - max(4, w))
                }
            }
        }
        .frame(height: 10)
    }
}

/// The selected belief: its words, where it sits in the lotus, its values, its bridges to the books, and Play.
private struct BeliefInspector: View {
    @Environment(\.modelContext) private var context
    @Bindable var thought: SelfCardRecord
    let bridges: [BridgeRecord]
    let cardName: (String) -> String
    let bookTitle: (String) -> String
    let urdeNames: Bool
    let connect: () -> Void
    let play: (Effect) -> Void
    let letGo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SmallCaps("Belief", color: Theme.violet)
            TextField("Belief", text: $thought.text, axis: .vertical)
                .textFieldStyle(.plain).font(.ui(17, weight: .semibold)).lineLimit(1...4)
                .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
            if let step = Framework.mirrorSenseMaking.steps.first(where: { $0.id == thought.lensId }) {
                Text("From Mirror lens \(step.number), \(step.title)").font(.ui(12)).foregroundStyle(Theme.muted)
            }
            HStack(spacing: 6) {
                Text(thought.petal.map { "In the lotus: \($0.name(urde: urdeNames))" } ?? "Not placed in the lotus yet")
                    .font(.ui(13)).foregroundStyle(Theme.ink)
                Spacer()
                Menu {
                    ForEach(Petal.ring) { p in
                        Button(p.name(urde: urdeNames)) { thought.petalRaw = p.rawValue; try? context.save() }
                    }
                } label: {
                    Text("Place").font(Theme.label(12)).padding(.horizontal, 10).padding(.vertical, 6)
                        .foregroundStyle(Theme.ink).background(Capsule().fill(Theme.segment))
                }
                .fixedSize()
            }
            if thought.petal == nil, let s = thought.suggested {
                Text("\(Agent.name) suggests \(s.name(urde: urdeNames)).").font(.ui(12)).foregroundStyle(Theme.muted)
            }
            Button(thought.isCore ? "Take out of My core" : "Put in My core") {
                thought.isCore.toggle()
                try? context.save()
                EventLog.append(thought.isCore ? "self_card_core" : "self_card_uncore", detail: thought.text, bookId: thought.bookId, in: context)
            }
            .buttonStyle(VioletButton(filled: !thought.isCore))

            FoundationTagsEditor(text: thought.text, tagsRaw: $thought.tagsRaw, suggestedRaw: $thought.suggestedTagsRaw, compact: true) { note in
                EventLog.append("self_card_tagged", detail: note, bookId: thought.bookId, in: context)
            }

            VStack(alignment: .leading, spacing: 8) {
                SmallCaps("Bridges to the books", color: Theme.teal)
                if bridges.isEmpty {
                    Text("None yet. Bridges are made in Reflect, at the end of a Workshop session.")
                        .font(.ui(12)).foregroundStyle(Theme.muted)
                }
                ForEach(bridges) { b in
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(b.effect == .raises ? "Backed by" : "Challenged by") \u{201C}\(cardName(b.cardId))\u{201D}")
                            .font(.ui(13, weight: .semibold)).foregroundStyle(Theme.ink)
                        Text(bookTitle(b.bookId)).font(.ui(11)).foregroundStyle(Theme.muted)
                        if !b.whereFelt.isEmpty {
                            Text("Where you felt it: \(b.whereFelt)").font(.ui(12)).foregroundStyle(Theme.violetDeep)
                        }
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.tealPale))
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SmallCaps("Play: do my values hold together?", color: Theme.violet)
                HStack(spacing: 8) {
                    Button("What if it grows") { play(.raises) }.buttonStyle(VioletButton(filled: true))
                    Button("What if it fades") { play(.lowers) }.buttonStyle(VioletButton(filled: false))
                }
            }
            HStack(spacing: 8) {
                Button("Connect from here", action: connect).buttonStyle(VioletButton(filled: false))
                Button("Let it go", action: letGo).buttonStyle(VioletButton(filled: false))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.violetPale))
    }
}

/// The selected connection between two beliefs: push, strength, the Schwartz value it carries, and a feeling.
private struct MirrorLinkInspector: View {
    @Environment(\.modelContext) private var context
    @Bindable var link: MirrorLinkRecord
    let name: (String) -> String
    let delete: () -> Void

    private var serves: Binding<Bool> {
        Binding(get: { link.value?.upholds ?? true },
                set: { up in if let v = link.value { link.value = FoundationTag(v.foundation, upholds: up) } })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SmallCaps("Edit connection", color: Theme.violet)
            HStack(spacing: 8) {
                IdeaPill(text: name(link.fromId))
                Image(systemName: "arrow.right").font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.ink)
                IdeaPill(text: name(link.toId))
            }
            VStack(alignment: .leading, spacing: 8) {
                Question("Does it push up or down?")
                Segmented(options: Effect.allCases, selection: $link.effect, label: { $0 == .raises ? "+ Raises" : "\u{2212} Lowers" }, color: Theme.violet)
            }
            VStack(alignment: .leading, spacing: 8) {
                Question("How strong, for you?")
                Segmented(options: Strength.allCases, selection: $link.strength, label: { $0.label }, color: Theme.violet)
            }
            VStack(alignment: .leading, spacing: 8) {
                Question("Which value does it carry?")
                Menu {
                    Button("None yet") { link.value = nil }
                    ForEach(FoundationFramework.schwartz.foundations) { v in
                        Button("\(v.title): \(v.gloss)") { link.value = FoundationTag(v, upholds: link.value?.upholds ?? true) }
                    }
                } label: {
                    Text(link.value?.foundation.title ?? "Pick a value\u{2026}")
                        .font(Theme.label(13)).padding(.horizontal, 14).padding(.vertical, 8)
                        .foregroundStyle(.white).background(Capsule().fill(Theme.violet))
                }
                .fixedSize()
                if link.value != nil {
                    Segmented(options: [true, false], selection: serves, label: { $0 ? "Serves it" : "Works against it" }, color: Theme.violet)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Question("How does it feel to you?")
                FeelingRing(feeling: $link.feeling, intensity: $link.intensity)
                HStack(spacing: 8) {
                    Button { link.feeling = nil } label: {
                        Circle().strokeBorder(Theme.rule, lineWidth: 2)
                            .overlay(Image(systemName: "slash.circle").font(.system(size: 12)).foregroundStyle(Theme.muted))
                            .frame(width: 24, height: 24)
                            .overlay(Circle().stroke(Theme.ink, lineWidth: link.feeling == nil ? 2 : 0).padding(-4))
                    }
                    ForEach(Plutchik.allCases) { p in
                        Button { link.feeling = p } label: {
                            Circle().fill(p.wheelColor).frame(width: 24, height: 24)
                                .overlay(Circle().stroke(Theme.ink, lineWidth: link.feeling == p ? 2 : 0).padding(-4))
                        }
                        .help(p.label)
                    }
                }
                .buttonStyle(.plain)
            }
            Button(role: .destructive, action: delete) { Label("Delete connection", systemImage: "trash") }
                .foregroundStyle(Theme.coral)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.violetPale))
        .onChange(of: link.valueRaw) { _, v in
            EventLog.append("mirror_link_valued", detail: v, bookId: "", in: context)
        }
    }
}
