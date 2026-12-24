import SwiftUI
import SwiftData
import AVFoundation

/// A client's week (v9 mock-ups, screen 10): one focus from the coach, up to four things to do, and what the coach can see.
struct CoachingWeek: View {
    /// The focus that came last.
    let focus: ParcelRecord
    let letter: FocusLetter
    /// When the first focus from this coach arrived: week 1 starts there.
    let start: Date
    let books: [BookRecord]
    let cards: [CardRecord]
    let openInWorkshop: (BookRecord, Int?) -> Void
    let go: (Room) -> Void
    @Environment(\.modelContext) private var context
    @Query private var media: [MediaRecord]
    @Query private var scripts: [ScriptRecord]
    @AppStorage("mirror.goto") private var mirrorGoto = ""
    @AppStorage("mirror.tab") private var mirrorTab = "mirrors"
    @AppStorage(Room.mirror.boardKey) private var mirrorBoard = ""
    @AppStorage("studio.tab") private var studioTab = "stories"
    @AppStorage("studio.goto") private var studioGoto = ""
    @AppStorage("media.filter") private var mediaFilter = "Movable"
    @State private var player: AVPlayer?
    @State private var playing = ""
    @State private var problem = ""
    @State private var replying = false

    private var coach: String { focus.from.isEmpty ? "your coach" : focus.from }
    private var state: FocusState { focus.state }
    private var nextId: String? { letter.items.first { !state.done.contains($0.id) }?.id }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    banner
                    ForEach(Array(letter.items.enumerated()), id: \.element.id) { i, item in row(i + 1, item) }
                    if !problem.isEmpty { Text(problem).font(.ui(14)).foregroundStyle(Theme.coralInk) }
                    Text("Everything else you own is still here. It stays out of the way until this is done.")
                        .font(.ui(14)).foregroundStyle(Theme.muted).padding(.horizontal, 4)
                }
                .padding(.bottom, 14)
            }
            ScrollView {
                VStack(spacing: 14) {
                    grown
                    mind
                    sees
                }
                .padding(.bottom, 14)
            }
            .frame(width: 390)
        }
        .onDisappear { player?.pause() }
        .sheet(isPresented: $replying) { ReplySheet(focus: focus, letter: letter, start: start) }
    }

    // MARK: The focus

    private var banner: some View {
        HStack(spacing: 16) {
            Initial(name: focus.from, color: Theme.coral, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                SmallCaps("One focus this week", color: Color(hex: 0xC9D8FF))
                Text(letter.title).font(Theme.serif(27)).foregroundStyle(.white)
                if !letter.note.isEmpty {
                    Text("\u{201C}\(letter.note)\u{201D} \(focus.from)").font(.ui(15)).foregroundStyle(Color(hex: 0xDCE6FF))
                }
                if !focus.signedOK {
                    Text("This file was changed after it was signed. Check with \(coach) that it is right.").font(.ui(13, weight: .bold)).foregroundStyle(.white)
                }
            }
            Spacer(minLength: 0)
            if let m = clip("voice") {
                Button(playing == m.id ? "Stop" : "\u{25B6} Listen, \(ScriptText.clock(Int(m.duration.rounded())))") { play(m) }
                    .buttonStyle(FillButton(color: .white, text: Theme.blue))
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.blue))
    }

    private func row(_ n: Int, _ item: FocusItem) -> some View {
        let done = state.done.contains(item.id)
        return HStack(spacing: 16) {
            Button { tick(item) } label: {
                ZStack {
                    Circle().fill(done ? Theme.teal : Theme.quiet)
                    if done { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white) }
                    else { Text("\(n)").font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink) }
                }
                .frame(width: 30, height: 30)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Done. Click to undo" : "Mark as done")
            VStack(alignment: .leading, spacing: 1) {
                SmallCaps(item.kind.room.title, color: item.kind.room.color)
                Text(item.title).font(.ui(17, weight: .bold)).foregroundStyle(Theme.ink)
                Text(line(item)).font(.ui(13.5)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Button(playing == clip(item.id)?.id && !playing.isEmpty ? "Stop" : "Start") { begin(item) }
                .buttonStyle(item.id == nextId ? FillButton(color: Theme.blue) : FillButton.quiet)
        }
        .padding(.horizontal, 18).padding(.vertical, 15)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.blue, lineWidth: item.id == nextId ? 2.5 : 0))
    }

    private func line(_ item: FocusItem) -> String {
        item.kind == .mirror || item.kind == .board ? "Private unless you share it" : item.line
    }

    // MARK: On the right

    private var own: [Date] { cards.filter { Growth.ownWords(text: $0.text, note: $0.note) }.map(\.createdAt) }

    private var grown: some View {
        VStack(alignment: .leading, spacing: 6) {
            SmallCaps("How you have grown", color: Theme.blue)
            Text("\(own.count) thought\(own.count == 1 ? " is" : "s are") now your own words").font(Theme.serif(20)).foregroundStyle(Theme.ink)
            GrowthBars(growth: Growth.weekly(own, from: start))
        }
        .modifier(WhiteCard())
    }

    private var mind: some View {
        VStack(alignment: .leading, spacing: 7) {
            SmallCaps("You changed your mind", color: Theme.violet)
            mindField("I used to think\u{2026}", \.before)
            mindField("Now I think\u{2026}", \.after)
            Text("Private. It is never in a file you send.").font(.ui(12.5)).foregroundStyle(Theme.muted)
        }
        .modifier(WhiteCard())
    }

    private func mindField(_ hint: String, _ key: WritableKeyPath<FocusState, String>) -> some View {
        TextField(hint, text: Binding(get: { state[keyPath: key] }, set: { v in edit { $0[keyPath: key] = v } }), axis: .vertical)
            .textFieldStyle(.plain).font(.ui(15)).foregroundStyle(Theme.ink).lineLimit(1...4)
            .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Theme.paper))
    }

    private var sees: some View {
        VStack(alignment: .leading, spacing: 0) {
            SmallCaps("What \(coach) can see").padding(.bottom, 4)
            seen("Steps done", "You choose", .blue)
            seen("Workshop graph", "You choose", .blue)
            seen("Mirror", "Private", .gray)
            seen("Video notes", "Each one, when you send it", .blue)
            Text("Nothing leaves this Mac until you save a reply and send it yourself.").font(.ui(13)).foregroundStyle(Theme.muted).padding(.vertical, 9)
            Button("Reply to \(coach)") { replying = true }.buttonStyle(FillButton(color: Theme.blue, wide: true))
        }
        .modifier(WhiteCard())
    }

    private func seen(_ what: String, _ how: String, _ kind: ChipKind) -> some View {
        VStack(spacing: 0) {
            HStack { Text(what).font(.ui(14.5)).foregroundStyle(Theme.ink); Spacer(); Chip(how, kind) }.padding(.vertical, 9)
            Rectangle().fill(Theme.rule).frame(height: 1)
        }
    }

    // MARK: Doing

    private func clip(_ key: String) -> MediaRecord? { state.media[key].flatMap { id in media.first { $0.id == id } } }

    private func play(_ m: MediaRecord) {
        player?.pause()
        if playing == m.id { playing = ""; return }
        guard let url = m.url else { return }
        player = AVPlayer(url: url)
        player?.play()
        playing = m.id
    }

    private func edit(_ f: (inout FocusState) -> Void) {
        var s = focus.state
        f(&s)
        focus.state = s
    }

    private func tick(_ item: FocusItem) {
        edit { s in if s.done.contains(item.id) { s.done.removeAll { $0 == item.id } } else { s.done.append(item.id) } }
        try? context.save()
        EventLog.append("focus_step", detail: "\(item.title): \(state.done.contains(item.id) ? "done" : "not done")", bookId: "", in: context)
    }

    private func begin(_ item: FocusItem) {
        problem = ""
        switch item.kind {
        case .read:
            guard let b = books.first(where: { $0.title.localizedCaseInsensitiveCompare(item.ref) == .orderedSame }) else {
                problem = "\u{201C}\(item.ref)\u{201D} isn't in your Library. Ask \(coach) for the PDF, then add it with \u{201C}+ Add\u{201D} above."
                return
            }
            openInWorkshop(b, item.page > 0 ? item.page : nil)
        case .mirror:
            guard MirrorModel.builtIn.contains(where: { $0.id == item.ref }) else { problem = "This version of the app doesn't have that mirror."; return }
            mirrorGoto = item.ref
            go(.mirror)
        case .board:
            guard BoardGraphic.builtIn.contains(where: { $0.id == item.ref }) else { problem = "This version of the app doesn't have that board."; return }
            mirrorBoard = item.ref
            mirrorTab = "boards"
            go(.mirror)
        case .prompt:
            guard let step = item.prompt else { return }
            let title = "For \(coach): \(letter.title)"
            let script = scripts.first { $0.title == title && $0.steps.contains { $0.text == step.text } } ?? {
                let s = ScriptRecord(title: title, storyId: "", steps: [ScriptText.standard[0], step])
                context.insert(s)
                try? context.save()
                return s
            }()
            studioTab = "scripts"
            studioGoto = script.id
            go(.studio)
        case .clip:
            guard let m = clip(item.id) else { problem = "The clip didn't come with the file. Ask \(coach) to send it again."; return }
            if !m.isVideo { play(m); return }
            mediaFilter = "All"
            studioTab = "media"
            go(.studio)
        case .graph:
            go(.workshop)
        }
    }
}

