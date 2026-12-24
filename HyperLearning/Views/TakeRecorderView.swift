import SwiftUI
import SwiftData
import AVKit
import Combine
import UIKit

/// Stand & Deliver: record one 2-minute take in standard 16:9 with the Mac's camera, a webcam, or an iPhone (Continuity Camera).
/// The banner is burned into the bottom of the video; a touch expands it (and the expand is logged).
/// Cues move on a hand swipe, the Next button, or the space bar. Silence never moves anything.
struct TakeRecorderView: View {
    let story: StoryRecord
    let onClose: () -> Void
    let onSaved: (String) -> Void

    @Environment(\.modelContext) private var context
    @State private var director: TakeDirector
    @State private var voice: NovaVoice?
    @State private var mirror = true
    @State private var zoom: Double = 1
    @State private var centerStage = false
    /// Plays a script's clip while its cue is on the banner.
    @State private var clipPlayer: AVPlayer?
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init(story: StoryRecord, plan: TakePlan, scriptId: String = "", onClose: @escaping () -> Void, onSaved: @escaping (String) -> Void) {
        self.story = story
        self.onClose = onClose
        self.onSaved = onSaved
        _director = State(initialValue: TakeDirector(plan: plan, bookId: story.bookId, storyId: story.id, scriptId: scriptId))
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            switch director.phase {
            case .checking:
                VStack(spacing: 14) {
                    ProgressView()
                    Text("Looking for a camera\u{2026}").font(.ui(16)).foregroundStyle(Theme.muted)
                }
            case .gate(let gate):
                CameraGate(gate: gate, retry: { director.check() }, close: close)
            case .failed(let message):
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40)).foregroundStyle(Theme.coral)
                    Text(message).font(.ui(16)).multilineTextAlignment(.center).foregroundStyle(Theme.ink).frame(maxWidth: 520)
                    HStack {
                        Button("Try again") { director.check() }.buttonStyle(CoralButton())
                        Button("Close") { close() }.buttonStyle(ChipStyle(selected: false))
                    }
                }
            case .ready, .recording, .saving:
                stage
            }
        }
        .onAppear {
            // Make Zu-zu's voice before the camera starts, so setting up the speaker can't interrupt the microphone.
            if voice == nil { voice = NovaVoice() }
            director.check()
        }
        .onDisappear { stopClip(); director.close() }
        .onReceive(timer) { _ in
            director.tick()
            if let clip = director.showing?.clip, let p = clipPlayer, p.currentTime().seconds >= clip.stopAt - 0.1 {
                stopClip()
                director.clipFinished()
            }
        }
        .onChange(of: director.phase) { _, phase in if phase != .recording { stopClip() } }
        .onChange(of: director.burnIn) { _, state in
            director.camera.setOverlay(render(state))
        }
        .onChange(of: director.showing?.id) { _, _ in
            stopClip()
            guard director.phase == .recording, let cue = director.showing else { return }
            if let clip = cue.clip {
                clipPlayer = AVPlayer(url: clip.url)
                clipPlayer?.play()
            }
            switch cue.role {
            case .opener: voice?.speak(cue.cue + ".")
            case .curveball: voice?.speak("Quick question. " + cue.cue)
            case .gesture: voice?.speak(cue.cue + ".")
            case .move: if cue.board?.ask != .arrange { voice?.speak(cue.cue) }
            default: break
            }
        }
        .onChange(of: director.savedTakeId) { _, id in
            if let id { onSaved(id) }
        }
    }

    private func stopClip() {
        clipPlayer?.pause()
        clipPlayer = nil
    }

    private func close() {
        stopClip()
        director.close()
        onClose()
    }

    /// Draws the overlay exactly as it appears on screen, at the video's own size, for burning in.
    private func render(_ state: BurnInState) -> CGImage? {
        guard state.recording else { return nil }
        let renderer = ImageRenderer(content: BurnInOverlay(state: state))
        renderer.scale = 1
        renderer.isOpaque = false
        return renderer.cgImage
    }

    // MARK: The stage

    @ViewBuilder private var stage: some View {
        if let b = director.current?.board, director.phase == .recording { boardStage(b) } else { videoStage }
    }

    /// While a board is up it gets the room, and the picture moves to the corner (v9 mock-ups, screen 14).
    private func boardStage(_ b: BoardCue) -> some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(b.board.title).font(Theme.serif(22)).foregroundStyle(Theme.ink).lineLimit(1)
                    Spacer(minLength: 8)
                    boardStep("Arrange", b.ask == .arrange)
                    boardStep("How", { if case .how = b.ask { return true }; return false }())
                    boardStep("Why", { if case .why = b.ask { return true }; return false }())
                }
                Text(director.showing?.cue ?? "").font(Theme.serif(24)).foregroundStyle(Theme.coralInk)
                    .fixedSize(horizontal: false, vertical: true)
                BoardCanvas(board: b.board, pieces: director.pieces, selected: nil, lit: director.litPiece,
                            onSelect: { _ in }, onChange: { director.movePieces($0, moved: $1) })
            }
            .modifier(WhiteCard(padding: 16, fillsHeight: true))
            ScrollView {
                VStack(spacing: 14) {
                    picture(Self.fit(CGSize(width: 290, height: 290)))
                    rightPanel
                }
            }
            .frame(width: 290)
        }
        .padding(20)
    }

    private func boardStep(_ title: String, _ on: Bool) -> some View {
        Text(title).font(.ui(13, weight: .bold)).foregroundStyle(on ? Color.white : Theme.quietInk)
            .padding(.horizontal, 13).padding(.vertical, 6).background(Capsule().fill(on ? Theme.coral : Theme.track))
    }

    /// The live picture with the prompts over it, as they are burned in.
    private func picture(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            LivePreview(feed: director.camera.feed, mirrored: mirror)
                .frame(width: size.width, height: size.height)
            BurnInOverlay(state: director.burnIn, onToggle: { director.toggleExpand() })
                .scaleEffect(size.width / CGFloat(TakeCamera.outWidth), anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.ink, lineWidth: 5))
    }

    private var videoStage: some View {
        HStack(alignment: .top, spacing: 20) {
            // The wide picture gets the setup column's room once you're recording, so the cues are easy to read.
            if director.phase == .ready { leftPanel.frame(width: 260) }
            GeometryReader { g in
                let size = Self.fit(g.size)
                picture(size)
                .overlay(alignment: .topTrailing) {
                    // On screen only: the video keeps the clip's sound, not its picture.
                    if let p = clipPlayer, director.showing?.clip?.isVideo == true {
                        VideoPlayer(player: p)
                            .frame(width: size.width * 0.34, height: size.width * 0.34 * 9 / 16)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding(.top, 70).padding(.trailing, 18)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ScrollView { rightPanel }.frame(width: 250)
        }
        .padding(20)
    }

    private var storyIsEmpty: Bool {
        [story.situation, story.obstacle, story.attempt, story.outcome]
            .allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    static func fit(_ box: CGSize) -> CGSize {
        let ratio = CGFloat(TakeCamera.outWidth) / CGFloat(TakeCamera.outHeight)
        var h = box.height
        var w = h * ratio
        if w > box.width { w = box.width; h = w / ratio }
        return CGSize(width: max(w, 1), height: max(h, 1))
    }

    private var leftPanel: some View {
        let plan = director.plan
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SmallCaps("Studio \u{00B7} New take", color: Theme.coral)
                Text(story.title.isEmpty ? "Your take" : story.title).font(Theme.serif(28)).foregroundStyle(Theme.ink)

                VStack(alignment: .leading, spacing: 6) {
                    SmallCaps("This take")
                    Text(plan.perspective.label).font(.ui(18, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(plan.perspective.line).font(.ui(14)).foregroundStyle(Theme.muted)
                    if let note = plan.repeatNote {
                        Text(note).font(.ui(13)).foregroundStyle(Theme.coral)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))

                if let rel = plan.relation {
                    VStack(alignment: .leading, spacing: 6) {
                        SmallCaps("Connection on screen")
                        Text(rel).font(.ui(14, weight: .semibold)).foregroundStyle(Theme.teal)
                    }
                }

                framing

                progressChips

                if director.phase == .ready && storyIsEmpty {
                    Text("Your story's four beats are empty, so the cues come from your graph (or just the four questions if it has no connections yet). Fill in the beats first for cues in your own words.")
                        .font(.ui(13)).foregroundStyle(Theme.coral)
                }

                switch director.phase {
                case .ready:
                    Button { director.start(context: context) } label: { Label("Start the take", systemImage: "record.circle") }
                        .buttonStyle(CoralButton())
                    Text("Two minutes, no retakes. Your next take of this story is told from a new perspective.")
                        .font(.ui(13)).foregroundStyle(Theme.muted)
                    Button("Close") { close() }.buttonStyle(ChipStyle(selected: false))
                default:
                    EmptyView()
                }
            }
        }
    }

    /// Pick the camera, see yourself like a selfie, and frame the shot: wider or closer, and Center Stage if offered.
    @ViewBuilder private var framing: some View {
        let cam = director.camera
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Camera and framing")
            if director.cameras.count > 1 && director.phase == .ready {
                Picker("Camera", selection: Binding(get: { director.cameraId }, set: { director.selectCamera($0) })) {
                    ForEach(director.cameras, id: \.id) { c in Text(c.name).tag(c.id) }
                }
                .pickerStyle(.menu)
                .tint(Theme.teal)
            } else {
                Text(cam.cameraName).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
            }
            Toggle("Mirror my view", isOn: $mirror)
                .font(.ui(14)).tint(Theme.teal)
                .onChange(of: mirror) { _, on in cam.mirrorPreview = on }
            if let r = cam.zoomRange {
                VStack(alignment: .leading, spacing: 2) {
                    Slider(value: $zoom, in: Double(r.lowerBound)...Double(r.upperBound))
                        .tint(Theme.teal)
                        .onChange(of: zoom) { _, z in cam.setZoom(CGFloat(z)) }
                    HStack {
                        Text("Wider").font(.ui(12)).foregroundStyle(Theme.muted)
                        Spacer()
                        Text("Closer").font(.ui(12)).foregroundStyle(Theme.muted)
                    }
                }
            }
            if cam.centerStageSupported {
                Toggle("Center Stage (keeps you framed)", isOn: $centerStage)
                    .font(.ui(14)).tint(Theme.teal)
                    .onChange(of: centerStage) { _, on in cam.setCenterStage(on) }
            }
            Text("The take is a standard wide picture. Gestures need both hands visible.")
                .font(.ui(12)).foregroundStyle(Theme.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .id(director.cameraId)          // re-read the controls when the camera changes
        .onAppear {
            zoom = Double(cam.zoom)
            centerStage = cam.centerStageOn
            cam.mirrorPreview = mirror
        }
    }

    private var progressChips: some View {
        let cues = [TakeRole.opener.label] + director.plan.beats.map { [.say, .clip, .gesture, .move].contains($0.role) ? $0.cue : $0.role.label }
        let at = director.beatIndex + 1          // 0 = opener
        return VStack(alignment: .leading, spacing: 8) {
            SmallCaps("Cues")
            ForEach(Array(cues.enumerated()), id: \.offset) { i, cue in
                HStack(spacing: 8) {
                    Circle().fill(i < at ? Theme.teal : (i == at && director.phase == .recording ? Theme.coral : Theme.rule))
                        .frame(width: 10, height: 10)
                    Text(cue).lineLimit(1).font(.ui(14, weight: i == at ? .bold : .regular))
                        .foregroundStyle(i <= at ? Theme.ink : Theme.muted)
                }
            }
        }
    }

    private var rightPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                SmallCaps(director.phase == .recording ? "Time left" : "Take length")
                Text(Self.clock(director.remaining))
                    .font(.system(size: 54, weight: .bold, design: .monospaced))
                    .foregroundStyle(director.remaining <= 15 && director.phase == .recording ? Theme.coral : Theme.ink)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))

            if director.phase == .ready {
                Button { director.start(context: context) } label: {
                    Label("Start the take", systemImage: "record.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(CoralButton())
                .keyboardShortcut(.return, modifiers: [])
                .accessibilityHint("Starts the 2-minute recording")
                Text("Press Return to start. Esc stops and saves.")
                    .font(.ui(11)).foregroundStyle(Theme.muted)
            }
            if director.phase == .recording {
                Button { director.finish(reason: "finish") } label: {
                    Label("Stop and save", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(CoralButton())
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityHint("Ends the take now and keeps it")

                Button { director.advance(by: "tap/space") } label: {
                    Label("Next cue", systemImage: "forward.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(CoralButton())
                .keyboardShortcut(.space, modifiers: [])
                .accessibilityHint("Moves the banner to the next cue")
                Text(director.lastCueReached ? "That was the last cue. Keep going until the time is up, or stop now."
                     : director.current?.board?.ask == .arrange ? "Drag the pieces and talk while you do it. Then press Next cue: \(Agent.name) picks some and asks about them."
                                             : "Swipe a hand sideways to move on. The button and the space bar do the same.")
                    .font(.ui(13)).foregroundStyle(director.lastCueReached ? Theme.coral : Theme.muted)
                progressChips
            }
            if director.phase == .saving {
                HStack(spacing: 8) { ProgressView(); Text("Saving and signing your take\u{2026}").font(.ui(14)) }
            }

            VStack(alignment: .leading, spacing: 10) {
                status("Camera", detail: director.frameCount > 0 ? "\(director.camera.cameraName): live, \(director.frameCount) frames"
                                                                : "\(director.camera.cameraName): waiting for frames\u{2026}",
                       ok: director.frameCount > 0)
                status("Hands in view", detail: director.handsSeen ? "seen" : "not seen", ok: director.handsSeen)
                status("Microphone", detail: director.micHearing ? "hearing you" : "quiet", ok: director.micHearing)
                if !director.setupNote.isEmpty {
                    Text(director.setupNote).font(.ui(11)).foregroundStyle(Theme.muted)
                }
                if director.phase == .ready {
                    Toggle("Read gestures", isOn: $director.readGestures)
                        .font(.ui(13)).tint(Theme.teal)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))

            if director.phase == .ready {
                gestureTest
                Text("Gestures need your hands inside the picture: sit back until the preview shows your head and elbows.")
                    .font(.ui(12)).foregroundStyle(Theme.muted)
            }

            Text("\(Agent.name) will drop in one question and one gesture at random moments. Only the points of your wrists, elbows and shoulders are kept, never your face.")
                .font(.ui(13)).foregroundStyle(Theme.muted)
            Spacer()
        }
    }

    /// Try the gestures before recording: each line lights up when Vision sees it.
    private var gestureTest: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Gesture test")
            status("Left hand raised", detail: director.testLeftUp ? "seen" : "raise it above your shoulder", ok: director.testLeftUp)
            status("Right hand raised", detail: director.testRightUp ? "seen" : "raise it above your shoulder", ok: director.testRightUp)
            status("Both hands up", detail: director.testSpan.map { String(format: "seen, %.2f apart", $0) } ?? "hold both up, apart, for half a second",
                   ok: director.testSpan != nil)
            status("Swipe", detail: director.testSwipes == 0 ? "sweep one raised hand sideways"
                                  : "\(director.testSwipes) seen, last \(director.testLastSwipe)",
                   ok: director.testSwipes > 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
    }

    private func status(_ title: String, detail: String, ok: Bool) -> some View {
        HStack(spacing: 10) {
            Circle().fill(ok ? Theme.teal : Theme.rule).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
                Text(detail).font(.ui(12)).foregroundStyle(Theme.muted).lineLimit(1)
            }
        }
    }

    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
}

// MARK: - The burned-in overlay (drawn at 1280 x 720)

struct BurnInOverlay: View {
    let state: BurnInState
    var onToggle: (() -> Void)? = nil

    private var roleColor: Color {
        switch state.role {
        case .curveball: return Theme.violet
        case .gesture, .opener, .clip: return Theme.tealBright
        default: return Theme.coralText
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if state.recording {
                    HStack(spacing: 8) {
                        Circle().fill(Color.red).frame(width: 14, height: 14)
                        Text("REC \(TakeRecorderView.clock(state.remaining))")
                    }
                    .chip()
                }
                Spacer()
                if !state.camera.isEmpty { Text(state.camera).lineLimit(1).chip() }
            }
            .padding(28)
            .overlay(alignment: .topTrailing) {
                if let b = state.board {
                    BoardStill(picture: b, width: 400, numbered: true)
                        .padding(10).background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.94)))
                        .padding(.top, 88).padding(.trailing, 28)
                }
            }
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                if let rel = state.relation {
                    HStack(spacing: 8) {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                        Text(rel).lineLimit(2)
                    }
                    .font(.ui(20, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Theme.teal.opacity(0.7)))
                }
                if let role = state.role, !state.cue.isEmpty {
                    banner(role)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
        }
        .frame(width: CGFloat(TakeCamera.outWidth), height: CGFloat(TakeCamera.outHeight))
    }

    private func banner(_ role: TakeRole) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(role.label.uppercased()).font(.ui(18, weight: .bold)).tracking(1.6).foregroundStyle(roleColor)
                Spacer()
                Text(state.expanded ? "touch to close" : "touch to expand").font(.ui(16)).foregroundStyle(.white.opacity(0.75))
            }
            Text(state.cue).font(Theme.serif(42)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            if state.expanded {
                Text(state.full).font(.ui(22)).foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.black.opacity(0.42)))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.25), lineWidth: 2))
        .contentShape(Rectangle())
        .onTapGesture { onToggle?() }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(role.label): \(state.cue)")
        .accessibilityHint(state.expanded ? "Hides the fuller prompt" : "Shows the fuller prompt")
    }
}

