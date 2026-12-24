import SwiftUI
import SwiftData

/// The Studio: build a story from what you learned, link its "if I..., then..." to your graph,
/// say what happened, and deliver it on camera (Stand & Deliver): a 2-minute take in standard 16:9, recorded with the
/// Mac's camera, a webcam or an iPhone, prompts burned in, transcribed and signed on this Mac. No retakes.
/// The four beats are Kole's; the app shows them as plain questions, never as an acronym.
struct StudioView: View {
    let bookId: String
    /// The PDFs of the chosen course, or nil for all courses.
    let courseBooks: Set<String>?
    @Environment(\.modelContext) private var context
    @Query(sort: \StoryRecord.createdAt, order: .reverse) private var allStories: [StoryRecord]
    @Query private var books: [BookRecord]
    @State private var selectedId: String?
    @Query(sort: \TakeRecord.createdAt, order: .reverse) private var takes: [TakeRecord]
    @Query private var allCards: [CardRecord]
    @Query private var allArrows: [ArrowRecord]
    @State private var recording: (story: StoryRecord, plan: TakePlan)?
    @State private var reviewingId: String?

    private var stories: [StoryRecord] { allStories.filter { courseBooks?.contains($0.bookId) ?? true } }
    private var selected: StoryRecord? { stories.first { $0.id == selectedId } ?? stories.first }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            storyList
                .frame(width: 280)
                .background(Color.white)
            Divider()
            Group {
                if let s = selected {
                    StoryEditor(story: s, bookTitle: title(of: s.bookId), takes: takes.filter { $0.storyId == s.id },
                                onDeliver: { startTake(s) }, onReview: { reviewingId = $0 },
                                onDelete: { delete(s) })
                        .id(s.id)
                } else {
                    VStack(spacing: 14) {
                        Image(systemName: "play.rectangle.fill").font(.system(size: 54)).foregroundStyle(Theme.coral)
                        Text("Tell a story").font(Theme.serif(34)).foregroundStyle(Theme.ink)
                        Text("Take what you learned from a book and tell it as something that happened to you: what was going on, what got in the way, what you tried, and what happened.")
                            .font(.system(size: 16)).multilineTextAlignment(.center).foregroundStyle(Theme.muted)
                            .frame(maxWidth: 520)
                        Button("Start a story") { newStory() }.buttonStyle(CoralButton())
                            .disabled(bookId.isEmpty)
                        if bookId.isEmpty {
                            Text("Add a book in the Library first.").font(.system(size: 13)).foregroundStyle(Theme.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.paper)
        .overlay {
            if let r = recording {
                TakeRecorderView(story: r.story, plan: r.plan, onClose: { recording = nil },
                                 onSaved: { id in recording = nil; reviewingId = id })
                    .transition(.opacity)
            } else if let id = reviewingId, let take = takes.first(where: { $0.id == id }) {
                TakeReviewView(take: take) { reviewingId = nil }
                    .transition(.opacity)
            }
        }
    }

    private var storyList: some View {
        VStack(alignment: .leading, spacing: 12) {
            SmallCaps("Studio", color: Theme.coral)
            Text("Your stories").font(Theme.serif(26)).foregroundStyle(Theme.ink)
            Button { newStory() } label: { Label("New story", systemImage: "plus") }
                .buttonStyle(CoralButton())
                .disabled(bookId.isEmpty)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(stories) { s in
                        Button { selectedId = s.id } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s.title.isEmpty ? "Untitled story" : s.title)
                                    .font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(2)
                                Text(title(of: s.bookId)).font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(1)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10)
                                .fill(s.id == selected?.id ? Theme.coral.opacity(0.12) : Color.clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(20)
    }

    private func title(of id: String) -> String { books.first { $0.id == id }?.title ?? "a book" }

    /// A new take: a new perspective and connection, with the opener, curveball and gesture picked now.
    private func startTake(_ s: StoryRecord) {
        let plan = TakePlan.make(story: s, cards: allCards, arrows: allArrows, previous: takes)
        recording = (s, plan)
        EventLog.append("take_opened", detail: "\(s.id) \(plan.perspective.rawValue)", bookId: s.bookId, in: context)
    }

    private func newStory() {
        guard !bookId.isEmpty else { return }
        let s = StoryRecord(bookId: bookId)
        context.insert(s)
        try? context.save()
        selectedId = s.id
        EventLog.append("story_started", detail: s.id, bookId: bookId, in: context)
    }

    private func delete(_ s: StoryRecord) {
        EventLog.append("story_deleted", detail: s.title, bookId: s.bookId, in: context)
        context.delete(s)
        try? context.save()
        selectedId = nil
    }
}

// MARK: - One story

private struct StoryEditor: View {
    @Bindable var story: StoryRecord
    let bookTitle: String
    let takes: [TakeRecord]
    let onDeliver: () -> Void
    let onReview: (String) -> Void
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
                        .textFieldStyle(.plain).font(Theme.serif(28)).foregroundStyle(Theme.ink)
                    Spacer()
                    Button { onDeliver() } label: { Label("Record a take", systemImage: "video.fill") }
                        .buttonStyle(CoralButton())
                        .help("Two minutes on camera. No retakes: each new take is a new perspective.")
                }
                Text("From \(bookTitle). Tell it as something that happened to you, using what the book taught you.")
                    .font(.system(size: 14)).foregroundStyle(Theme.muted)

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
                        .font(.system(size: 12)).foregroundStyle(Theme.muted)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))

                Button(role: .destructive) { onDelete() } label: { Label("Delete story", systemImage: "trash") }
                    .foregroundStyle(Theme.coral)
            }
            .padding(32)
            .frame(maxWidth: 860, alignment: .leading)
        }
    }

    private func beat(_ n: Int, _ question: String, _ hint: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(n)").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Circle().fill(Theme.coral))
                Text(question).font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.ink)
            }
            HStack(alignment: .top, spacing: 8) {
                TextField(hint, text: text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(3...8)
                    .font(.system(size: 16))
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
                Text("Your takes").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                ForEach(takes) { t in
                    Button { onReview(t.id) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "video.fill").foregroundStyle(Theme.coral)
                            Text(t.perspective.label).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                            Text(t.createdAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.system(size: 12)).foregroundStyle(Theme.muted)
                            Spacer()
                            Text("Review").font(Theme.label(12)).foregroundStyle(Theme.teal)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                    }
                    .buttonStyle(.plain)
                }
                Text("Each new take is told from a new perspective. There are no retakes.")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
        }
    }

    // MARK: If I..., then... as a link in the graph

    private var hypothesis: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Which link in your graph is this \u{201C}if I\u{2026}, then\u{2026}\u{201D}?")
                .font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
            if cards.count < 2 {
                Text("Make at least two thoughts for this book in the Workshop, then come back to link your story to them.")
                    .font(.system(size: 13)).foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 10) {
                    cardMenu(story.expectFromCardId, placeholder: "If I do\u{2026}") { story.expectFromCardId = $0 }
                    Menu {
                        Button("raises") { story.expectEffect = .raises }
                        Button("lowers") { story.expectEffect = .lowers }
                    } label: {
                        Text(story.expectEffect == .raises ? "+ raises" : "\u{2212} lowers")
                            .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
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
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.tealPale.opacity(0.5)))
    }

    private func cardMenu(_ id: String, placeholder: String, pick: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(cards) { c in Button(c.text) { pick(c.id) } }
        } label: {
            Text(id.isEmpty ? placeholder : name(id))
                .font(.system(size: 13, weight: .bold)).lineLimit(1)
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
                    .font(.system(size: 13)).foregroundStyle(Theme.teal)
            } else {
                Label("Your graph says the opposite: \(name(a.fromCardId)) \(a.effect.label.lowercased()) \(name(a.toCardId)).",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13)).foregroundStyle(Theme.coral)
            }
        } else {
            HStack {
                Text("This link isn't in your graph yet.").font(.system(size: 13)).foregroundStyle(Theme.muted)
                Button("Add it to my graph as a hunch") { addArrow() }
                    .buttonStyle(ChipStyle(selected: false, dark: false))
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
            Text("Did it happen the way you expected?").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                ForEach(["yes", "partly", "no"], id: \.self) { value in
                    Button(value.capitalized) {
                        story.matchedRaw = story.matchedRaw == value ? "" : value
                        EventLog.append("story_outcome", detail: value, bookId: story.bookId, in: context)
                    }
                    .buttonStyle(ChipStyle(selected: story.matchedRaw == value, dark: false))
                }
            }
            if story.matchedRaw == "no", graphArrow != nil {
                Text("Then your story and your graph disagree about this link. \(Agent.name) will ask you about it in the Office.")
                    .font(.system(size: 12)).foregroundStyle(Theme.coral)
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
            .background(Capsule().fill(Theme.coral))
            .opacity(!isEnabled ? 0.4 : (configuration.isPressed ? 0.75 : 1))
    }
}
