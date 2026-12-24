import SwiftUI
import SwiftData
import AVKit
import Combine
import UniformTypeIdentifiers

/// Media (v9 mock-ups, screen 7): audio and video from this Mac or from a link, to play inside a script.
struct MediaTab: View {
    let media: [MediaRecord]
    let scripts: [ScriptRecord]
    let courseId: String
    let onAdd: (ScriptStep, ScriptRecord?) -> Void
    let onTry: (BoardGraphic) -> Void
    let onOpen: (BoardGraphic, Room) -> Void
    let onRooms: (BoardGraphic) -> Void
    @Environment(\.modelContext) private var context
    @Query private var courses: [CourseRecord]
    /// Saved, so "+ Add a clip" and "+ Add a board" in a script open the right shelf.
    @AppStorage("media.filter") private var filter = "Movable"
    @State private var selectedId: String?
    @State private var link = ""
    @State private var choosing = false
    @State private var busy = false
    @State private var problem: String?

    private var shown: [MediaRecord] {
        switch filter {
        case "Audio": return media.filter { !$0.isVideo }
        case "Video": return media.filter(\.isVideo)
        default: return media
        }
    }
    private var selected: MediaRecord? { media.first { $0.id == selectedId } ?? media.first }

    var body: some View {
        if filter == "Movable" {
            BoardShelf(courseId: courseId, scripts: scripts, onAdd: onAdd, onTry: onTry, onOpen: onOpen, onRooms: onRooms) { filters }
        } else {
            clipShelf
        }
    }

    private var filters: some View {
        HStack(spacing: 7) {
            ForEach(["All", "Audio", "Video", "Movable"], id: \.self) { f in
                Button(f == "All" ? "All clips" : f) { filter = f }.buttonStyle(ChoiceButton(on: filter == f, color: Theme.ink))
            }
        }
    }

    private var clipShelf: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    fromMac
                    fromLink
                }
                .fixedSize(horizontal: false, vertical: true)
                if let problem { Text(problem).font(.ui(13.5)).foregroundStyle(Theme.coral) }
                filters
                clips
            }
            .frame(maxWidth: .infinity)
            Group {
                if let m = selected {
                    ClipPanel(media: m, chip: chip(m), scripts: scripts, onAdd: onAdd, onDelete: { delete(m) }).id(m.id)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No clips yet").font(Theme.serif(22)).foregroundStyle(Theme.ink)
                        Text("Add a voice note, an interview or a short video. You can play it in a take, and stop it at any second to ask a question.")
                            .font(.ui(14)).foregroundStyle(Theme.muted)
                    }
                    .modifier(WhiteCard(padding: 20, fillsHeight: true))
                }
            }
            .frame(width: 452)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.audio, .movie]) { result in
            switch result {
            case .success(let url): add { try await MediaStore.importFile(url) }
            case .failure(let error): problem = error.localizedDescription
            }
        }
    }

    private var fromMac: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("From this Mac").font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
                Text("An audio or video file").font(.ui(13)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Button("Choose a file") { choosing = true }.buttonStyle(FillButton(color: Theme.ink)).disabled(busy)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 90, maxHeight: .infinity)
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(hex: 0xCFC7B8), style: StrokeStyle(lineWidth: 2, dash: [7, 6])))
    }

    private var fromLink: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("From a link").font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
            HStack(spacing: 9) {
                TextField("Paste a web address", text: $link)
                    .textFieldStyle(.plain).font(.ui(13.5)).foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.rule, lineWidth: 1.5))
                Button(busy ? "Checking\u{2026}" : "Check and add") {
                    let address = link
                    add { try await MediaStore.checkLink(address) }
                }
                .buttonStyle(FillButton(color: Theme.coral))
                .disabled(busy || link.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .modifier(WhiteCard(padding: 14))
    }

    private var clips: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                      alignment: .leading, spacing: 14) {
                ForEach(shown) { m in card(m) }
            }
            .padding(2)
            .padding(.bottom, 14)
        }
    }

    private func card(_ m: MediaRecord) -> some View {
        let tag = chip(m)
        return Button { selectedId = m.id } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: m.isVideo ? "play.fill" : "waveform").font(.system(size: 28)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 76)
                    .background(m.isVideo ? BookCover.slate : Color(hex: 0xB58900))
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.title).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                    Text("\(m.isVideo ? "Video" : "Audio"), \(ScriptText.clock(Int(m.duration.rounded()))). \(m.isLink ? "From a link" : "On this Mac")")
                        .font(.ui(13)).foregroundStyle(Theme.muted).lineLimit(1)
                    Chip(tag.text, tag.kind)
                }
                .padding(.horizontal, 13).padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.coral, lineWidth: m.id == selected?.id ? 2 : 0))
        }
        .buttonStyle(.plain)
    }

    private func chip(_ m: MediaRecord) -> (text: String, kind: ChipKind) {
        guard let c = courses.first(where: { $0.id == m.courseId }) else { return ("Mine", .mine) }
        return (c.title, c.kind.chip)
    }

    // MARK: Changes

    private func add(_ find: @escaping () async throws -> MediaStore.Found) {
        busy = true
        problem = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                let f = try await find()
                let m = MediaRecord(title: f.title, isVideo: f.isVideo, place: f.place, duration: f.duration, courseId: courseId)
                context.insert(m)
                try? context.save()
                EventLog.append("media_added", detail: "\(f.title), \(m.isLink ? "link" : "file")", bookId: "", in: context)
                selectedId = m.id
                filter = "All"
                if m.isLink { link = "" }
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func delete(_ m: MediaRecord) {
        EventLog.append("media_deleted", detail: m.title, bookId: "", in: context)
        MediaStore.deleteFile(m)
        selectedId = nil
        context.delete(m)
        try? context.save()
    }
}

