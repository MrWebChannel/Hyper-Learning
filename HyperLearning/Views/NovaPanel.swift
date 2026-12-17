import SwiftUI

/// Zu-zu's card under the graph: what Zu-zu is saying, how far through the walk or run it is,
/// and the one control the current step allows.
struct NovaPanel: View {
    @Bindable var ws: Workspace
    let graph: GraphSnapshot
    let cards: [CardRecord]
    @State private var question = ""
    @State private var reflection = ""
    @State private var confidence = 3

    private var endingTitle: String? {
        guard let r = ws.simResult, !ws.isPlaying else { return nil }
        switch r.ending {
        case .settles: return "Settles"
        case .swings: return "Oscillates"
        case .runsAway: return "Runs away"
        case .stillMoving: return "Still moving"
        }
    }

    private var asking: Bool { ws.step == .ask && ws.currentBreak != nil }

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                if let t = endingTitle {
                    SmallCaps(t, color: Theme.coralText)
                }
                HStack(alignment: .top, spacing: 14) {
                    // Kole: tapping Zu-zu's face starts Zu-zu speaking: "I understand so far…" along every connection.
                    Button {
                        if ws.isPlaying { ws.stopRun() } else { ws.playUnderstanding(in: graph) }
                    } label: {
                        NovaFace(size: 52, speaking: ws.isPlaying)
                    }
                    .buttonStyle(.plain)
                    .help(ws.isPlaying ? "Stop \(Agent.name)" : "Tap \(Agent.name) to hear what it understands so far")
                    VStack(alignment: .leading, spacing: 8) {
                        if ws.isPlaying && ws.progressTotal > 0 {
                            HStack {
                                Text(ws.meters.isEmpty ? "\(Agent.name) is playing your graph" : "\(Agent.name) is running “what happens if”")
                                    .font(.system(size: 14))
                                    .foregroundStyle(Color.white.opacity(0.6))
                                Spacer()
                                Text("\(ws.progressIndex) of \(ws.progressTotal)")
                                    .font(.system(size: 14).monospacedDigit())
                                    .foregroundStyle(Color.white.opacity(0.6))
                            }
                            ProgressView(value: Double(ws.progressIndex), total: Double(max(1, ws.progressTotal)))
                                .tint(Theme.coral)
                        }
                        Text(ws.novaLine)
                            .font(.system(size: 18))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .animation(.default, value: ws.novaLine)
                    }
                    VStack(alignment: .trailing, spacing: 6) {
                        Button {
                            ws.muted.toggle()
                            if ws.muted { ws.voice.stop() }
                        } label: {
                            Image(systemName: ws.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .foregroundStyle(Theme.tealBright)
                        }
                        VoiceMenu(ws: ws)
                        Text(AITasks.shared.isAvailable ? "On-device AI" : "Templates")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.mutedOnDark)
                    }
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill((asking || endingTitle != nil) ? Theme.coralDeep : Color.white.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.coral.opacity((asking || endingTitle != nil) ? 0.6 : 0), lineWidth: 1))

