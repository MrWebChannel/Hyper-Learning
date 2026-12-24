import SwiftUI
import SwiftData
import AVKit
import UniformTypeIdentifiers

/// Coaching in the Office (v9 mock-ups, screen 11): your clients, next week's focus, and what each one chose to share.
struct CoachingDesk: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ClientRecord.createdAt) private var clients: [ClientRecord]
    @Query(sort: \ParcelRecord.sentAt, order: .reverse) private var parcels: [ParcelRecord]
    @AppStorage("coaching.client") private var clientId = ""
    @State private var opening = false
    @State private var adding = false
    @State private var newName = ""
    @State private var removing = false

    private var client: ClientRecord? { clients.first { $0.id == clientId } ?? clients.first }
    private func replies(_ c: ClientRecord) -> [ParcelRecord] { parcels.filter { $0.incoming && $0.about == c.id && $0.kind == .reply } }
    private func sent(_ c: ClientRecord) -> [ParcelRecord] { parcels.filter { !$0.incoming && $0.about == c.id && $0.kind == .focus } }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            list.frame(width: 236)
            if let c = client {
                let reply = replies(c).first
                FocusWriter(client: c, week: sent(c).count + 1).id(c.id)
                ScrollView { ClientPanels(client: c, record: reply, letter: reply?.letter(ReplyLetter.self)).padding(.bottom, 14) }
                    .frame(width: 370)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Coach someone, one focus at a time").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                    Text("Add a client by name. Each week you send one focus with up to four things to do, as a file they open in their Library. They send a reply back the same way.")
                        .font(.ui(15)).foregroundStyle(Theme.muted)
                    Button("+ Add a client") { adding = true }.buttonStyle(FillButton(color: Theme.blue))
                }
                .modifier(WhiteCard(padding: 24))
            }
        }
        .padding(.bottom, 14)
        .alert("Add a client", isPresented: $adding) {
            TextField("Name", text: $newName)
            Button("Add") { add() }
            Button("Cancel", role: .cancel) { newName = "" }
        }
        .alert("Remove \(client?.name ?? "this client")?", isPresented: $removing) {
            Button("Remove", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Their replies on this Mac are deleted too.")
        }
        .modifier(ParcelOpener(isPresented: $opening) { if case .reply(let id) = $0 { clientId = id } })
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 6) {
            SmallCaps("Clients").padding(.horizontal, 10)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(clients) { c in
                        let r = replies(c).first
                        Button { clientId = c.id } label: {
                            HStack(spacing: 11) {
                                Initial(name: c.name, color: Self.color(c.colorIndex))
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(c.name).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                                    Text(CoachText.status(r?.letter(ReplyLetter.self), replied: r?.openedAt, sent: sent(c).first?.sentAt))
                                        .font(.ui(12.5)).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(c.id == client?.id ? ChipKind.blue.fill : Color.clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button("Open a reply") { opening = true }.buttonStyle(FillButton(color: Theme.blue, wide: true)).disabled(clients.isEmpty)
            Button("+ Add a client") { adding = true }.buttonStyle(FillButton(color: Theme.quiet, text: Theme.ink, wide: true))
            if client != nil {
                Button("Remove \(client?.name ?? "")") { removing = true }.buttonStyle(.plain)
                    .font(.ui(13)).foregroundStyle(Theme.muted).padding(.horizontal, 10).padding(.top, 4)
            }
        }
        .modifier(WhiteCard(padding: 12, fillsHeight: true))
    }

    static func color(_ i: Int) -> Color { [Theme.blue, Theme.teal, Theme.violet, Theme.coral][((i % 4) + 4) % 4] }

    private func add() {
        let n = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        newName = ""
        guard !n.isEmpty else { return }
        let c = ClientRecord(name: n, colorIndex: clients.count)
        context.insert(c)
        try? context.save()
        clientId = c.id
    }

    private func remove() {
        guard let c = client else { return }
        for p in replies(c) + sent(c) { context.delete(p) }
        clientId = ""
        context.delete(c)
        try? context.save()
    }
}

// MARK: - Next week's focus

private struct FocusWriter: View {
    @Bindable var client: ClientRecord
    let week: Int
    @Environment(\.modelContext) private var context
    @Query(sort: \BookRecord.addedAt, order: .reverse) private var books: [BookRecord]
    @Query private var courses: [CourseRecord]
    @Query(sort: \PromptRecord.createdAt, order: .reverse) private var prompts: [PromptRecord]
    @Query(sort: \MediaRecord.createdAt, order: .reverse) private var media: [MediaRecord]
    @AppStorage("my.name") private var myName = ""
    @State private var saving: ParcelToSave?
    @State private var note = ""
    @State private var problem = ""

    private var draft: FocusLetter { client.draft }
    private var chosen: [FocusItem] { draft.items.filter(\.on) }
    private var ready: Bool {
        !draft.title.trimmingCharacters(in: .whitespaces).isEmpty && !chosen.isEmpty && !myName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            SmallCaps("Send the focus for week \(week)", color: Theme.blue)
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    VStack(alignment: .leading, spacing: 3) {
                        SmallCaps("The one focus")
                        TextField("Say it in the first five minutes", text: bind(\.title), axis: .vertical)
                            .textFieldStyle(.plain).font(Theme.serif(21)).foregroundStyle(Theme.ink).lineLimit(1...3)
                    }
                    .padding(.horizontal, 15).padding(.vertical, 12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.rule, lineWidth: 1.5))
                    HStack(alignment: .top, spacing: 10) {
                        TextField("A line to \(client.name), if you like", text: bind(\.note), axis: .vertical)
                            .textFieldStyle(.plain).font(.ui(14.5)).foregroundStyle(Theme.ink).lineLimit(1...3)
                            .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Theme.paper))
                        voiceMenu
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        SmallCaps("Pick up to four things").padding(.bottom, 6)
                        ForEach(draft.items) { item in row(item) }
                    }
                    addMenu
                    if myName.isEmpty || chosen.isEmpty {
                        Text(chosen.isEmpty ? "Add at least one thing to do." : "Add your name below, so \(client.name) knows who it is from.")
                            .font(.ui(13)).foregroundStyle(Theme.muted)
                    }
                    HStack(spacing: 8) {
                        Text("Your name").font(.ui(13.5)).foregroundStyle(Theme.muted)
                        TextField("Your name", text: $myName).textFieldStyle(.plain).font(.ui(14.5)).foregroundStyle(Theme.ink)
                            .padding(9).background(RoundedRectangle(cornerRadius: 10).fill(Theme.paper)).frame(maxWidth: 220)
                    }
                }
            }
            if !problem.isEmpty { Text(problem).font(.ui(13.5)).foregroundStyle(Theme.coralInk) }
            HStack(spacing: 10) {
                Button("Save the file for \(client.name)", action: send).buttonStyle(FillButton(color: Theme.blue)).disabled(!ready)
                Text(note.isEmpty ? "Then email it. \(client.name) opens it in the Library." : note)
                    .font(.ui(13.5)).foregroundStyle(note.isEmpty ? Theme.muted : Theme.teal)
            }
        }
        .modifier(WhiteCard(fillsHeight: true))
        .modifier(ParcelSaver(item: $saving, onSaved: {
            note = "Saved. Now email it to \(client.name)."
            client.draftJSON = ""
            client.voiceId = ""
            try? context.save()
        }))
        .onDisappear { try? context.save() }
    }

    private func row(_ item: FocusItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.rule).frame(height: 1)
            HStack(spacing: 11) {
                Button { toggle(item) } label: {
                    Image(systemName: item.on ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(Theme.blue)
                }
                .buttonStyle(.plain)
                .disabled(!item.on && chosen.count >= FocusLetter.most)
                .accessibilityLabel(item.on ? "Leave out" : "Include")
                VStack(alignment: .leading, spacing: 1) {
                    TextField("What to do", text: Binding(get: { item.title }, set: { v in edit(item.id) { $0.title = v } }))
                        .textFieldStyle(.plain).font(.ui(14.5, weight: .bold)).foregroundStyle(Theme.ink)
                    HStack(spacing: 6) {
                        Text(item.kind == .mirror || item.kind == .board ? "\(item.line), private to \(client.name)" : item.line)
                            .font(.ui(12.5)).foregroundStyle(Theme.muted).lineLimit(1)
                        if item.kind == .read {
                            TextField("start page", text: Binding(get: { item.page > 0 ? "\(item.page)" : "" },
                                                                  set: { v in edit(item.id) { $0.page = Int(v.filter(\.isNumber)) ?? 0 } }))
                                .textFieldStyle(.plain).font(.ui(12.5, weight: .bold)).foregroundStyle(Theme.ink).frame(width: 70)
                        }
                    }
                }
                Spacer(minLength: 0)
                Chip(item.source, item.source == "On by default" ? .on : (item.source == "Mine" ? .mine : .course))
                Button { change { $0.items.removeAll { $0.id == item.id } } } label: { Image(systemName: "xmark").font(.system(size: 11)).foregroundStyle(Theme.muted) }
                    .buttonStyle(.plain).accessibilityLabel("Remove")
            }
            .padding(.vertical, 10)
        }
    }

    private var voiceMenu: some View {
        Menu {
            Button("No voice note") { client.voiceId = "" }
            ForEach(media.filter { !$0.isVideo }) { m in Button(m.title) { client.voiceId = m.id } }
            Text("Record one in any app, then add it in Studio, Media.")
        } label: {
            Text(media.first { $0.id == client.voiceId }?.title ?? "Voice note\u{2026}").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                .padding(.horizontal, 13).padding(.vertical, 9).background(RoundedRectangle(cornerRadius: 12).fill(Theme.quiet))
        }
        .fixedSize()
    }

    private var addMenu: some View {
        Menu {
            Menu("Reading, from the Library") {
                ForEach(books) { b in
                    Button(b.title) {
                        put(FocusItem(kind: .read, title: "Read \(b.title)", line: "Reading, start at page", ref: b.title,
                                      source: courses.first { $0.id == b.courseId }?.title ?? "Mine"))
                    }
                }
                if books.isEmpty { Text("No PDFs in your Library") }
            }
            Menu("A mirror") {
                ForEach(MirrorModel.builtIn) { m in
                    Button(m.name) { put(FocusItem(kind: .mirror, title: m.name, line: "Mirror", ref: m.id, source: "On by default")) }
                }
            }
            Menu("A board, in the Mirror") {
                ForEach(BoardGraphic.builtIn) { b in
                    Button(b.title) { put(FocusItem(kind: .board, title: b.title, line: "Board", ref: b.id, source: "On by default")) }
                }
            }
            Menu("A prompt, for a video note") {
                ForEach((prompts.map(\.prompt) + Prompt.builtIn).filter { $0.kind == .say || $0.kind == .gesture }) { p in
                    Button(p.text) {
                        put(FocusItem(kind: .prompt, title: p.text, line: "Studio prompt, \(p.seconds) seconds", prompt: p.step, source: p.mine ? "Mine" : "On by default"))
                    }
                }
            }
            Menu("A clip, from Media") {
                ForEach(media) { m in
                    Button(m.title) {
                        put(FocusItem(kind: .clip, title: m.title, line: "Media, \(ScriptText.clock(Int(m.duration.rounded())))", ref: m.id, source: "Mine"))
                    }
                }
                if media.isEmpty { Text("Add clips in Studio, Media") }
            }
            Button("Add to the graph") {
                put(FocusItem(kind: .graph, title: "Add what you found to your graph", line: "One thought and one connection is enough", source: "On by default"))
            }
        } label: {
            Text("+ Add from Library, Mirror or Studio").font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink)
                .padding(.horizontal, 15).padding(.vertical, 9).background(RoundedRectangle(cornerRadius: 12).fill(Theme.quiet))
        }
        .fixedSize()
    }

    // MARK: Changes

    private func change(_ f: (inout FocusLetter) -> Void) {
        var d = client.draft
        f(&d)
        client.draft = d
        note = ""
        problem = ""
    }

    private func bind(_ key: WritableKeyPath<FocusLetter, String>) -> Binding<String> {
        Binding(get: { client.draft[keyPath: key] }, set: { v in change { $0[keyPath: key] = v } })
    }

    private func edit(_ id: String, _ f: (inout FocusItem) -> Void) {
        change { d in if let i = d.items.firstIndex(where: { $0.id == id }) { f(&d.items[i]) } }
    }

    private func toggle(_ item: FocusItem) { edit(item.id) { $0.on.toggle() } }

    /// A fifth thing is added but left out until another one is taken off.
    private func put(_ item: FocusItem) {
        var new = item
        new.on = chosen.count < FocusLetter.most
        change { $0.items.append(new) }
    }

    private func send() {
        problem = ""
        var letter = draft
        letter.week = week
        letter.items = chosen
        let plain = letter
        for i in letter.items.indices where letter.items[i].kind == .clip {
            guard let m = media.first(where: { $0.id == letter.items[i].ref }), let c = ParcelInbox.pack(m) else {
                problem = "\u{201C}\(letter.items[i].title)\u{201D} is missing or over 12 MB. Use a shorter clip or a link."
                return
            }
            letter.items[i].clip = c
        }
        if let m = media.first(where: { $0.id == client.voiceId }) {
            guard let c = ParcelInbox.pack(m) else { problem = "The voice note is missing or over 12 MB. Use a shorter one."; return }
            letter.voice = c
        }
        let p = Parcel.sealed(.focus, about: client.id, from: myName.trimmingCharacters(in: .whitespaces), letter)
        guard ParcelFile.data(p).count <= ParcelFile.limit else { problem = "The clips are too big together. Leave one out."; return }
        saving = ParcelToSave(parcel: p, body: TakeJSON.encode(plain), name: "Focus for \(client.name), week \(week)")
    }
}

