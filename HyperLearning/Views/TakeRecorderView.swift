import SwiftUI
import SwiftData
import AVFoundation
import Combine
import UIKit

/// Stand & Deliver: record one 2-minute vertical take with the Mac's camera, a webcam, or an iPhone (Continuity Camera).
/// The banner is burned into the video's lower third; a touch expands it (and the expand is logged).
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
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init(story: StoryRecord, plan: TakePlan, onClose: @escaping () -> Void, onSaved: @escaping (String) -> Void) {
        self.story = story
        self.onClose = onClose
        self.onSaved = onSaved
        _director = State(initialValue: TakeDirector(plan: plan, bookId: story.bookId, storyId: story.id))
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            switch director.phase {
            case .checking:
                VStack(spacing: 14) {
                    ProgressView()
                    Text("Looking for a camera\u{2026}").font(.system(size: 16)).foregroundStyle(Theme.muted)
                }
            case .gate(let gate):
                CameraGate(gate: gate, retry: { director.check() }, close: close)
            case .failed(let message):
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40)).foregroundStyle(Theme.coral)
                    Text(message).font(.system(size: 16)).multilineTextAlignment(.center).foregroundStyle(Theme.ink).frame(maxWidth: 520)
                    HStack {
                        Button("Try again") { director.check() }.buttonStyle(CoralButton())
                        Button("Close") { close() }.buttonStyle(ChipStyle(selected: false, dark: false))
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
        .onDisappear { director.close() }
        .onReceive(timer) { _ in director.tick() }
        .onChange(of: director.burnIn) { _, state in
            director.camera.setOverlay(render(state))
        }
        .onChange(of: director.showing?.id) { _, _ in
            guard director.phase == .recording, let cue = director.showing else { return }
            switch cue.role {
            case .opener: voice?.speak(cue.cue + ".")
            case .curveball: voice?.speak("Quick question. " + cue.cue)
            case .gesture: voice?.speak(cue.cue + ".")
            default: break
            }
        }
        .onChange(of: director.savedTakeId) { _, id in
            if let id { onSaved(id) }
        }
    }

    private func close() {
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

    private var stage: some View {
        HStack(alignment: .top, spacing: 24) {
            leftPanel.frame(width: 300)
            GeometryReader { g in
                let size = Self.fit(g.size)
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            rightPanel.frame(width: 260)
        }
        .padding(28)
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
                SmallCaps("Studio \u{00B7} Stand & Deliver", color: Theme.coral)
                Text(story.title.isEmpty ? "Your take" : story.title).font(Theme.serif(28)).foregroundStyle(Theme.ink)

                VStack(alignment: .leading, spacing: 6) {
                    SmallCaps("This take")
                    Text(plan.perspective.label).font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(plan.perspective.line).font(.system(size: 14)).foregroundStyle(Theme.muted)
                    if let note = plan.repeatNote {
                        Text(note).font(.system(size: 13)).foregroundStyle(Theme.coral)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))

                if let rel = plan.relation {
                    VStack(alignment: .leading, spacing: 6) {
                        SmallCaps("Connection on screen")
                        Text(rel).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.teal)
                    }
                }

                framing

                progressChips

                if director.phase == .ready && storyIsEmpty {
                    Text("Your story's four beats are empty, so the cues come from your graph (or just the four questions if it has no connections yet). Fill in the beats first for cues in your own words.")
                        .font(.system(size: 13)).foregroundStyle(Theme.coral)
                }

                switch director.phase {
                case .ready:
                    Button { director.start(context: context) } label: { Label("Start the take", systemImage: "record.circle") }
                        .buttonStyle(CoralButton())
                    Text("Two minutes, no retakes. Your next take of this story is told from a new perspective.")
                        .font(.system(size: 13)).foregroundStyle(Theme.muted)
                    Button("Close") { close() }.buttonStyle(ChipStyle(selected: false, dark: false))
                case .recording:
                    Button { director.advance(by: "tap/space") } label: { Label("Next cue", systemImage: "forward.fill") }
                        .buttonStyle(CoralButton())
                        .keyboardShortcut(.space, modifiers: [])
                        .accessibilityHint("Moves the banner to the next cue")
                    Text("Swipe a hand sideways to move on. The Next cue button and the space bar do the same.")
                        .font(.system(size: 13)).foregroundStyle(Theme.muted)
                    if director.lastCueReached {
                        Text("That was the last cue. Keep going until the time is up, or finish now.")
                            .font(.system(size: 13)).foregroundStyle(Theme.coral)
                    }
                    Button("Finish now") { director.finish(reason: "finish") }
                        .buttonStyle(ChipStyle(selected: false, dark: false))
                case .saving:
                    HStack(spacing: 8) { ProgressView(); Text("Saving and signing your take\u{2026}").font(.system(size: 14)) }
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
                Text(cam.cameraName).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
            }
            Toggle("Mirror my view", isOn: $mirror)
                .font(.system(size: 14)).tint(Theme.teal)
                .onChange(of: mirror) { _, on in cam.mirrorPreview = on }
            if let r = cam.zoomRange {
                VStack(alignment: .leading, spacing: 2) {
                    Slider(value: $zoom, in: Double(r.lowerBound)...Double(r.upperBound))
                        .tint(Theme.teal)
                        .onChange(of: zoom) { _, z in cam.setZoom(CGFloat(z)) }
                    HStack {
                        Text("Wider").font(.system(size: 12)).foregroundStyle(Theme.muted)
                        Spacer()
                        Text("Closer").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    }
                }
            }
            if cam.centerStageSupported {
                Toggle("Center Stage (keeps you framed)", isOn: $centerStage)
                    .font(.system(size: 14)).tint(Theme.teal)
                    .onChange(of: centerStage) { _, on in cam.setCenterStage(on) }
            }
            Text("The take is vertical, so sit back or stand until your hands are in the frame. Gestures need both hands visible.")
                .font(.system(size: 12)).foregroundStyle(Theme.muted)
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
        let roles: [TakeRole] = [.opener, .situation, .obstacle, .change, .outcome]
        let at = director.beatIndex + 1          // 0 = opener
        return VStack(alignment: .leading, spacing: 8) {
            SmallCaps("Cues")
            ForEach(Array(roles.enumerated()), id: \.offset) { i, role in
                HStack(spacing: 8) {
                    Circle().fill(i < at ? Theme.teal : (i == at && director.phase == .recording ? Theme.coral : Theme.rule))
                        .frame(width: 10, height: 10)
                    Text(role.label).font(.system(size: 14, weight: i == at ? .bold : .regular))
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
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
            if director.phase == .recording {
                Button { director.finish(reason: "finish") } label: {
                    Label("Stop and save", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(CoralButton())
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityHint("Ends the take now and keeps it")
            }

            VStack(alignment: .leading, spacing: 10) {
                status("Camera", detail: director.frameCount > 0 ? "\(director.camera.cameraName): live, \(director.frameCount) frames"
                                                                : "\(director.camera.cameraName): waiting for frames\u{2026}",
                       ok: director.frameCount > 0)
                status("Hands in view", detail: director.handsSeen ? "seen" : "not seen", ok: director.handsSeen)
                status("Microphone", detail: director.micHearing ? "hearing you" : "quiet", ok: director.micHearing)
                if !director.setupNote.isEmpty {
                    Text(director.setupNote).font(.system(size: 11)).foregroundStyle(Theme.muted)
                }
                if director.phase == .ready {
                    Toggle("Read gestures", isOn: $director.readGestures)
                        .font(.system(size: 13)).tint(Theme.teal)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))

            if director.phase == .ready {
                gestureTest
                Text("Gestures need your hands inside the picture: sit back until the preview shows you from the waist up.")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }

            Text("\(Agent.name) will drop in one question and one gesture at random moments. Only the points of your wrists, elbows and shoulders are kept, never your face.")
                .font(.system(size: 13)).foregroundStyle(Theme.muted)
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
                Text(title).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                Text(detail).font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(1)
            }
        }
    }

    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
}

// MARK: - The burned-in overlay (drawn at 720 x 1280)

struct BurnInOverlay: View {
    let state: BurnInState
    var onToggle: (() -> Void)? = nil

    private var roleColor: Color {
        switch state.role {
        case .curveball: return Theme.violet
        case .gesture, .opener: return Theme.tealBright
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
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                if let rel = state.relation {
                    HStack(spacing: 8) {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                        Text(rel).lineLimit(2)
                    }
                    .font(.system(size: 20, weight: .semibold))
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
            .padding(.bottom, 60)
        }
        .frame(width: CGFloat(TakeCamera.outWidth), height: CGFloat(TakeCamera.outHeight))
    }

    private func banner(_ role: TakeRole) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(role.label.uppercased()).font(.system(size: 18, weight: .bold)).tracking(1.6).foregroundStyle(roleColor)
                Spacer()
                Text(state.expanded ? "touch to close" : "touch to expand").font(.system(size: 16)).foregroundStyle(.white.opacity(0.75))
            }
            Text(state.cue).font(.system(size: 40, weight: .semibold, design: .serif)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            if state.expanded {
                Text(state.full).font(.system(size: 22)).foregroundStyle(.white.opacity(0.92))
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
        self.font(.system(size: 20, weight: .bold))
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
                .font(.system(size: 48)).foregroundStyle(Theme.coral)
            Text(title).font(Theme.serif(32)).foregroundStyle(Theme.ink)
            switch gate {
            case .noCamera:
                Text("Hyper-Learning can't see any camera. Plug in a webcam, or connect your iPhone as a camera with a cable. This page notices it by itself, or press Check again.")
                    .font(.system(size: 16)).foregroundStyle(Theme.muted)
            case .cameraDenied:
                Text("Hyper-Learning needs the camera to record your take. Turn it on in System Settings \u{2192} Privacy & Security \u{2192} Camera, then press Check again.")
                    .font(.system(size: 16)).foregroundStyle(Theme.muted)
            case .micDenied:
                Text("Hyper-Learning needs the microphone to record your voice. Turn it on in System Settings \u{2192} Privacy & Security \u{2192} Microphone, then press Check again.")
                    .font(.system(size: 16)).foregroundStyle(Theme.muted)
            }
            HStack {
                Button("Check again") { retry() }.buttonStyle(CoralButton())
                Button("Close") { close() }.buttonStyle(ChipStyle(selected: false, dark: false))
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
            Text("\(n)").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Circle().fill(Theme.teal))
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.ink)
        }
    }
}