            controls
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var controls: some View {
        if ws.isPlaying {
            Button { ws.stopRun() } label: { Label("Stop", systemImage: "stop.fill") }
                .buttonStyle(BigButtonStyle(color: Color.white.opacity(0.12)))
        } else if ws.pageCheck != nil {
            HStack(spacing: 10) {
                Button("The book agrees") { Task { await ws.verdict(.agrees, in: graph) } }
                    .buttonStyle(BigButtonStyle(color: Theme.teal))
                Button("The book disagrees") { Task { await ws.verdict(.disagrees, in: graph) } }
                    .buttonStyle(BigButtonStyle(color: Theme.coral))
                Button("Not covered") { Task { await ws.verdict(.notCovered, in: graph) } }
                    .buttonStyle(BigButtonStyle(color: Color.white.opacity(0.12)))
            }
        } else if ws.step == .ask && ws.currentBreak == nil {
            HStack(spacing: 10) {
                ProgressView().tint(Theme.coral)
                Text("\(Agent.name) is thinking of one question…")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.mutedOnDark)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if asking, let b = ws.currentBreak {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    DarkField(placeholder: "Your answer, in your own words", text: $ws.answerDraft) { ws.answer() }
                    MicButton(text: $ws.answerDraft)
                }
                HStack(spacing: 10) {
                    Button("Fill the skip") { ws.answer() }
                        .buttonStyle(BigButtonStyle(color: Theme.coral))
                    Button("I don't know yet") { ws.dontKnow() }
                        .buttonStyle(ChipStyle(selected: false))
                    if b.kind == .deadEnd {
                        Button("It ends there") { ws.markEnd(cards: cards, in: graph) }
                            .buttonStyle(ChipStyle(selected: false))
                    }
                }
            }
        } else if ws.step == .repair {
            HStack(spacing: 10) {
                Button { ws.retest(in: graph) } label: { Label("Test again", systemImage: "arrow.clockwise") }
                    .buttonStyle(BigButtonStyle(color: Theme.coral))
                Button("Skip for now") { ws.skipRepair() }
                    .buttonStyle(ChipStyle(selected: false))
            }
        } else if ws.step == .reflect {
            ReflectControls(ws: ws, cards: cards, reflection: $reflection, confidence: $confidence)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                // Asked once the graph can be tested, not on the first card: there's nothing to be sure about yet.
                if ws.needsConfidenceBefore && ws.canTest(graph) {
                    ConfidenceRow(title: "Before you test \(Agent.name): how sure are you that you understand this?") { ws.setConfidenceBefore($0) }
                }
                HStack(spacing: 10) {
                    DarkField(placeholder: "Ask \(Agent.name) something about your graph", text: $question, onSubmit: send)
                    MicButton(text: $question)
                    Button("Ask", action: send)
                        .buttonStyle(ChipStyle(selected: true))
                        .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text(ws.canTest(graph) ? "Tap \(Agent.name)'s face to hear what it understands, or select a thought and play from there." : buildHint)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.mutedOnDark)
            }
        }
    }

    /// What to do next while building, one step at a time.
    private var buildHint: String {
        switch graph.cards.count {
        case 0: return "Start with a thought: one idea from the page, in your own words."
        case 1: return "Add a second thought, then draw a connection between them."
        default: return ws.whatsMissing(graph)
        }
    }

    private func send() {
        let q = question.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        question = ""
        Task { await ws.askNova(q, in: graph) }
    }
}

/// A text field styled for the dark stage.
struct DarkField: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: () -> Void

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.mutedOnDark))
            .font(.system(size: 16))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
            .onSubmit(onSubmit)
    }
}

/// 1–5 confidence as five chips (spec: "Gives a 1–5 confidence first").
struct ConfidenceRow: View {
    let title: String
    var selected: Int = 0
    var onPick: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(Theme.mutedOnDark)
            ForEach(1...5, id: \.self) { n in
                Button("\(n)") { onPick(n) }
                    .buttonStyle(ChipStyle(selected: n == selected))
            }
        }
    }
}

/// Reflect: a ten-second pause first, then bridges between the book's thoughts and the learner's beliefs,
/// an optional note about the learner's own life, confidence again, and before vs after (spec: the `reflect` step).
struct ReflectControls: View {
    @Bindable var ws: Workspace
    let cards: [CardRecord]
    @Binding var reflection: String
    @Binding var confidence: Int

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = Int(ceil((ws.reflectPauseEnds ?? .distantPast).timeIntervalSince(context.date)))
            if left > 0 {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.15), lineWidth: 4)
                        Circle()
                            .trim(from: 0, to: CGFloat(left) / CGFloat(Rulebook.reflectPause))
                            .stroke(Theme.tealBright, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 1), value: left)
                        Text("\(left)").font(.system(size: 15).monospacedDigit()).foregroundStyle(.white)
                    }
                    .frame(width: 40, height: 40)
                    Text("Pause. Look away from the screen and breathe.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.mutedOnDark)
                    Spacer()
                    Button("Skip the pause") { ws.skipReflectPause() }
                        .buttonStyle(ChipStyle(selected: false))
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(summary)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.mutedOnDark)
                    // Reflect is where bridges are made between what the book says and what it means to you.
                    BridgeMaker(ws: ws, cards: cards)
                    HStack(spacing: 10) {
                        DarkField(placeholder: "Anything else you noticed about yourself? It waits in your Mirror.", text: $reflection) {}
                        MicButton(text: $reflection)
                    }
                    HStack(spacing: 10) {
                        ConfidenceRow(title: "How sure are you now?", selected: confidence) { confidence = $0 }
                        Spacer()
                        Button("Done") {
                            ws.finishReflect(note: reflection, confidence: confidence)
                            reflection = ""
                        }
                        .buttonStyle(ChipStyle(selected: true))
                    }
                }
            }
        }
    }

    private var summary: String {
        guard let s = ws.session else { return "" }
        var parts: [String] = []
        if s.confidenceBefore > 0 { parts.append("Before: \(s.confidenceBefore) of 5") }
        parts.append("\(Agent.name) tested \(s.tests) time\(s.tests == 1 ? "" : "s")")
        parts.append("\(s.cleanTests) with no break")
        parts.append("\(s.breaksFound) break\(s.breaksFound == 1 ? "" : "s") found")
        return parts.joined(separator: " · ")
    }
}