// MARK: - What the client shared

private struct ClientPanels: View {
    let client: ClientRecord
    let record: ParcelRecord?
    let letter: ReplyLetter?
    @State private var choosing = false
    @State private var watching: URL?
    @State private var checking = false
    @State private var problem = ""
    @State private var showGraph = false

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                SmallCaps("\(client.name)'s growth")
                if let g = letter?.growth {
                    GrowthBars(growth: g)
                    Text("Thoughts in \(client.name)'s own words, in \(letter?.graph?.book ?? "one PDF")").font(.ui(13)).foregroundStyle(Theme.muted)
                } else {
                    Text("Appears when \(client.name) shares a graph.").font(.ui(14)).foregroundStyle(Theme.muted)
                }
            }
            .modifier(WhiteCard())
            shared
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill").font(.system(size: 13)).foregroundStyle(Theme.muted)
                    SmallCaps("\(client.name)'s Mirror is private")
                }
                Text("You see whether \(client.name) did the exercise, not what \(client.name) wrote. Ask about it when you talk.")
                    .font(.ui(14.5)).foregroundStyle(Theme.ink)
                Rectangle().fill(Theme.rule).frame(height: 1)
                SmallCaps("A question to open with")
                Text(CoachText.opener(letter)).font(Theme.serif(19)).foregroundStyle(Theme.ink)
            }
            .modifier(WhiteCard())
        }
        .sheet(isPresented: Binding(get: { watching != nil }, set: { if !$0 { watching = nil } })) {
            if let url = watching { VideoPlayer(player: AVPlayer(url: url)).frame(minWidth: 720, minHeight: 405) }
        }
    }

    private var shared: some View {
        VStack(alignment: .leading, spacing: 8) {
            SmallCaps("What \(client.name) shared")
            if let l = letter, let r = record {
                Text("Week \(l.week), \(r.sentAt.formatted(date: .abbreviated, time: .omitted))").font(.ui(13)).foregroundStyle(Theme.muted)
                if !r.signedOK { warn("This file was changed after \(client.name)'s Mac signed it.") }
                if r.newKey { warn("Signed on a different Mac than before. Ask \(client.name) if that is right.") }
                if !l.message.isEmpty { Text("\u{201C}\(l.message)\u{201D}").font(.ui(15)).foregroundStyle(Theme.ink) }
                ForEach(Array((l.steps ?? []).enumerated()), id: \.offset) { _, s in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: s.done ? "checkmark.circle.fill" : "circle").font(.system(size: 14)).foregroundStyle(s.done ? Theme.teal : Theme.muted)
                        Text(s.title).font(.ui(14)).foregroundStyle(Theme.ink)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(s.title), \(s.done ? "done" : "not done")")
                }
                if let t = l.mirrorThought {
                    Text("From the Mirror, by choice").font(.ui(13, weight: .bold)).foregroundStyle(Theme.violet)
                    Text("\u{201C}\(t)\u{201D}").font(.ui(15)).foregroundStyle(Theme.ink)
                }
                if let g = l.graph {
                    Button("\(showGraph ? "Hide" : "See") the graph: \(g.thoughts.count) thoughts, \(g.connections.count) connections") { showGraph.toggle() }
                        .buttonStyle(FillButton.quiet)
                    if showGraph { GraphLines(graph: g) }
                }
                if let v = l.video { video(v) }
            } else {
                Text("Nothing yet. When \(client.name) sends a reply, click \u{201C}Open a reply\u{201D}.").font(.ui(14)).foregroundStyle(Theme.muted)
            }
        }
        .modifier(WhiteCard())
    }

    private func warn(_ t: String) -> some View { Text(t).font(.ui(13, weight: .bold)).foregroundStyle(Theme.coralInk) }

    private func video(_ v: VideoNote) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Video note, \(ScriptText.clock(Int(v.duration.rounded())))").font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
            if !v.words.isEmpty { Text("\u{201C}\(v.words)\u{201D}").font(.ui(14.5)).foregroundStyle(Theme.ink).lineLimit(6) }
            Button(checking ? "Checking\u{2026}" : "\u{25B6} Watch") { choosing = true }.buttonStyle(FillButton.quiet).disabled(checking)
            Text(problem.isEmpty ? "Choose the video file \(client.name) sent." : problem)
                .font(.ui(13)).foregroundStyle(problem.isEmpty ? Theme.muted : Theme.coralInk)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.movie]) { result in
            guard case .success(let url) = result else { return }
            checking = true
            problem = ""
            Task { @MainActor in
                defer { checking = false }
                // A copy, because the chosen file may only be read right now.
                let copy = await Task.detached(priority: .userInitiated) { () -> (url: URL, sha: String)? in
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let to = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + "." + url.pathExtension)
                    guard (try? FileManager.default.copyItem(at: url, to: to)) != nil else { return nil }
                    return (to, TakeSigner.sha256(of: to))
                }.value
                guard let copy else { problem = "That file can't be read."; return }
                if copy.sha == v.sha { watching = copy.url } else { problem = "That isn't the video this reply describes, or it was changed on the way." }
            }
        }
    }
}

/// A shared graph as plain lines.
struct GraphLines: View {
    let graph: SharedGraph
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(graph.book).font(.ui(13.5, weight: .bold)).foregroundStyle(Theme.ink)
            ForEach(Array(graph.thoughts.enumerated()), id: \.offset) { _, t in Text("\u{2022} \(t)").font(.ui(13.5)).foregroundStyle(Theme.ink) }
            ForEach(Array(graph.connections.enumerated()), id: \.offset) { _, t in Text(t).font(.ui(13.5)).foregroundStyle(Theme.teal) }
        }
    }
}
