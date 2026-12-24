import SwiftUI
import UIKit

/// The buyer test: Zu-zu calls a made-up buyer from its board, then you call him, then a scored self-test.
/// It shows what the buyer heard and how long each answer took, so we can judge the AI and the voices.
struct BuyerTestView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var test = BuyerTest()
    @State private var mode: BuyerTest.Mode = .zuzu
    @State private var draft = ""
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Segmented(options: BuyerTest.Mode.allCases, selection: $mode, label: { $0.title }, color: Theme.coral)
                waves
                settings
                turnSettings
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            switch mode {
                            case .zuzu:
                                buyerCard
                                boardCard
                                turnList
                            case .you:
                                buyerCard
                                turnList
                            case .check:
                                checkList
                            }
                            Color.clear.frame(height: 1).id("end")
                        }
                    }
                    .onChange(of: test.turns.count) { _, _ in
                        withAnimation { proxy.scrollTo("end", anchor: .bottom) }
                    }
                }
                if test.speaking == .guide {
                    Button("Skip the instruction") { test.skipGuide() }
                        .buttonStyle(ChipStyle(dark: false))
                }
                controls
            }
            .padding(20)
            .background(Theme.paper)
            .navigationTitle("Buyer test · \(AppVersion.label)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button(copied ? "Copied" : "Copy results") {
                        UIPasteboard.general.string = test.report
                        copied = true
                    }
                    .disabled(test.busy || (test.turns.isEmpty && test.checks.isEmpty))
                }
            }
        }
        .onChange(of: mode) { _, _ in
            test.reset()
            draft = ""
        }
        .onChange(of: test.busy) { _, _ in copied = false }
        .onChange(of: test.handsFree) { _, on in
            guard mode == .you else { return }
            if on {
                draft = ""
                test.yourTurn()
            } else {
                fixWords()
            }
        }
        .onChange(of: VoiceInput.shared.isRecording) { _, on in
            if on { test.hush() }
        }
        .onDisappear {
            VoiceInput.shared.finish()
            test.stop()
        }
    }

    // MARK: Pieces

    private static let green = Color(hex: 0x3DDC84)
    private static let blue = Color(hex: 0x4C9BFF)
    private static let amber = Color(hex: 0xFFB84D)

    /// The caller's wave is green, the buyer's is blue, and the guide's is amber. Each one draws the sound you are hearing.
    private var waves: some View {
        let listening = VoiceInput.shared.isRecording
        return HStack(spacing: 14) {
            wave(name: mode == .you ? "You" : Agent.name,
                 detail: mode == .you ? (listening ? "Listening" : "Your microphone") : voiceLine(.zuzu),
                 color: Self.green,
                 active: mode == .you ? listening : test.voices.sounding == .zuzu,
                 samples: mode == .you ? { MicWave.shared.window() } : { test.voices.wave() })
            wave(name: BuyerCall.name, detail: voiceLine(.buyer), color: Self.blue,
                 active: test.voices.sounding == .buyer, samples: { test.voices.wave() })
            if test.guideOn {
                wave(name: "Guide", detail: voiceLine(.guide), color: Self.amber,
                     active: test.voices.sounding == .guide, samples: { test.voices.wave() })
            }
        }
    }

    private func wave(name: String, detail: String, color: Color, active: Bool, samples: @escaping () -> [Float]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(.system(size: 15, weight: .bold)).foregroundStyle(color)
                Spacer()
                Text(detail).font(.system(size: 13)).foregroundStyle(Theme.mutedOnDark).lineLimit(1)
            }
            SoundWaveView(color: color, active: active, samples: samples).frame(height: 70)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.stage))
    }

    /// The voice that was really heard, so a fallback can't pass as the neural voice.
    private func voiceLine(_ who: CallVoices.Speaker) -> String {
        if test.gettingReady { return "Getting the voice ready (\(KokoroVoice.shared.statusText))" }
        return test.voices.used[who] ?? "Hasn't spoken yet"
    }

    private var settings: some View {
        @Bindable var voices = test.voices
        return HStack(spacing: 18) {
            Toggle("Neural voices", isOn: $voices.neural)
            Picker("\(Agent.name)", selection: $voices.zuzuVoice) {
                ForEach(CallVoices.zuzuChoices) { Text($0.name).tag($0.id) }
            }
            .disabled(!voices.neural)
            Picker(BuyerCall.name, selection: $voices.buyerVoice) {
                ForEach(CallVoices.buyerChoices) { Text($0.name).tag($0.id) }
            }
            .disabled(!voices.neural)
            Picker("Guide", selection: $voices.guideVoice) {
                ForEach(CallVoices.guideChoices) { Text($0.name).tag($0.id) }
            }
            .disabled(!voices.neural || !test.guideOn)
        }
        .pickerStyle(.menu)
        .tint(Theme.teal)
        .font(.system(size: 14))
        .foregroundStyle(Theme.ink)
        .disabled(test.busy)
    }

    /// Whether instructions are read aloud, and how your turns work: by themselves, or with the button held down.
    private var turnSettings: some View {
        @Bindable var taker = test.taker
        return HStack(spacing: 18) {
            Toggle("Spoken instructions", isOn: $test.guideOn)
            Toggle("AI words his answers", isOn: $test.reword).disabled(test.busy)
            if mode == .you {
                Toggle("Hands-free", isOn: $test.handsFree)
                Picker("Send my line after", selection: $taker.wait) {
                    Text("1.5 s of quiet").tag(1.5)
                    Text("2.5 s of quiet").tag(2.5)
                    Text("4 s of quiet").tag(4.0)
                }
                .disabled(!test.handsFree)
            }
            Spacer()
        }
        .pickerStyle(.menu)
        .tint(Theme.teal)
        .font(.system(size: 14))
        .foregroundStyle(Theme.ink)
    }

    private var buyerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: test.speaking == .buyer ? "speaker.wave.2.fill" : "person.crop.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Color(hex: 0x1D5FD1))
                VStack(alignment: .leading, spacing: 2) {
                    Text(BuyerCall.name).font(Theme.serif(20)).foregroundStyle(Theme.ink)
                    Text(BuyerCall.role).font(.system(size: 14)).foregroundStyle(Theme.muted)
                }
            }
            ForEach(BuyerCall.clues, id: \.self) { clue in
                Text("• " + clue).font(.system(size: 15)).foregroundStyle(Theme.ink)
            }
            ForEach(BuyerMood.Part.allCases, id: \.self) { part in
                HStack {
                    Text(part.rawValue)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 130, alignment: .leading)
                    ProgressView(value: test.call.mood.value(part)).tint(Theme.teal)
                }
            }
            Text("These three multiply, so one near zero stalls him.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
    }

    private var boardCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SmallCaps("\(Agent.name)'s board", color: Theme.coral)
                Spacer()
                Button("Full board") { test.board = BuyerCall.goodBoard }.buttonStyle(ChipStyle(dark: false))
                Button("Board with a gap") { test.board = BuyerCall.gapBoard }.buttonStyle(ChipStyle(dark: false))
            }
            Text("\(Agent.name) says only what is here, from top to bottom.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.muted)
            ForEach(test.board.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    TextField("A thought \(Agent.name) can say", text: thought(i), axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                    Button { if i > 0 { test.board.swapAt(i, i - 1) } } label: { Image(systemName: "arrow.up") }
                        .disabled(i == 0)
                        .accessibilityLabel("Move up")
                    Button { if test.board.indices.contains(i) { test.board.remove(at: i) } } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Remove")
                }
            }
            Button { test.board.append("") } label: { Label("Add a thought", systemImage: "plus") }
                .disabled(test.board.count >= BuyerCall.maxTurns)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .disabled(test.busy)
    }

    /// Safe while a row is being removed.
    private func thought(_ i: Int) -> Binding<String> {
        Binding(
            get: { test.board.indices.contains(i) ? test.board[i] : "" },
            set: { if test.board.indices.contains(i) { test.board[i] = $0 } }
        )
    }

    private var turnList: some View {
        ForEach(test.turns) { turn in
            VStack(alignment: .leading, spacing: 6) {
                SmallCaps(name(turn.who), color: color(turn.who))
                Text(turn.text).font(.system(size: 18)).foregroundStyle(Theme.ink)
                if !turn.note.isEmpty {
                    Text(turn.note).font(.system(size: 13)).foregroundStyle(Theme.muted).textSelection(.enabled)
                }
                if turn.canJudge {
                    HStack(spacing: 8) {
                        Text("Did he hear you right?").font(.system(size: 14)).foregroundStyle(Theme.ink)
                        Button("Yes") { test.judge(turn.id, right: true) }
                            .buttonStyle(ChipStyle(selected: turn.heardRight == true, dark: false))
                        Button("No") { test.judge(turn.id, right: false) }
                            .buttonStyle(ChipStyle(selected: turn.heardRight == false, dark: false))
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        }
    }

    private var checkList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This plays both voices, then tries \(BuyerTestCase.all.count) lines a learner might say. It takes about a minute. Then press Copy results and paste them into the chat.")
                .font(.system(size: 16))
                .foregroundStyle(Theme.ink)
            ForEach(test.checks) { line in
                VStack(alignment: .leading, spacing: 4) {
                    Label(line.title, systemImage: icon(line.ok))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(line.ok == false ? Theme.coral : line.ok == true ? Theme.teal : Theme.ink)
                    Text(line.detail).font(.system(size: 14)).foregroundStyle(Theme.ink).textSelection(.enabled)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch mode {
        case .zuzu:
            Button(test.busy ? "Stop" : "\(Agent.name), make the call") {
                if test.busy { test.stop() } else { test.startZuzu() }
            }
            .buttonStyle(BigButtonStyle(color: Theme.coral))
        case .you:
            if test.turns.isEmpty || test.call.ended {
                Button(test.turns.isEmpty ? "Call \(BuyerCall.name)" : "Call again") {
                    draft = ""
                    test.startYou()
                }
                .buttonStyle(BigButtonStyle(color: Theme.teal))
                .disabled(test.busy)
            } else if test.taker.on {
                handsFreeLine
            } else {
                yourLine
            }
        case .check:
            Button(test.busy ? "Stop" : "Run the self-test") {
                if test.busy { test.stop() } else { test.startCheck() }
            }
            .buttonStyle(BigButtonStyle(color: Theme.violet))
        }
    }

    /// Hands-free: talk, and a quiet moment sends it.
    private var handsFreeLine: some View {
        let taker = test.taker
        let ready = !taker.heard.isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            Text(test.call.prompt).font(Theme.serif(20)).foregroundStyle(Theme.ink)
            Text(ready ? taker.heard : "Your turn. Just talk.")
                .font(.system(size: 18))
                .foregroundStyle(ready ? Theme.ink : Theme.muted)
            ProgressView(value: taker.left ?? 1).tint(Self.green)
                .accessibilityHidden(true)
            Text(taker.holding ? "Take your time. Speak again or press Done."
                               : "When the bar runs out, your line is sent. Talking fills it again.")
                .font(.system(size: 13)).foregroundStyle(Theme.muted)
            HStack(spacing: 10) {
                Button("Let me think") { taker.think() }
                    .buttonStyle(ChipStyle(selected: taker.holding, dark: false))
                Button("Fix the words") { fixWords() }
                    .buttonStyle(ChipStyle(dark: false))
                Spacer()
                Button("Done") { taker.done() }
                    .buttonStyle(ChipStyle(selected: true, dark: false))
                    .keyboardShortcut(.return, modifiers: [])
                    .disabled(!ready)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
    }

    /// Closes the microphone and puts what was heard in the box, to correct and send by hand.
    private func fixWords() {
        guard test.taker.on else { return }
        draft = test.taker.heard
        test.taker.stop()
    }

    private var yourLine: some View {
        let listening = VoiceInput.shared.activeField != nil
        let thinking = test.busy && test.speaking == nil
        return VStack(alignment: .leading, spacing: 8) {
            Text(test.call.prompt).font(Theme.serif(20)).foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                MicButton(text: $draft)
                    .allowsHitTesting(!thinking)
                    .opacity(thinking ? 0.4 : 1)
                TextField("Hold the mic and talk, or type. Fix any wrong words before you say it.", text: $draft, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                Button("Say it") {
                    test.send(draft)
                    draft = ""
                }
                .buttonStyle(ChipStyle(selected: true, dark: false))
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(test.busy || listening || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let problem = VoiceInput.shared.errorText {
                Text(problem).font(.system(size: 14)).foregroundStyle(Theme.coral)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
    }

    private func name(_ who: BuyerTest.Who) -> String {
        switch who {
        case .zuzu: return Agent.name
        case .you: return "You"
        case .buyer: return BuyerCall.name
        case .app: return "Result"
        case .guide: return "Guide"
        }
    }

    private func color(_ who: BuyerTest.Who) -> Color {
        switch who {
        case .zuzu, .you: return Color(hex: 0x14804A)      // the waves' green and blue, dark enough to read on white
        case .buyer: return Color(hex: 0x1D5FD1)
        case .app: return Theme.muted
        case .guide: return Color(hex: 0x8A5A00)
        }
    }

    private func icon(_ ok: Bool?) -> String {
        guard let ok else { return "info.circle" }
        return ok ? "checkmark.circle.fill" : "xmark.octagon.fill"
    }
}
