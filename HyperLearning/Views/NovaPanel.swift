import SwiftUI

/// Nova's strip under the graph: what Nova is saying, and the one control the current step allows.
struct NovaPanel: View {
    @Bindable var ws: Workspace
    let graph: GraphSnapshot
    let cards: [CardRecord]
    @State private var question = ""
    @State private var reflection = ""
    @State private var confidence = 3

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            NovaAvatar(speaking: ws.isPlaying)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("Nova").font(.headline)
                    Text(ws.step.title)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                    Spacer()
                    Text(AITasks.shared.statusText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Button {
                        ws.muted.toggle()
                        if ws.muted { ws.voice.stop() }
                    } label: {
                        Image(systemName: ws.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    }
                }
                Text(ws.novaLine)
                    .font(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .animation(.default, value: ws.novaLine)
                controls
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
    }

    @ViewBuilder
    private var controls: some View {
        if ws.isPlaying {
            Button(role: .cancel) { ws.stopPlaying() } label: {
                Label("Stop", systemImage: "stop.fill")
            }
            .buttonStyle(.bordered)
        } else if ws.pageCheck != nil {
            HStack(spacing: 10) {
                Button("The book agrees") { Task { await ws.verdict(.agrees, in: graph) } }
                Button("The book disagrees") { Task { await ws.verdict(.disagrees, in: graph) } }
                    .tint(.red)
                Button("The page doesn't cover it") { Task { await ws.verdict(.notCovered, in: graph) } }
            }
            .buttonStyle(.bordered)
        } else if ws.step == .ask, let b = ws.currentBreak {
            HStack(spacing: 10) {
                TextField("Your answer, in your own words", text: $ws.answerDraft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { ws.answer() }
                MicButton(text: $ws.answerDraft)
                Button("Answer") { ws.answer() }
                    .buttonStyle(.borderedProminent)
                Button("I don't know yet") { ws.dontKnow() }
                    .buttonStyle(.bordered)
                if b.kind == .deadEnd {
                    Button("It ends there") { ws.markEnd(cards: cards, in: graph) }
                        .buttonStyle(.bordered)
                }
            }
        } else if ws.step == .repair {
            HStack(spacing: 10) {
                Text("Fix a card or an arrow, then:")
                    .foregroundStyle(.secondary)
                Button { ws.retest(in: graph) } label: {
                    Label("Test again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                Button("Skip for now") { ws.dontKnow() }
                    .buttonStyle(.bordered)
            }
        } else if ws.step == .reflect {
            HStack(spacing: 10) {
                TextField("What did you notice? Where does this show up in your own life? (optional)", text: $reflection)
                    .textFieldStyle(.roundedBorder)
                MicButton(text: $reflection)
                Stepper("How sure now: \(confidence)/5", value: $confidence, in: 1...5)
                    .fixedSize()
                Button("Done") {
                    ws.finishReflect(note: reflection, confidence: confidence)
                    reflection = ""
                }
                .buttonStyle(.borderedProminent)
            }
        } else {
            HStack(spacing: 10) {
                TextField("Ask Nova something about your graph", text: $question)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(send)
                MicButton(text: $question)
                Button("Ask", action: send)
                    .buttonStyle(.borderedProminent)
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty)
                if !ws.canTest(graph) {
                    Text(ws.whatsMissing(graph))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Or select a card and press Play.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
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

struct NovaAvatar: View {
    let speaking: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [.cyan, .indigo], center: .topLeading, startRadius: 4, endRadius: 60))
                .frame(width: 64, height: 64)
            Image(systemName: "sparkles")
                .font(.title)
                .foregroundStyle(.white)
            Circle()
                .stroke(Color.cyan.opacity(speaking ? 0.6 : 0), lineWidth: 4)
                .frame(width: 64, height: 64)
                .scaleEffect(pulse ? 1.3 : 1)
                .opacity(pulse ? 0 : 1)
        }
        .onChange(of: speaking, initial: true) { _, on in
            if on {
                withAnimation(.easeOut(duration: 1).repeatForever(autoreverses: false)) { pulse = true }
            } else {
                withAnimation(.default) { pulse = false }
            }
        }
    }
}