/// Pick Zu-zu's voice: Kokoro (neural, on this Mac), your Personal Voice, or an installed Mac voice.
struct VoiceMenu: View {
    let ws: Workspace
    @AppStorage(NovaVoice.chosenKey) private var chosenId = ""
    @State private var kokoro = KokoroVoice.shared
    @State private var personalNote: String?

    var body: some View {
        Menu {
            Section("Kokoro · neural voice on this Mac") {
                Button {
                    pick(NovaVoice.kokoroId, say: false)
                    if kokoro.state == .ready { ws.say("Hi, I'm \(Agent.name). This is my Kokoro voice.") }
                } label: {
                    mark(chosenId == NovaVoice.kokoroId, "Kokoro · Heart (\(kokoro.statusText))")
                }
            }
            Section("Your Personal Voice") {
                let personal = NovaVoice.personalVoices
                if personal.isEmpty {
                    Button("Use my Personal Voice…") { askPersonal() }
                } else {
                    ForEach(personal, id: \.identifier) { v in
                        Button { pick(v.identifier) } label: { mark(chosenId == v.identifier, "\(v.name) (Personal Voice)") }
                    }
                }
                Button("Open Personal Voice settings") { NovaVoice.openPersonalVoiceSettings() }
                Text(personalNote ?? NovaVoice.personalVoiceSteps)
            }
            Section("Mac voices") {
                ForEach(NovaVoice.macVoices.prefix(15), id: \.identifier) { v in
                    Button { pick(v.identifier) } label: {
                        mark(chosenId == v.identifier || (chosenId.isEmpty && v.identifier == NovaVoice.systemVoice?.identifier),
                             "\(v.name) · \(NovaVoice.qualityLabel(v))")
                    }
                }
                Text("More: System Settings → Accessibility → Spoken Content → System Voice → Manage Voices")
            }
        } label: {
            Label(chosenId == NovaVoice.kokoroId && kokoro.state == .loading ? "Kokoro (downloading…)" : NovaVoice.currentName,
                  systemImage: "person.wave.2")
                .font(.system(size: 12))
                .foregroundStyle(Theme.tealBright)
        }
        .fixedSize()
        .id(chosenId)            // redraw the label when the pick changes
    }

    @ViewBuilder
    private func mark(_ on: Bool, _ title: String) -> some View {
        if on { Label(title, systemImage: "checkmark") } else { Text(title) }
    }

    private func pick(_ id: String, say: Bool = true) {
        NovaVoice.choose(id: id)
        chosenId = id
        if say { ws.say("Hi, I'm \(Agent.name). This is how I sound now.") }
    }

    private func askPersonal() {
        NovaVoice.requestPersonalVoice { ok in
            if ok {
                chosenId = NovaVoice.chosenId
                ws.say("Hi, I'm \(Agent.name). Now I sound like you.")
            } else {
                personalNote = "No Personal Voice to use yet. " + NovaVoice.personalVoiceSteps + " If you just allowed it, quit and reopen the app."
                NovaVoice.openPersonalVoiceSettings()
            }
        }
    }
}
