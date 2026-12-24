import SwiftUI
import SwiftData

/// Prompts (v9 mock-ups, screen 6): build your own on the left, take one from the catalogue on the right.
struct PromptsTab: View {
    let scripts: [ScriptRecord]
    let onAdd: (ScriptStep, ScriptRecord?) -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \PromptRecord.createdAt, order: .reverse) private var mine: [PromptRecord]
    @Query(sort: \BoardRecord.createdAt, order: .reverse) private var madeBoards: [BoardRecord]
    @State private var boardId = BoardGraphic.builtIn[0].id
    @State private var kind: StepKind = .say
    @State private var topic: Prompt.Topic = .story
    @State private var text = "If I ___, then ___, because ___"
    @State private var fromGraph = true
    @State private var fromMirror = true
    @State private var cue = "If I\u{2026} then\u{2026} because\u{2026}"
    @State private var seconds = 30
    @State private var search = ""
    @State private var filter = "All"

    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanCue: String { cue.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var boards: [BoardGraphic] { madeBoards.map(\.graphic) + BoardGraphic.builtIn }
    private var board: BoardGraphic { boards.first { $0.id == boardId } ?? BoardGraphic.builtIn[0] }
    private var fill: String {
        guard kind != .board, text.contains(PromptFill.blank) else { return "" }
        return [fromGraph ? "graph" : "", fromMirror ? "mirror" : ""].filter { !$0.isEmpty }.joined(separator: ",")
    }

    private var all: [Prompt] { mine.map(\.prompt) + Prompt.builtIn }
    private var shown: [Prompt] {
        let words = search.trimmingCharacters(in: .whitespaces).lowercased()
        return all.filter { p in
            (filter == "All" || (filter == "Mine" ? p.mine : p.topic.rawValue == filter))
                && (words.isEmpty || p.text.lowercased().contains(words))
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            builder.frame(maxWidth: 640)
            catalogue.frame(maxWidth: .infinity)
        }
    }

    // MARK: The builder

    private var builder: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SmallCaps("Prompt builder", color: Theme.coral)
                group("What should you do?") {
                    choice("Say", kind == .say) { choose(.say) }
                    choice("Gesture", kind == .gesture) { choose(.gesture) }
                    choice("Move a piece", kind == .board) { choose(.board) }
                }
                VStack(alignment: .leading, spacing: 7) {
                    SmallCaps(kind == .board ? "Write what to arrange" : "Write it, with blanks")
                    HStack(alignment: .top) {
                        TextField("What did you try?", text: $text, axis: .vertical)
                            .textFieldStyle(.plain).font(Theme.serif(20)).foregroundStyle(Theme.ink).lineLimit(2...4)
                        if kind != .board {
                            Button("+ Blank") { text += (text.isEmpty || text.hasSuffix(" ") ? "" : " ") + PromptFill.blank }
                                .buttonStyle(FillButton(color: Color(hex: 0xFDE9E3), text: Theme.coral))
                        }
                    }
                    .padding(14)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.rule, lineWidth: 1.5))
                }
                if kind == .board {
                    group("Board") {
                        Menu {
                            ForEach(boards) { b in Button(b.title) { boardId = b.id } }
                        } label: {
                            Text("\(board.title) \u{25BE}").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink)
                                .padding(.horizontal, 15).padding(.vertical, 9).background(RoundedRectangle(cornerRadius: 12).fill(Theme.quiet))
                        }
                        .fixedSize()
                        Text("\(Agent.name) then picks up to \(BoardCue.picks) pieces and asks how and why.").font(.ui(13)).foregroundStyle(Theme.muted)
                    }
                } else if text.contains(PromptFill.blank) {
                    group("Fill the blanks from") {
                        choice("My graph", fromGraph) { fromGraph.toggle() }
                        choice("My mirrors", fromMirror) { fromMirror.toggle() }
                        choice("Leave empty", !fromGraph && !fromMirror) { fromGraph = false; fromMirror = false }
                    }
                }
                VStack(alignment: .leading, spacing: 7) {
                    SmallCaps("Cue words on screen")
                    TextField("Leave empty to use the prompt itself", text: $cue)
                        .textFieldStyle(.plain).font(.ui(15)).foregroundStyle(Theme.ink)
                        .padding(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.rule, lineWidth: 1.5))
                }
                HStack(alignment: .top, spacing: 26) {
                    group("Time") { ForEach(kind == .board ? [60, 90, 120] : [15, 30, 60], id: \.self) { n in choice("\(n) s", seconds == n) { seconds = n } } }
                    group("Shelf") { ForEach(Prompt.Topic.allCases, id: \.self) { t in choice(t.rawValue, topic == t) { topic = t } } }
                }
                SmallCaps("How it looks")
                HStack(alignment: .bottom, spacing: 18) {
                    TakePicture(cue: cleanCue.isEmpty ? TakePlan.promptCue(clean) : cleanCue)
                        .frame(height: 200).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 9) {
                        Text("In a take, click the banner to read the full sentence.").font(.ui(13)).foregroundStyle(Theme.muted)
                        Button("Save to my prompts") { save() }
                            .buttonStyle(FillButton(color: Theme.coral, wide: true)).disabled(clean.isEmpty)
                    }
                    .frame(width: 226)
                }
            }
        }
        .modifier(WhiteCard(padding: 20, fillsHeight: true))
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            SmallCaps(title)
            HStack(spacing: 7) { content() }
        }
    }

    private func choice(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(ChoiceButton(on: on, color: Theme.coral))
    }

    // MARK: The catalogue

    private var catalogue: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SmallCaps("Prompt catalogue", color: Theme.coral)
                Spacer()
                Text("\(shown.count) prompt\(shown.count == 1 ? "" : "s")").font(.ui(13.5)).foregroundStyle(Theme.muted)
            }
            TextField("Search prompts", text: $search)
                .textFieldStyle(.plain).font(.ui(14.5)).foregroundStyle(Theme.ink)
                .padding(.horizontal, 15).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
            HStack(spacing: 7) {
                ForEach(["All"] + Prompt.Topic.allCases.map(\.rawValue) + ["Mine"], id: \.self) { f in
                    Button(f) { filter = f }.buttonStyle(ChoiceButton(on: filter == f, color: Theme.ink))
                }
            }
            ScrollView {
                VStack(spacing: 9) {
                    if shown.isEmpty {
                        Text(filter == "Mine" && mine.isEmpty ? "Prompts you build are kept here." : "No prompt has those words.")
                            .font(.ui(14)).foregroundStyle(Theme.muted).padding(.top, 10)
                    }
                    ForEach(shown) { p in row(p) }
                }
                .padding(.bottom, 14)
            }
        }
    }

    private func row(_ p: Prompt) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(p.text).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
                Text("\(p.kind.label), \(p.topic.rawValue.lowercased()), \(p.seconds) s").font(.ui(13)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            Chip(p.mine ? "Mine" : "On by default", p.mine ? .mine : .on)
            AddToScript(scripts: scripts, pick: { onAdd(p.step, $0) }) {
                Text("+").font(.ui(20, weight: .bold)).foregroundStyle(Theme.coral).frame(width: 26, height: 30).contentShape(Rectangle())
            }
            .fixedSize()
            .accessibilityLabel("Add to a script")
        }
        .padding(.horizontal, 13).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .contextMenu {
            if p.mine { Button(role: .destructive) { delete(p) } label: { Label("Delete this prompt", systemImage: "trash") } }
        }
    }

    /// Each kind starts with a time that suits it. A board has no blanks, so the example with blanks goes.
    private func choose(_ k: StepKind) {
        if (k == .board) != (kind == .board) {
            seconds = k == .board ? 90 : 30
            topic = k == .board ? .move : .story
            if k == .board && text.contains(PromptFill.blank) { text = ""; cue = "" }
        }
        kind = k
    }

    private func save() {
        context.insert(PromptRecord(kind: kind, topic: topic, text: clean, cue: cleanCue, fill: fill, seconds: seconds,
                                    boardId: kind == .board ? board.id : ""))
        try? context.save()
        EventLog.append("prompt_made", detail: clean, bookId: "", in: context)
        search = ""
        filter = "Mine"
        text = ""
        cue = ""
    }

    private func delete(_ p: Prompt) {
        guard let r = mine.first(where: { $0.id == p.id }) else { return }
        EventLog.append("prompt_deleted", detail: r.text, bookId: "", in: context)
        context.delete(r)
        try? context.save()
    }
}

/// A choice among a few: filled when it's on.
struct ChoiceButton: ButtonStyle {
    let on: Bool
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(13, weight: .bold)).lineLimit(1)
            .foregroundStyle(on ? Color.white : Theme.ink)
            .padding(.horizontal, 13).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10).fill(on ? color : Theme.quiet))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