private extension View {
    func chip() -> some View {
        self.font(.ui(20, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Capsule().fill(Color.black.opacity(0.5)))
    }
}

// MARK: - Live camera preview

/// The live picture, drawn from the recorded frames. Mirrored like a selfie if asked; the recording never is.
struct LivePreview: View {
    let feed: PreviewFeed
    let mirrored: Bool

    var body: some View {
        GeometryReader { g in
            if let img = feed.image {
                Image(decorative: img, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: g.size.width, height: g.size.height)
                    .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                    .clipped()
            } else {
                ZStack {
                    Theme.stage
                    ProgressView().tint(.white)
                }
            }
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let camera: TakeCamera

    func makeUIView(context: Context) -> PreviewUIView {
        let v = PreviewUIView()
        v.previewLayer.session = camera.session
        v.previewLayer.videoGravity = .resizeAspectFill     // the same centre crop as the recording
        camera.previewLayer = v.previewLayer                // mirror + follow the camera's orientation
        return v
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

// MARK: - Camera gate: Continuity Camera only

private struct CameraGate: View {
    let gate: TakeDirector.Gate
    let retry: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: gate == .noCamera ? "web.camera" : "lock.fill")
                .font(.ui(48)).foregroundStyle(Theme.coral)
            Text(title).font(Theme.serif(32)).foregroundStyle(Theme.ink)
            switch gate {
            case .noCamera:
                Text("Hyper-Learning can't see any camera. Plug in a webcam, or connect your iPhone as a camera with a cable. This page notices it by itself, or press Check again.")
                    .font(.ui(16)).foregroundStyle(Theme.muted)
            case .cameraDenied:
                Text("Hyper-Learning needs the camera to record your take. Turn it on in System Settings \u{2192} Privacy & Security \u{2192} Camera, then press Check again.")
                    .font(.ui(16)).foregroundStyle(Theme.muted)
            case .micDenied:
                Text("Hyper-Learning needs the microphone to record your voice. Turn it on in System Settings \u{2192} Privacy & Security \u{2192} Microphone, then press Check again.")
                    .font(.ui(16)).foregroundStyle(Theme.muted)
            }
            HStack {
                Button("Check again") { retry() }.buttonStyle(CoralButton())
                Button("Close") { close() }.buttonStyle(ChipStyle(selected: false))
            }
        }
        .padding(36)
        .frame(maxWidth: 640, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.white))
    }

    private var title: String {
        switch gate {
        case .noCamera: return "No camera found"
        case .cameraDenied: return "Allow the camera"
        case .micDenied: return "Allow the microphone"
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.ui(13, weight: .bold)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Circle().fill(Theme.teal))
            Text(text).font(.ui(15)).foregroundStyle(Theme.ink)
        }
    }
}
