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
                    NovaFace(size: 52, speaking: ws.isPlaying)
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
            Button { ws.stopPlaying() } label: { Label("Stop", systemImage: "stop.fill") }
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
                Button("Skip for now") { ws.dontKnow() }
                    .buttonStyle(ChipStyle(selected: false))
            }
        } else if ws.step == .reflect {
            HStack(spacing: 10) {
                DarkField(placeholder: "What did you notice? Where does this show up in your own life?", text: $reflection) {}
                MicButton(text: $reflection)
                Stepper("Sure: \(confidence)/5", value: $confidence, in: 1...5)
                    .foregroundStyle(.white)
                    .fixedSize()
                Button("Done") {
                    ws.finishReflect(note: reflection, confidence: confidence)
                    reflection = ""
                }
                .buttonStyle(ChipStyle(selected: true))
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    DarkField(placeholder: "Ask \(Agent.name) something about your graph", text: $question, onSubmit: send)
                    MicButton(text: $question)
                    Button("Ask", action: send)
                        .buttonStyle(ChipStyle(selected: true))
                        .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text(ws.canTest(graph) ? "Or select an idea and press \(Agent.name), play from here." : ws.whatsMissing(graph))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.mutedOnDark)
            }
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
