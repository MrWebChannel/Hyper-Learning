import SwiftUI
import SwiftData

/// The Studio (v9 mock-ups, screens 5 to 7): stories, the scripts made from them, the prompt catalogue, and clips.
/// A story is told on camera (Stand & Deliver): a 2-minute take in standard 16:9, prompts burned in, transcribed and
/// signed on this Mac. No retakes. The four beats are Kole's; the app shows them as plain questions, never as an acronym.
struct StudioView: View {
    let bookId: String
    /// The PDFs of the chosen course, or nil for all courses.
    let courseBooks: Set<String>?
    let go: (Room) -> Void
    @Environment(\.modelContext) private var context
    @Query(sort: \StoryRecord.createdAt, order: .reverse) private var allStories: [StoryRecord]
    @Query private var books: [BookRecord]
    @Query(sort: \TakeRecord.createdAt, order: .reverse) private var takes: [TakeRecord]
    @Query private var allCards: [CardRecord]
    @Query private var allArrows: [ArrowRecord]
    @Query(sort: \ScriptRecord.createdAt) private var allScripts: [ScriptRecord]
    @Query(sort: \MediaRecord.createdAt, order: .reverse) private var allMedia: [MediaRecord]
    @Query(sort: \SelfCardRecord.createdAt, order: .reverse) private var selfCards: [SelfCardRecord]
    @Query private var madeBoards: [BoardRecord]
    @Query(sort: \ArrangementRecord.createdAt, order: .reverse) private var arrangements: [ArrangementRecord]
    @AppStorage("courseId") private var courseId = ""
    @AppStorage("studio.tab") private var tabRaw = StudioTab.stories.rawValue
    @AppStorage("media.filter") private var mediaFilter = "Movable"
    @AppStorage(Room.studio.boardKey) private var triedBoard = ""
    @AppStorage(Room.workshop.boardKey) private var workshopBoard = ""
    @AppStorage(Room.mirror.boardKey) private var mirrorBoard = ""
    @AppStorage(Room.office.boardKey) private var officeBoard = ""
    @AppStorage("workshop.board") private var workshopShowsBoard = false
    @AppStorage("mirror.tab") private var mirrorTab = "mirrors"
    @AppStorage("office.desk") private var officeDesk = OfficeDesk.work.rawValue
    @AppStorage("office.view") private var officeTab = OfficeTab.everything.rawValue
    /// A script another room asked for. Opened once.
    @AppStorage("studio.goto") private var goto = ""
    /// A board page over the Media tab: trying one out, or seeing it in all three rooms.
    @State private var boardPage: BoardPage?
    @State private var selectedId: String?
    /// The learner's own script that is open; nil is the standard one.
    @State private var scriptId: String?
    @State private var recording: (story: StoryRecord, plan: TakePlan, scriptId: String)?
    @State private var reviewingId: String?

