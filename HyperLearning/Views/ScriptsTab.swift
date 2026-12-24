import SwiftUI
import SwiftData

/// Scripts (v9 mock-ups, screen 5): the steps of a take in order, the story behind them, and the takes made from them.
struct ScriptsTab: View {
    let scripts: [ScriptRecord]
    let stories: [StoryRecord]
    let takes: [TakeRecord]
    let media: [MediaRecord]
    /// The open script; nil is the standard one, which can't be changed.
    @Binding var scriptId: String?
    /// The story to tell with it.
    @Binding var storyId: String?
    let onEditStory: () -> Void
    let onNewStory: () -> Void
    let onNew: () -> Void
    let onRecord: (StoryRecord, ScriptRecord?) -> Void
    let onReview: (String) -> Void
    let onPrompts: () -> Void
    let onMedia: () -> Void
    let onBoards: () -> Void
    @Environment(\.modelContext) private var context
    @Query private var boards: [BoardRecord]
    @State private var deleting = false

    private var script: ScriptRecord? { scripts.first { $0.id == scriptId } }
    private var steps: [ScriptStep] { script?.steps ?? ScriptText.standard }
    /// A script belongs to one story. The standard one tells whichever story is chosen.
    private var story: StoryRecord? {
        if let s = script, let own = stories.first(where: { $0.id == s.storyId }) { return own }
        return stories.first { $0.id == storyId } ?? stories.first
    }
    /// Takes of this script, oldest first.
    private var mine: [TakeRecord] {
        let id = script?.id ?? ""
        return takes.filter { $0.scriptId == id && $0.storyId == story?.id }.sorted { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            list.frame(width: 276)
            timeline.frame(maxWidth: .infinity)
            VStack(spacing: 14) {
                storyPanel
                takesPanel
            }
            .frame(width: 320)
        }
        .alert("Delete this script?", isPresented: $deleting) {
            Button("Delete", role: .destructive) { deleteScript() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its story, clips and takes stay.")
        }
    }

    // MARK: The scripts

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Scripts", color: Theme.coral)
            ScrollView {
                VStack(spacing: 4) {
                    StudioRow(title: "Tell it in two minutes", line: "\(ScriptText.standard.count) steps", chip: ("On by default", .on),
                              selected: script == nil) { scriptId = nil }
                    ForEach(scripts) { s in
                        let n = s.steps.count
                        StudioRow(title: s.title, line: "\(n) step\(n == 1 ? "" : "s")", chip: ("Mine", .mine), selected: s.id == script?.id) {
                            scriptId = s.id
                        }
                    }
                }
            }
            Button("+ New script", action: onNew).buttonStyle(FillButton(color: Theme.coral, wide: true))
        }
        .modifier(WhiteCard(padding: 16, fillsHeight: true))
    }

    // MARK: The steps

    private var timeline: some View {
        let list = steps
        let starts = ScriptText.starts(list)
        let total = ScriptText.total(list)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                if let s = script {
                    TextField("Name this script", text: Binding(get: { s.title }, set: { s.title = $0 }))
                        .textFieldStyle(.plain).font(Theme.serif(21)).foregroundStyle(Theme.ink)
                } else {
                    Text("Tell it in two minutes").font(Theme.serif(21)).foregroundStyle(Theme.ink)
                }
                Spacer(minLength: 8)
                Text(total > ScriptText.limit ? "\(ScriptText.clock(total)) in total. A take stops at 2:00." : "\(ScriptText.clock(total)) in total")
                    .font(.ui(14)).foregroundStyle(total > ScriptText.limit ? Theme.coral : Theme.muted)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, step in
                        row(step, start: starts[i], isLast: i == list.count - 1)
                    }
                    footer.padding(.leading, 90)
                }
                .padding(.bottom, 18)
            }
        }
    }

    private func row(_ step: ScriptStep, start: Int, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(ScriptText.clock(start)).font(.ui(14, weight: .bold)).foregroundStyle(Theme.muted)
                .frame(width: 48, alignment: .trailing).padding(.top, 14)
            VStack(spacing: 0) {
                Circle().fill(color(step)).frame(width: 14, height: 14).padding(.top, 16)
                if !isLast { Rectangle().fill(Theme.rule).frame(width: 2).frame(maxHeight: .infinity) }
            }
            .frame(width: 14)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    SmallCaps(step.kind.label, color: color(step))
                    Text(step.text).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(detail(step)).font(.ui(13)).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Text(ScriptText.clock(step.seconds)).font(.ui(14)).foregroundStyle(Theme.muted)
                if script != nil { stepMenu(step) }
            }
            .padding(.horizontal, 15).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
            .padding(.bottom, 9)
            .draggable(step.id)
            .dropDestination(for: String.self) { ids, _ in
                guard script != nil, let id = ids.first, steps.contains(where: { $0.id == id }) else { return false }
                change { ScriptText.move(id, before: step.id, in: $0) }
                return true
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func stepMenu(_ step: ScriptStep) -> some View {
        let at = steps.firstIndex { $0.id == step.id } ?? 0
        let first = steps.first?.kind == .opener ? 1 : 0
        return Menu {
            if step.kind == .opener {
                Text("Every take opens with a surprise gesture")
            } else {
                if at > first { Button("Move up") { change { ScriptText.move(step.id, before: $0[at - 1].id, in: $0) } } }
                if at + 1 < steps.count { Button("Move down") { change { ScriptText.move(step.id, before: $0[at + 1].id, in: $0) } } }
            }
            if step.kind != .clip {
                Button("5 seconds longer") { edit(step.id) { $0.seconds = min(ScriptText.limit, $0.seconds + 5) } }
                if step.seconds > 5 { Button("5 seconds shorter") { edit(step.id) { $0.seconds = max(5, $0.seconds - 5) } } }
            }
            if step.kind != .opener {
                Button("Remove", role: .destructive) { change { $0.filter { $0.id != step.id } } }
            }
        } label: {
            Image(systemName: "line.3.horizontal").font(.system(size: 14)).foregroundStyle(Theme.muted)
                .frame(width: 26, height: 30).contentShape(Rectangle())
        }
        .fixedSize()
        .accessibilityLabel("Change this step")
    }

    @ViewBuilder private var footer: some View {
        if script == nil {
            HStack {
                Text("This one comes with the app. Make your own to change it.").font(.ui(13)).foregroundStyle(Theme.muted)
                Spacer(minLength: 8)
                Button("Make my own copy", action: onNew).buttonStyle(FillButton.quiet)
            }
        } else {
            FlowRow(spacing: 14) {
                Button("+ Add a prompt", action: onPrompts)
                Button("+ Add a clip", action: onMedia)
                Button("+ Add a board", action: onBoards)
                if !steps.contains(where: { $0.kind == .zuzu }) {
                    Button("+ \(Agent.name)'s question") {
                        change { $0 + [ScriptStep(kind: .zuzu, text: "One question you have not seen", seconds: 20)] }
                    }
                }
                Button("Delete script") { deleting = true }
            }
            .buttonStyle(.plain)
            .font(.ui(14, weight: .bold)).foregroundStyle(Theme.quietInk)
            .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: 0xCFC7B8), style: StrokeStyle(lineWidth: 2, dash: [7, 6])))
        }
    }

    private func color(_ step: ScriptStep) -> Color {
        switch step.kind {
        case .opener, .gesture: return Theme.gold
        case .say: return Theme.coral
        case .clip: return Theme.teal
        case .zuzu: return Theme.violet
        case .board: return Theme.coralInk
        }
    }

    private func detail(_ step: ScriptStep) -> String {
        switch step.kind {
        case .opener: return "Picked when you press Start"
        case .zuzu: return "Taken from your weakest connection"
        case .board:
            let all = boards.map(\.graphic) + BoardGraphic.builtIn
            guard let b = all.first(where: { $0.id == step.mediaId }) else { return "This board was deleted, so the take skips it" }
            return "Board: \(b.title). \(Agent.name) picks up to \(BoardCue.picks) pieces and asks how and why"
        case .clip:
            guard media.contains(where: { $0.id == step.mediaId }) else { return "This clip was removed, so the take skips it" }
            return step.askText.isEmpty ? "From Media" : "From Media. Stops at \(ScriptText.clock(Int(step.askAt))) to ask: \(step.askText)"
        case .gesture: return step.cue.isEmpty ? "Hold both hands where the camera sees them" : "Cue: \(step.cue)"
        case .say:
            if let role = step.role {
                let note = story.map { notes(role, in: $0) } ?? ""
                return note.isEmpty ? "Cue from your graph, until you write this part of the story" : "Cue: \(TakePlan.cueWords(note))"
            }
            if !step.cue.isEmpty { return "Cue: \(step.cue)" }
            if step.fill.isEmpty { return "Cue: \(TakePlan.promptCue(step.text))" }
            return "Blanks filled from your " + step.fill.split(separator: ",").joined(separator: " and ") + " when you start"
        }
    }

    private func notes(_ role: TakeRole, in s: StoryRecord) -> String {
        switch role {
        case .situation: return s.situation
        case .obstacle: return s.obstacle
        case .change: return s.attempt
        case .outcome: return s.outcome
        default: return ""
        }
    }

    // MARK: The story and its takes

    private var storyPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("The story behind it", color: Theme.coral)
            if let s = story {
                Menu {
                    ForEach(stories) { o in Button(name(o)) { choose(o) } }
                } label: {
                    HStack(spacing: 6) {
                        Text(name(s)).font(Theme.serif(17)).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                        Image(systemName: "arrowtriangle.down.fill").font(.system(size: 7)).foregroundStyle(Theme.muted)
                    }
                }
                part("What was going on", s.situation)
                part("What got in the way", s.obstacle)
                part("What I tried", s.attempt)
                part("What happened", s.outcome)
                Button("Edit the story") { storyId = s.id; onEditStory() }.buttonStyle(FillButton.quiet)
            } else {
                Text("A script needs a story to tell.").font(.ui(14)).foregroundStyle(Theme.muted)
                Button("Start a story", action: onNewStory).buttonStyle(FillButton.quiet)
            }
        }
        .modifier(WhiteCard())
    }

    private func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
            Text(text.isEmpty ? "Not written yet" : text).font(.ui(13.5)).foregroundStyle(text.isEmpty ? Theme.muted : Color(hex: 0x4B5563)).lineLimit(3)
        }
    }

    private var takesPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            SmallCaps("Takes from this script")
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if mine.isEmpty { Text("None yet").font(.ui(13.5)).foregroundStyle(Theme.muted) }
                    ForEach(Array(mine.enumerated()), id: \.element.id) { i, t in
                        Button { onReview(t.id) } label: {
                            HStack(spacing: 0) {
                                Text("Take \(i + 1)").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink)
                                Text(", \(t.perspective.label.lowercased()), \(ScriptText.clock(Int(t.duration.rounded())))")
                                    .font(.ui(13.5)).foregroundStyle(Theme.ink).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let s = story {
                Button("\u{25CF} Record take \(mine.count + 1)") { onRecord(s, script) }
                    .buttonStyle(FillButton(color: Theme.coral, wide: true))
            }
        }
        .modifier(WhiteCard(fillsHeight: true))
    }

    private func name(_ s: StoryRecord) -> String { s.title.isEmpty ? "Untitled story" : s.title }

    // MARK: Changes

    private func choose(_ s: StoryRecord) {
        storyId = s.id
        script?.storyId = s.id
        try? context.save()
    }

    private func change(_ f: ([ScriptStep]) -> [ScriptStep]) {
        guard let s = script else { return }
        s.steps = f(s.steps)
        try? context.save()
    }

    private func edit(_ id: String, _ f: (inout ScriptStep) -> Void) {
        change { list in
            var out = list
            if let i = out.firstIndex(where: { $0.id == id }) { f(&out[i]) }
            return out
        }
    }

    private func deleteScript() {
        guard let s = script else { return }
        EventLog.append("script_deleted", detail: s.title, bookId: "", in: context)
        scriptId = nil
        context.delete(s)
        try? context.save()
    }
}