/// Someone's first letter in a circle.
struct Initial: View {
    let name: String
    let color: Color
    var size: CGFloat = 38
    var body: some View {
        Text(name.first.map { String($0).uppercased() } ?? "?").font(Theme.serif(size * 0.42)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Circle().fill(color)).accessibilityHidden(true)
    }
}

/// Thoughts added up by week. The current week is dark.
struct GrowthBars: View {
    let growth: Growth
    var body: some View {
        let top = CGFloat(max(1, growth.counts.max() ?? 1))
        HStack(alignment: .bottom, spacing: 16) {
            ForEach(Array(growth.counts.enumerated()), id: \.offset) { i, n in
                VStack(spacing: 5) {
                    Text("\(n)").font(.ui(13, weight: .bold)).foregroundStyle(Theme.ink)
                    RoundedRectangle(cornerRadius: 6).fill(i == growth.counts.count - 1 ? Theme.blue : Color(hex: 0xB9CBF6))
                        .frame(width: 36, height: max(3, 88 * CGFloat(n) / top))
                    Text("Wk \(growth.firstWeek + i)").font(.ui(12)).foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Week \(growth.firstWeek + i): \(n) thoughts")
            }
        }
        .frame(height: 136, alignment: .bottom)
    }
}

// MARK: - Replying

/// Choose what goes back to the coach. The Mirror is out unless one thought is picked, for this reply only.
private struct ReplySheet: View {
    let focus: ParcelRecord
    let letter: FocusLetter
    let start: Date
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \BookRecord.addedAt, order: .reverse) private var books: [BookRecord]
    @Query(sort: \CardRecord.createdAt) private var cards: [CardRecord]
    @Query private var arrows: [ArrowRecord]
    @Query(sort: \TakeRecord.createdAt, order: .reverse) private var takes: [TakeRecord]
    @Query(sort: \StoryRecord.createdAt) private var stories: [StoryRecord]
    @Query(sort: \SelfCardRecord.createdAt, order: .reverse) private var selfCards: [SelfCardRecord]
    @AppStorage("my.name") private var name = ""
    @State private var message = ""
    @State private var steps = true
    @State private var graphBook = ""
    @State private var takeId = ""
    @State private var thoughtId = ""
    @State private var saving: ParcelToSave?
    @State private var saved = false