    private var tab: StudioTab { StudioTab(rawValue: tabRaw) ?? .stories }
    private var stories: [StoryRecord] { allStories.filter { courseBooks?.contains($0.bookId) ?? true } }
    private var selected: StoryRecord? { stories.first { $0.id == selectedId } ?? stories.first }
    /// Scripts of the stories on show, and scripts whose story was deleted.
    private var scripts: [ScriptRecord] {
        let hidden = Set(allStories.map(\.id)).subtracting(stories.map(\.id))
        return allScripts.filter { !hidden.contains($0.storyId) }
    }
    private var media: [MediaRecord] {
        courseId.isEmpty ? allMedia : allMedia.filter { $0.courseId == courseId || $0.courseId.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoomHeader(room: .studio, title: heading) {
                if boardPage != nil { BackLink(text: "Back to Media") { boardPage = nil } }
                PillTabs(options: StudioTab.allCases, selection: Binding(get: { tab }, set: { tabRaw = $0.rawValue; boardPage = nil }),
                         label: { $0.title }, color: Theme.coral)
            }
            switch tab {
            case .stories: storiesTab
            case .scripts:
                ScriptsTab(scripts: scripts, stories: stories, takes: takes, media: allMedia, scriptId: $scriptId,
                           storyId: Binding(get: { selected?.id }, set: { selectedId = $0 }),
                           onEditStory: { tabRaw = StudioTab.stories.rawValue }, onNewStory: startFirstStory,
                           onNew: { newScript() }, onRecord: { startTake($0, script: $1) }, onReview: { reviewingId = $0 },
                           onPrompts: { tabRaw = StudioTab.prompts.rawValue }, onMedia: { showMedia("All") }, onBoards: { showMedia("Movable") })
            case .prompts: PromptsTab(scripts: scripts, onAdd: add)
            case .media:
                switch boardPage {
                case .trying: BoardsView(room: .studio)
                case .rooms(let b): BoardRooms(board: b) { open(b, in: $0) }
                case nil:
                    MediaTab(media: media, scripts: scripts, courseId: courseId, onAdd: add,
                             onTry: { triedBoard = $0.id; boardPage = .trying }, onOpen: { open($0, in: $1) }, onRooms: { boardPage = .rooms($0) })
                }
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(MockupScale())
        .background(Theme.paper)
        .onAppear { if !goto.isEmpty { scriptId = goto; goto = "" } }
        .overlay {
            if let r = recording {
                TakeRecorderView(story: r.story, plan: r.plan, scriptId: r.scriptId, onClose: { recording = nil },
                                 onSaved: { id in recording = nil; reviewingId = id })
                    .transition(.opacity)
            } else if let id = reviewingId, let take = takes.first(where: { $0.id == id }) {
                TakeReviewView(take: take) { reviewingId = nil }
                    .transition(.opacity)
            }
        }
    }

    // MARK: Stories

    private var storiesTab: some View {
        HStack(alignment: .top, spacing: 18) {
            storyList.frame(width: 276)
            if let s = selected {
                StoryEditor(story: s, bookTitle: title(of: s.bookId), takes: takes.filter { $0.storyId == s.id },
                            onDeliver: { startTake(s, script: nil) }, onReview: { reviewingId = $0 },
                            onScript: { makeScript(from: s) }, onDelete: { delete(s) })
                    .id(s.id)
                    .frame(maxWidth: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Tell a story").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                    Text("Take what you learned from a book and tell it as something that happened to you: what was going on, what got in the way, what you tried, and what happened.")
                        .font(.ui(15)).foregroundStyle(Theme.muted)
                    if bookId.isEmpty {
                        Text("Add a PDF in the Library first.").font(.ui(13)).foregroundStyle(Theme.muted)
                    } else {
                        Button("Start a story") { newStory() }.buttonStyle(FillButton(color: Theme.coral))
                    }
                }
                .modifier(WhiteCard())
            }
        }
    }

    private var storyList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Stories", color: Theme.coral)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(stories) { s in
                        StudioRow(title: s.title.isEmpty ? "Untitled story" : s.title, line: title(of: s.bookId),
                                  chip: nil, selected: s.id == selected?.id) { selectedId = s.id }
                    }
                }
            }
            Button("+ New story") { newStory() }
                .buttonStyle(FillButton(color: Theme.coral, wide: true))
                .disabled(bookId.isEmpty)
        }
        .modifier(WhiteCard(padding: 16, fillsHeight: true))
    }

    private func title(of id: String) -> String { books.first { $0.id == id }?.title ?? "a book" }

    private var heading: String {
        guard tab == .media else { return tab.heading }
        switch boardPage {
        case .trying: return Room.studio.boardQuestion
        case .rooms: return "One graphic, opened in three rooms"
        case nil: return mediaFilter == "Movable" ? "Graphics with pieces to move" : tab.heading
        }
    }

    // MARK: Actions

    private func showMedia(_ filter: String) {
        mediaFilter = filter
        boardPage = nil
        tabRaw = StudioTab.media.rawValue
    }

    /// Goes to a room with this board open.
    private func open(_ b: BoardGraphic, in room: Room) {
        switch room {
        case .workshop: workshopBoard = b.id; workshopShowsBoard = true
        case .mirror: mirrorBoard = b.id; mirrorTab = "boards"
        case .office: officeBoard = b.id; officeDesk = OfficeDesk.work.rawValue; officeTab = OfficeTab.boards.rawValue
        default: return
        }
        go(room)
    }

    /// The pieces of the last try of each board in the Studio, for the names and lines on them.
    private var tries: [String: [BoardPiece]] {
        var out: [String: [BoardPiece]] = [:]
        for a in arrangements where a.roomRaw == Room.studio.rawValue && out[a.boardId] == nil { out[a.boardId] = a.pieces }
        return out
    }

    /// A new take: a new perspective and connection, with the opener, curveball and gesture picked now.
    private func startTake(_ s: StoryRecord, script: ScriptRecord?) {
        let kept = selfCards.filter { $0.statusRaw == "kept" }
        let beliefs = (kept.filter(\.isCore) + kept.filter { !$0.isCore }).map(\.text)
        let plan = TakePlan.make(story: s, cards: allCards, arrows: allArrows, previous: takes,
                                 script: script?.steps, media: allMedia, beliefs: beliefs,
                                 boards: madeBoards.map(\.graphic) + BoardGraphic.builtIn, tries: tries)
        recording = (s, plan, script?.id ?? "")
        EventLog.append("take_opened", detail: "\(s.id) \(plan.perspective.rawValue) \(script?.id ?? "standard")", bookId: s.bookId, in: context)
    }

    private func newStory() {
        guard !bookId.isEmpty else { return }
        let s = StoryRecord(bookId: bookId)
        context.insert(s)
        try? context.save()
        selectedId = s.id
        EventLog.append("story_started", detail: s.id, bookId: bookId, in: context)
    }

    private func startFirstStory() {
        tabRaw = StudioTab.stories.rawValue
        if stories.isEmpty { newStory() }
    }

    private func delete(_ s: StoryRecord) {
        EventLog.append("story_deleted", detail: s.title, bookId: s.bookId, in: context)
        context.delete(s)
        try? context.save()
        selectedId = nil
    }

    private func makeScript(from s: StoryRecord) {
        selectedId = s.id
        if let mine = allScripts.first(where: { $0.storyId == s.id }) { scriptId = mine.id } else { newScript() }
        tabRaw = StudioTab.scripts.rawValue
    }

    /// The learner's own copy of the standard script, for the story that is open.
    @discardableResult
    private func newScript() -> ScriptRecord {
        let name = selected.map { $0.title.isEmpty ? "Untitled story" : $0.title } ?? "New script"
        let same = allScripts.filter { $0.title == name || $0.title.hasPrefix(name + " ") }.count
        let s = ScriptRecord(title: same == 0 ? name : "\(name) \(same + 1)", storyId: selected?.id ?? "", steps: ScriptText.standard)
        context.insert(s)
        try? context.save()
        scriptId = s.id
        EventLog.append("script_made", detail: s.title, bookId: selected?.bookId ?? "", in: context)
        return s
    }

    /// Adds a prompt or a clip to the end of a script (a new one if nil), and shows it there.
    private func add(_ step: ScriptStep, to script: ScriptRecord?) {
        let s = script ?? newScript()
        s.steps.append(step)
        try? context.save()
        EventLog.append("script_step_added", detail: "\(s.title): \(step.text)", bookId: "", in: context)
        scriptId = s.id
        if let own = stories.first(where: { $0.id == s.storyId }) { selectedId = own.id }
        tabRaw = StudioTab.scripts.rawValue
    }
}