/// One clip: play it, choose where it stops to ask something, and put it in a script.
private struct ClipPanel: View {
    @Bindable var media: MediaRecord
    let chip: (text: String, kind: ChipKind)
    let scripts: [ScriptRecord]
    let onAdd: (ScriptStep, ScriptRecord?) -> Void
    let onDelete: () -> Void
    @Environment(\.modelContext) private var context
    @State private var player: AVPlayer?
    @State private var playing = false
    @State private var now: Double = 0
    @State private var bars: [Float] = []
    @State private var confirmDelete = false
    private let timer = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Chip(chip.text, chip.kind)
                Text("\(media.isVideo ? "Video" : "Audio"), \(ScriptText.clock(Int(media.duration.rounded())))").font(.ui(13.5)).foregroundStyle(Theme.muted)
                Spacer()
                Button { confirmDelete = true } label: { Image(systemName: "trash").foregroundStyle(Theme.muted) }
                    .buttonStyle(.plain).accessibilityLabel("Delete this clip")
            }
            TextField("Name this clip", text: $media.title)
                .textFieldStyle(.plain).font(Theme.serif(24)).foregroundStyle(Theme.ink)
            if media.isVideo, let player {
                VideoPlayer(player: player).frame(height: 232).clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                wave.frame(height: 62)
            }
            HStack {
                Text(ScriptText.clock(Int(now))).font(.ui(13.5)).foregroundStyle(Theme.muted)
                Spacer()
                Button { toggle() } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 20)).foregroundStyle(.white)
                        .frame(width: 54, height: 54).background(Circle().fill(Theme.coral))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(playing ? "Pause" : "Play")
                Spacer()
                Text(ScriptText.clock(Int(media.duration.rounded()))).font(.ui(13.5)).foregroundStyle(Theme.muted)
            }
            Rectangle().fill(Theme.rule).frame(height: 1)
            SmallCaps("Pause here and ask")
            HStack(spacing: 10) {
                Text(ScriptText.clock(Int(media.askAt))).font(.ui(15)).foregroundStyle(Theme.ink)
                TextField("What did they actually say?", text: $media.askText)
                    .textFieldStyle(.plain).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
            }
            .padding(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.rule, lineWidth: 1.5))
            HStack {
                Button("Pause at \(ScriptText.clock(Int(now)))") { media.askAt = now.rounded(.down) }
                    .buttonStyle(FillButton.quiet).disabled(now < 1)
                if media.askAt > 0 { Button("Play it all") { media.askAt = 0 }.buttonStyle(FillButton.quiet) }
            }
            Text(media.askAt > 0 && !media.askText.isEmpty
                 ? "In a take, the clip stops at \(ScriptText.clock(Int(media.askAt))) and your question comes up."
                 : "Optional. Play the clip to the right second, then set the pause and write a question.")
                .font(.ui(13)).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            AddToScript(scripts: scripts, pick: { onAdd(media.step, $0) }) {
                Text("Add to a script").font(.ui(13.5, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.coral))
            }
        }
        .modifier(WhiteCard(padding: 20, fillsHeight: true))
        .onAppear { if let url = media.url { player = AVPlayer(url: url) } }
        .onDisappear { player?.pause(); try? context.save() }
        .onReceive(timer) { _ in follow() }
        .task(id: media.id) {
            guard !media.isVideo, let url = media.url else { return }
            bars = await Task.detached { MediaStore.loudness(of: url, bars: 90) ?? [] }.value
        }
        .alert("Delete this clip?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { player?.pause(); onDelete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(media.isLink ? "Scripts that use it will skip it." : "Its copy in this app is deleted, and scripts that use it will skip it. Your original file stays.")
        }
    }

    /// The clip's loudness, coral up to where it's playing. A plain line when it can't be read (a link, for example).
    private var wave: some View {
        Canvas { gc, size in
            let heights: [Float] = bars.isEmpty ? Array(repeating: 0.12, count: 90) : bars
            let gap: CGFloat = size.width / CGFloat(heights.count)
            let part: CGFloat = media.duration > 0 ? CGFloat(now / media.duration) : 0
            for (i, v) in heights.enumerated() {
                let h: CGFloat = max(4, CGFloat(v) * size.height)
                let box = CGRect(x: CGFloat(i) * gap, y: (size.height - h) / 2, width: gap * 0.55, height: h)
                let heard = CGFloat(i) / CGFloat(heights.count) < part
                gc.fill(Path(roundedRect: box, cornerRadius: gap * 0.27), with: .color(heard ? Theme.coral : Theme.rule))
            }
        }
        .accessibilityHidden(true)
    }

    private func toggle() {
        guard let player else { return }
        if playing {
            player.pause()
        } else {
            if now >= media.duration - 0.3 { player.seek(to: .zero) }
            player.play()
        }
    }

    private func follow() {
        guard let player else { return }
        let t = player.currentTime().seconds
        if t.isFinite, abs(t - now) > 0.01 { now = t }
        let on = player.rate > 0
        if on != playing { playing = on }
    }
}