    private var coach: String { focus.from.isEmpty ? "your coach" : focus.from }
    private var book: BookRecord? { books.first { $0.id == graphBook } }
    private var take: TakeRecord? { takes.first { $0.id == takeId } }
    private var thought: SelfCardRecord? { selfCards.first { $0.id == thoughtId } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Reply to \(coach)").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                Spacer()
                Button(saved ? "Close" : "Cancel") { dismiss() }.buttonStyle(FillButton.quiet)
                Button("Save the reply") { save() }.buttonStyle(FillButton(color: Theme.blue))
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if saved {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Saved. Now email the file to \(coach).").font(.ui(15, weight: .bold)).foregroundStyle(Theme.teal)
                            if let take {
                                Text("The video is a file of its own. Send it too, so \(coach) can watch it.").font(.ui(14)).foregroundStyle(Theme.ink)
                                ShareLink(item: take.videoURL) { Text("Send the video").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.blue) }
                            }
                        }
                        .modifier(WhiteCard(padding: 16))
                    }
                    ParcelField(label: "Your name", hint: "So \(coach) knows who it is from", text: $name)
                    ParcelField(label: "A few words, if you like", hint: "What did you notice this week?", text: $message)
                    VStack(alignment: .leading, spacing: 12) {
                        SmallCaps("What goes in it", color: Theme.blue)
                        Toggle("Steps done", isOn: $steps).font(.ui(15)).tint(Theme.blue)
                        choice("Workshop graph", book.map(\.title) ?? "Don't share") {
                            Button("Don't share") { graphBook = "" }
                            ForEach(books) { b in Button(b.title) { graphBook = b.id } }
                        }
                        choice("Video note", take.map(title) ?? "None") {
                            Button("None") { takeId = "" }
                            ForEach(takes) { t in Button(title(t)) { takeId = t.id } }
                        }
                        choice("Mirror", thought.map { "\u{201C}\($0.text)\u{201D}" } ?? "Private") {
                            Button("Keep it private") { thoughtId = "" }
                            ForEach(selfCards.filter { $0.statusRaw == "kept" }) { t in Button(t.text) { thoughtId = t.id } }
                        }
                        Text(thought == nil ? "Your Mirror stays on this Mac. You can pick one thought to share, for this reply only."
                                            : "\(coach) will read this one thought. Nothing else from your Mirror is sent.")
                            .font(.ui(13)).foregroundStyle(thought == nil ? Theme.muted : Theme.coralInk)
                    }
                    .modifier(WhiteCard(padding: 16))
                }
                .padding(20)
            }
        }
        .frame(minWidth: 540, idealWidth: 620, minHeight: 520, idealHeight: 640)
        .background(Theme.paper)
        .onAppear {
            // The graph of the PDF this focus is about, if it is here.
            let refs = letter.items.filter { $0.kind == .read }.map { $0.ref.lowercased() }
            graphBook = books.first { refs.contains($0.title.lowercased()) }?.id ?? ""
        }
        .modifier(ParcelSaver(item: $saving, onSaved: { saved = true }))
    }

    private func choice<M: View>(_ label: String, _ value: String, @ViewBuilder _ menu: () -> M) -> some View {
        HStack {
            Text(label).font(.ui(15)).foregroundStyle(Theme.ink)
            Spacer(minLength: 12)
            Menu { menu() } label: {
                Text("\(value) \u{25BE}").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                    .padding(.horizontal, 13).padding(.vertical, 8).background(RoundedRectangle(cornerRadius: 10).fill(Theme.quiet))
            }
        }
    }

    private func title(_ t: TakeRecord) -> String {
        let s = stories.first { $0.id == t.storyId }?.title ?? ""
        return "\(s.isEmpty ? "Take" : s), \(ScriptText.clock(Int(t.duration.rounded())))"
    }

    private func save() {
        var r = ReplyLetter(week: letter.week, message: message.trimmingCharacters(in: .whitespacesAndNewlines))
        let done = focus.state.done
        if steps { r.steps = letter.items.map { ReplyLetter.Step(title: $0.title, done: done.contains($0.id)) } }
        if let b = book {
            r.graph = SharedGraph.make(b, cards: cards, arrows: arrows)
            r.growth = Growth.weekly(cards.filter { $0.bookId == b.id && Growth.ownWords(text: $0.text, note: $0.note) }.map(\.createdAt), from: start)
        }
        if let t = take { r.video = VideoNote.make(t, title: title(t)) }
        r.mirrorThought = thought?.text
        let who = name.trimmingCharacters(in: .whitespaces)
        let p = Parcel.sealed(.reply, about: focus.about, from: who, r)
        saving = ParcelToSave(parcel: p, body: p.body, name: "Reply from \(who), week \(letter.week)")
    }
}