private enum BoardPage: Equatable {
    case trying
    case rooms(BoardGraphic)
}

private enum StudioTab: String, CaseIterable {
    case stories, scripts, prompts, media
    var title: String { rawValue.capitalized }
    var heading: String {
        switch self {
        case .stories: return "Tell what you learned as a story"
        case .scripts: return "Turn a story into a script"
        case .prompts: return "Build a prompt, or take one from the catalogue"
        case .media: return "Recorded audio and video, ready to play"
        }
    }
}

/// A row in the Studio's left-hand lists.
struct StudioRow: View {
    let title: String
    let line: String
    let chip: (text: String, kind: ChipKind)?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                HStack {
                    Text(line).font(.ui(13)).foregroundStyle(Theme.muted).lineLimit(1)
                    Spacer(minLength: 4)
                    if let chip { Chip(chip.text, chip.kind) }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color(hex: 0xFDE9E3) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Add to a script": pick one of yours, or start a new one.
struct AddToScript<L: View>: View {
    let scripts: [ScriptRecord]
    let pick: (ScriptRecord?) -> Void
    @ViewBuilder let label: () -> L

    var body: some View {
        Menu {
            ForEach(scripts) { s in Button(s.title) { pick(s) } }
            Button { pick(nil) } label: { Label("A new script", systemImage: "plus") }
        } label: { label() }
    }
}

// MARK: - One story

private struct StoryEditor: View {
    @Bindable var story: StoryRecord
    let bookTitle: String
    let takes: [TakeRecord]
    let onDeliver: () -> Void
    let onReview: (String) -> Void
    let onScript: () -> Void
    let onDelete: () -> Void
    @Environment(\.modelContext) private var context
    @Query private var allCards: [CardRecord]
    @Query private var allArrows: [ArrowRecord]

    private var cards: [CardRecord] { allCards.filter { $0.bookId == story.bookId }.sorted { $0.text < $1.text } }
    private func name(_ id: String) -> String { cards.first { $0.id == id }?.text ?? "" }

    /// The arrow in the learner's graph that the "if I..., then..." points at, if there is one.
    private var graphArrow: ArrowRecord? {
        allArrows.first { $0.bookId == story.bookId && $0.fromCardId == story.expectFromCardId && $0.toCardId == story.expectToCardId }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    TextField("Give your story a title", text: $story.title)
                        .textFieldStyle(.plain).font(Theme.serif(22)).foregroundStyle(Theme.ink)
                    Spacer()
                    Button("Its script", action: onScript).buttonStyle(FillButton.quiet)
                        .help("Choose the prompts and clips for this story's takes.")
                    Button("\u{25CF} Record a take") { onDeliver() }
                        .buttonStyle(FillButton(color: Theme.coral))
                        .help("Two minutes on camera. No retakes: each new take is a new perspective.")
                }
                Text("From \(bookTitle). Tell it as something that happened to you, using what the book taught you.")
                    .font(.ui(14)).foregroundStyle(Theme.muted)

                beat(1, "What was going on?", "Set the scene: where you were, who was there, what was at stake.", $story.situation)
                beat(2, "What got in the way?", "The problem, the tension, the thing that made it hard.", $story.obstacle)

                VStack(alignment: .leading, spacing: 10) {
                    beat(3, "What did you try, and what did you expect?", "If I\u{2026}, then\u{2026}", $story.attempt)
                    hypothesis
                }

                beat(4, "What actually happened?", "The outcome, and what you noticed.", $story.outcome)
                outcomeCheck

                takeList

                VStack(alignment: .leading, spacing: 8) {
                    FoundationTagsEditor(text: story.tagText, tagsRaw: $story.tagsRaw, suggestedRaw: $story.suggestedTagsRaw) { note in
                        EventLog.append("story_tagged", detail: note, bookId: story.bookId, in: context)
                    }
                    Text("What you did in the story counts in the Office, next to what you value and what you argue.")
                        .font(.ui(12)).foregroundStyle(Theme.muted)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))

                Button(role: .destructive) { onDelete() } label: { Label("Delete story", systemImage: "trash") }
                    .foregroundStyle(Theme.coral)
            }
            .padding(.bottom, 20)
            .frame(maxWidth: 940, alignment: .leading)
        }
    }

    private func beat(_ n: Int, _ question: String, _ hint: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(n)").font(.ui(14, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Circle().fill(Theme.coral))
                Text(question).font(.ui(18, weight: .bold)).foregroundStyle(Theme.ink)
            }
            HStack(alignment: .top, spacing: 8) {
                TextField(hint, text: text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(3...8)
                    .font(.ui(16))
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                MicButton(text: text)
            }
        }
    }

    // MARK: Takes

    @ViewBuilder private var takeList: some View {
        if !takes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your takes").font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
                ForEach(takes) { t in
                    Button { onReview(t.id) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "video.fill").foregroundStyle(Theme.coral)
                            Text(t.perspective.label).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
                            Text(t.createdAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.ui(12)).foregroundStyle(Theme.muted)
                            Spacer()
                            Text("Review").font(Theme.label(12)).foregroundStyle(Theme.teal)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                    }
                    .buttonStyle(.plain)
                }
                Text("Each new take is told from a new perspective. There are no retakes.")
                    .font(.ui(12)).foregroundStyle(Theme.muted)
            }
        }
    }

    // MARK: If I..., then... as a link in the graph

    private var hypothesis: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Which link in your graph is this \u{201C}if I\u{2026}, then\u{2026}\u{201D}?")
                .font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
            if cards.count < 2 {
                Text("Make at least two thoughts for this book in the Workshop, then come back to link your story to them.")
                    .font(.ui(13)).foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 10) {
                    cardMenu(story.expectFromCardId, placeholder: "If I do\u{2026}") { story.expectFromCardId = $0 }
                    Menu {
                        Button("raises") { story.expectEffect = .raises }
                        Button("lowers") { story.expectEffect = .lowers }
                    } label: {
                        Text(story.expectEffect == .raises ? "+ raises" : "\u{2212} lowers")
                            .font(.ui(13, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(story.expectEffect == .raises ? Theme.teal : Theme.coral))
                    }
                    .fixedSize()
                    cardMenu(story.expectToCardId, placeholder: "then\u{2026}") { story.expectToCardId = $0 }
                }
                if !story.expectFromCardId.isEmpty && !story.expectToCardId.isEmpty {
                    graphCheck
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.tealPale.opacity(0.5)))
    }

    private func cardMenu(_ id: String, placeholder: String, pick: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(cards) { c in Button(c.text) { pick(c.id) } }
        } label: {
            Text(id.isEmpty ? placeholder : name(id))
                .font(.ui(13, weight: .bold)).lineLimit(1)
                .foregroundStyle(id.isEmpty ? Theme.muted : Theme.ink)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(Color.white))
        }
        .fixedSize()
    }

    /// Does the graph already argue this? Agree, disagree, or not there yet (and offer to add it as a hunch).
    @ViewBuilder private var graphCheck: some View {
        if let a = graphArrow {
            if a.effect == story.expectEffect {
                Label("Your graph agrees: \(name(a.fromCardId)) \(a.effect.label.lowercased()) \(name(a.toCardId)) (\(a.strength.label.lowercased())).",
                      systemImage: "checkmark.circle.fill")
                    .font(.ui(13)).foregroundStyle(Theme.teal)
            } else {
                Label("Your graph says the opposite: \(name(a.fromCardId)) \(a.effect.label.lowercased()) \(name(a.toCardId)).",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.ui(13)).foregroundStyle(Theme.coral)
            }
        } else {
            HStack {
                Text("This link isn't in your graph yet.").font(.ui(13)).foregroundStyle(Theme.muted)
                Button("Add it to my graph as a hunch") { addArrow() }
                    .buttonStyle(ChipStyle(selected: false))
            }
        }
    }

    private func addArrow() {
        let a = ArrowRecord(bookId: story.bookId, from: story.expectFromCardId, to: story.expectToCardId, page: 0)
        a.effect = story.expectEffect
        context.insert(a)
        try? context.save()
        EventLog.append("arrow_added_from_story", detail: "\(name(a.fromCardId)) \(a.effect.label) \(name(a.toCardId))",
                        bookId: story.bookId, in: context)
    }

    // MARK: Did it happen as expected?

    private var outcomeCheck: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Did it happen the way you expected?").font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                ForEach(["yes", "partly", "no"], id: \.self) { value in
                    Button(value.capitalized) {
                        story.matchedRaw = story.matchedRaw == value ? "" : value
                        EventLog.append("story_outcome", detail: value, bookId: story.bookId, in: context)
                    }
                    .buttonStyle(ChipStyle(selected: story.matchedRaw == value))
                }
            }
            if story.matchedRaw == "no", graphArrow != nil {
                Text("Then your story and your graph disagree about this link. \(Agent.name) will ask you about it in the Office.")
                    .font(.ui(12)).foregroundStyle(Theme.coral)
            }
        }
    }
}

/// Coral pill buttons for the Studio.
struct CoralButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(14))
            .padding(.horizontal, 16).padding(.vertical, 9)
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.coral))
            .opacity(!isEnabled ? 0.4 : (configuration.isPressed ? 0.75 : 1))
    }
}