/// A labelled text box for the coaching and class sheets.
struct ParcelField: View {
    let label: String
    let hint: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.ui(13, weight: .bold)).foregroundStyle(Theme.muted)
            TextField(hint, text: $text, axis: .vertical)
                .textFieldStyle(.plain).font(.ui(15.5)).foregroundStyle(Theme.ink).lineLimit(1...5)
                .padding(11).background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
        }
    }
}

extension SharedGraph {
    static func make(_ b: BookRecord, cards: [CardRecord], arrows: [ArrowRecord]) -> SharedGraph {
        let mine = cards.filter { $0.bookId == b.id }
        func name(_ id: String) -> String { mine.first { $0.id == id }?.text ?? "?" }
        return SharedGraph(book: b.title,
                           thoughts: mine.map { $0.text + ($0.page > 0 ? " (p. \($0.page))" : "") },
                           connections: arrows.filter { $0.bookId == b.id }.map { "\(name($0.fromCardId)) \($0.effect.label.lowercased()) \(name($0.toCardId))" })
    }
}

extension VideoNote {
    static func make(_ t: TakeRecord, title: String) -> VideoNote {
        VideoNote(title: title, duration: t.duration, words: t.transcript.map(\.text).joined(separator: " "), sha: t.videoSHA)
    }
}
