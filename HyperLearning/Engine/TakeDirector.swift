import Foundation
import AVFoundation
import SwiftData
import QuartzCore

/// What the burned-in overlay shows at this moment. The same view draws it on screen and into the video.
struct BurnInState: Equatable {
    var role: TakeRole?
    var cue = ""
    var full = ""
    var expanded = false
    var relation: String?
    var remaining = Int(TakePlan.length)
    var recording = false
    var camera = ""
    /// The board as it stands, drawn small in the corner while it is being arranged or explained.
    var board: BoardPicture?
}

/// Runs one take: the camera gate, the opener, the cues, the curveball and gesture, the countdown and the log.
/// Used from the main thread only (camera callbacks arrive on the main queue).
/// Cues move on a hand swipe, a tap or the space bar. Silence never moves anything.
@Observable
final class TakeDirector {
    enum Gate: Equatable { case noCamera, cameraDenied, micDenied }
    enum Phase: Equatable { case checking, gate(Gate), ready, recording, saving, failed(String) }

    let plan: TakePlan
    let bookId: String
    let storyId: String
    let scriptId: String
    let takeId = "take." + UUID().uuidString

    var phase: Phase = .checking
    var elapsed: Double = 0
    var current: TakeCue?
    var interrupt: TakeCue?
    var beatIndex = -1                 // -1 while the opener is showing
    var expanded = false
    var handsSeen = false
    var micHearing = false
    var frameCount = 0
    @ObservationIgnored var micLevel: Float = -160
    var lastCueReached = false
    var savedTakeId: String?
    /// Each board of this take and where its pieces are now, by board id.
    private var boards: [String: (graphic: BoardGraphic, pieces: [BoardPiece])] = [:]
    /// The pieces Zu-zu has picked so far, by board id.
    private var picks: [String: [String]] = [:]
    /// The cameras on offer (id, name), best first, and the one in use.
    var cameras: [(id: String, name: String)] = []
    var cameraId = ""
    /// How long finding and starting the camera took, shown in the status panel.
    var setupNote = ""
    /// Turn off to check whether gesture reading is what slows the camera down.
    var readGestures = true { didSet { camera.visionEnabled = readGestures } }
    /// Gesture test (before the take starts): what Vision sees right now.
    var testLeftUp = false
    var testRightUp = false
    var testSpan: Double?
    var testSwipes = 0
    var testLastSwipe = ""

    let camera = TakeCamera()
    private let watcher = GestureWatcher()
    private let testWatcher = GestureWatcher()
    @ObservationIgnored private var rows: [PromptRow] = []
    @ObservationIgnored private var events: [TakeEvent] = []
    @ObservationIgnored private var poses: [PoseSample] = []
    @ObservationIgnored private var startHost: Double?
    @ObservationIgnored private var lastPoseKept: Double = -1
    @ObservationIgnored private var lastHandTime: Double = 0
    @ObservationIgnored private var curveballDone = false
    @ObservationIgnored private var gestureDone = false
    @ObservationIgnored private var openerDone = false
    @ObservationIgnored private var interruptClosedAt: Double = -100
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored private var context: ModelContext?
    /// Voice onset after a cue: the row, when it was shown, and whether there's been a short quiet since.
    @ObservationIgnored private var onset: (row: Int, shownAt: Double, quietSince: Double?, sawQuiet: Bool)?

    init(plan: TakePlan, bookId: String, storyId: String, scriptId: String = "") {
        self.plan = plan
        self.bookId = bookId
        self.storyId = storyId
        self.scriptId = scriptId
        camera.onPose = { [weak self] host, pose in self?.pose(host: host, pose) }
        camera.onLevel = { [weak self] level in self?.level(level) }
        camera.onRecordingStarted = { [weak self] host in self?.recordingStarted(host) }
        camera.onFrames = { [weak self] n in self?.frameCount = n }
    }

    var remaining: Int { max(0, Int((TakePlan.length - elapsed).rounded(.up))) }
    var showing: TakeCue? { interrupt ?? current }

    var burnIn: BurnInState {
        let cue = showing
        return BurnInState(role: cue?.role, cue: cue?.cue ?? "", full: cue?.full ?? "", expanded: expanded,
                           relation: plan.relation, remaining: remaining, recording: phase == .recording,
                           camera: camera.cameraName,
                           board: current?.board.map { BoardPicture(board: $0.board, pieces: pieces, lit: litPiece) })
    }

    private func now() -> Double? { startHost.map { CACurrentMediaTime() - $0 } }

    private func log(_ kind: String, _ detail: String = "") {
        events.append(TakeEvent(t: (now() ?? 0).rounded3, kind: kind, detail: detail))
    }

    // MARK: Camera (the iPhone first if connected, else a webcam, else the Mac's own camera)

    func check() {
        phase = .checking
        AVCaptureDevice.requestAccess(for: .video) { videoOK in
            AVCaptureDevice.requestAccess(for: .audio) { micOK in
                DispatchQueue.main.async {
                    guard videoOK else { self.phase = .gate(.cameraDenied); return }
                    guard micOK else { self.phase = .gate(.micDenied); return }
                    let found = CACurrentMediaTime()
                    let all = TakeCamera.usableCameras()
                    self.setupNote = String(format: "found cameras %.1f s", CACurrentMediaTime() - found)
                    self.cameras = all.map { ($0.uniqueID, $0.localizedName) }
                    guard let cam = all.first(where: { $0.uniqueID == self.cameraId }) ?? all.first else {
                        self.phase = .gate(.noCamera); return
                    }
                    self.use(cam)
                }
            }
        }
    }

    /// Switch camera (only before the take starts).
    func selectCamera(_ id: String) {
        guard phase == .ready, id != cameraId,
              let cam = TakeCamera.usableCameras().first(where: { $0.uniqueID == id }) else { return }
        use(cam)
    }

    private func use(_ cam: AVCaptureDevice) {
        phase = .checking
        frameCount = 0
        camera.configureAndStart(camera: cam) { [weak self] error in
            guard let self else { return }
            if let error {
                self.phase = .failed(error.localizedDescription)
            } else {
                self.cameraId = cam.uniqueID
                self.setupNote += ", " + self.camera.startTimes
                self.phase = .ready
            }
        }
    }

    func close() { camera.stop() }

    // MARK: The take

    func start(context: ModelContext) {
        guard phase == .ready else { return }
        self.context = context
        current = plan.openerCue          // so the very first frame already carries the opener
        do {
            try camera.beginRecording(to: TakeFiles.folder.appending(path: takeId + ".mov"))
            phase = .recording
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func recordingStarted(_ host: Double) {
        startHost = host
        log("start", "perspective=\(plan.perspective.rawValue) opener=\(plan.opener.rawValue) curveballAt=\(Int(plan.curveballAt)) gestureAt=\(Int(plan.gestureAt)) camera=\(camera.cameraName) \(camera.framingNote)")
        addRow(plan.openerCue, listen: false)
    }

    /// Called ten times a second.
    func tick() {
        ticks += 1
        if case .gate(.noCamera) = phase, ticks % 30 == 0, !TakeCamera.usableCameras().isEmpty { check() }
        guard phase == .recording, let t = now() else { return }
        elapsed = t
        if handsSeen, CACurrentMediaTime() - lastHandTime > 1 { handsSeen = false }

        if t >= TakePlan.length { finish(reason: "time"); return }

        // Opener not seen in 15 s: move on, and the log says it wasn't seen.
        if !openerDone, beatIndex == -1, t - (rows.first?.t ?? 0) > 15 {
            openerDone = true
            updateRow(role: .opener) { $0.gestureSeen = false; $0.gestureDetail = "not seen in 15 s" }
            log("opener_missed")
            goToBeat(0, by: "time")
        }

        // The gesture prompt clears itself after 12 s if it isn't seen.
        if let i = interrupt, i.role == .gesture, let row = rows.last, t - row.t > 12 {
            updateRow(role: .gesture) { $0.gestureSeen = false; $0.gestureDetail = "not seen in 12 s" }
            log("gesture_missed")
            closeInterrupt(by: "time")
        }

        // Random moments, picked at record time. Never on top of another interruption.
        guard beatIndex >= 0, interrupt == nil, t - interruptClosedAt > 6,
              current?.role != .clip, current?.role != .gesture, current?.role != .curveball,
              current?.board?.ask != .arrange else { return }
        if !curveballDone, t >= plan.curveballAt, let cb = plan.curveball {
            curveballDone = true
            show(cb)
        } else if !gestureDone, t >= plan.gestureAt {
            gestureDone = true
            watcher.reset()
            show(plan.gestureCue)
        }
    }

    private func show(_ cue: TakeCue) {
        interrupt = cue
        expanded = false
        addRow(cue, listen: cue.role == .curveball)
    }

    /// Swipe, tap or space bar.
    func advance(by how: String) {
        guard phase == .recording, startHost != nil else { return }
        if let i = interrupt {
            if i.role == .gesture && how == "swipe" { return }      // moving hands is the gesture itself
            if i.role == .gesture {
                updateRow(role: .gesture) { $0.gestureSeen = $0.gestureSeen ?? false; $0.gestureDetail = $0.gestureDetail.isEmpty ? "skipped" : $0.gestureDetail }
            }
            closeInterrupt(by: how)
            return
        }
        if beatIndex == -1 {
            guard how != "swipe" else { return }                     // a raised hand isn't a swipe
            openerDone = true
            updateRow(role: .opener) { $0.gestureSeen = false; $0.gestureDetail = "skipped with \(how)" }
            log("opener_skipped", how)
            goToBeat(0, by: how)
            return
        }
        // A scripted gesture: moving hands is the gesture itself until it has been seen.
        if current?.role == .gesture, how == "swipe", rows.last?.gestureSeen == nil { return }
        if let next = nextBeat(from: beatIndex + 1) {
            goToBeat(next, by: how)
        } else {
            lastCueReached = true
            log("advance_after_last", how)
        }
    }

    func toggleExpand() {
        guard phase == .recording, let cue = showing else { return }
        expanded.toggle()
        if expanded { updateRow(role: cue.role) { $0.expanded = true } }
        log(expanded ? "expand" : "collapse", cue.role.rawValue)
    }

    private func goToBeat(_ i: Int, by how: String) {
        closeRow(role: current?.role, by: how)
        beatIndex = i
        let cue = worded(plan.beats[i])
        current = cue
        expanded = false
        if cue.role == .gesture { watcher.reset() }
        addRow(cue, listen: cue.role != .gesture && cue.role != .clip)
    }

    // MARK: Boards

    /// The pieces of the board on show.
    var pieces: [BoardPiece] { current?.board.flatMap { boards[$0.board.id]?.pieces } ?? [] }

    /// The piece being asked about.
    var litPiece: String? {
        guard let b = current?.board else { return nil }
        switch b.ask {
        case .arrange: return nil
        case .how(let n), .why(let n):
            let list = picks[b.board.id] ?? []
            return n < list.count ? list[n] : nil
        }
    }

    func movePieces(_ new: [BoardPiece], moved id: String) {
        guard phase == .recording, let b = current?.board else { return }
        boards[b.board.id] = (b.board, new)
        if let p = new.first(where: { $0.id == id }) {
            log("piece_moved", "\(p.called): " + (p.placed ? "\(b.board.area(of: p) ?? "board") at \(Int(p.x)),\(Int(p.y))" : "off the board"))
        }
    }

    /// The next cue that can be asked. Fewer pieces on the board means fewer questions.
    private func nextBeat(from start: Int) -> Int? {
        guard start < plan.beats.count else { return nil }
        return (start..<plan.beats.count).first { i in
            guard let b = plan.beats[i].board else { return true }
            let picked = picks[b.board.id] ?? []
            switch b.ask {
            case .arrange: return true
            case .how: return (boards[b.board.id]?.pieces ?? []).contains { $0.placed && !picked.contains($0.id) }
            case .why(let n): return n < picked.count
            }
        }
    }

    /// Picks the piece and words the question at the moment it comes up, so nobody can prepare for it.
    private func worded(_ cue: TakeCue) -> TakeCue {
        guard let b = cue.board else { return cue }
        let id = b.board.id
        if b.ask == .arrange {
            if boards[id] == nil { boards[id] = (b.board, b.start) }
            picks[id] = []
            return cue
        }
        let now = boards[id]?.pieces ?? []
        if case .how = b.ask, let p = now.filter({ $0.placed && !(picks[id] ?? []).contains($0.id) }).randomElement() {
            picks[id, default: []].append(p.id)
            log("piece_picked", p.called)
            return TakeCue(role: .move, cue: BoardRules.howQuestion(p), full: BoardGraphic.how, board: b)
        }
        guard case .why(let n) = b.ask, let list = picks[id], n < list.count, let p = now.first(where: { $0.id == list[n] }) else { return cue }
        return TakeCue(role: .move, cue: BoardRules.whyQuestion(p, in: now, on: b.board), full: BoardGraphic.why, board: b)
    }

    /// The clip reached its end, or the second where the question comes up.
    func clipFinished() {
        guard phase == .recording, interrupt == nil, current?.role == .clip else { return }
        advance(by: "clip")
    }

    private func closeInterrupt(by how: String) {
        closeRow(role: interrupt?.role, by: how)
        interrupt = nil
        expanded = false
        interruptClosedAt = now() ?? 0
        // The beat underneath is still the one to talk about; listen for the voice again.
    }

    // MARK: Rows

    private func addRow(_ cue: TakeCue, listen: Bool) {
        let t = (now() ?? 0).rounded3
        rows.append(PromptRow(id: rows.count, t: t, role: cue.role, cue: cue.cue, full: cue.full))
        log("prompt", "\(cue.role.rawValue): \(cue.cue)")
        if listen {
            onset = (row: rows.count - 1, shownAt: t, quietSince: nil, sawQuiet: false)
        } else {
            onset = nil
        }
    }

    private func updateRow(role: TakeRole, _ change: (inout PromptRow) -> Void) {
        guard let i = rows.lastIndex(where: { $0.role == role }) else { return }
        change(&rows[i])
    }

    private func closeRow(role: TakeRole?, by how: String) {
        guard let role, let i = rows.lastIndex(where: { $0.role == role && $0.advancedBy.isEmpty }) else { return }
        rows[i].advancedBy = how
        log("advance", "\(role.rawValue) by \(how)")
    }

    // MARK: Sensors

    private func level(_ db: Float) {
        micLevel = db
        let hearing = db > -45
        if hearing != micHearing { micHearing = hearing }
        guard var o = onset, let t = now() else { return }
        if t - o.shownAt > 10 { onset = nil; return }
        if db < -45 {
            if o.quietSince == nil { o.quietSince = t }
            if let q = o.quietSince, t - q >= 0.2 { o.sawQuiet = true }
        } else {
            o.quietSince = nil
        }
        // The first time the voice starts again after the cue appeared (after at least a short quiet).
        if o.sawQuiet && db > -32 {
            rows[o.row].reaction = (t - o.shownAt).rounded3
            log("voice_onset", "row \(o.row)")
            onset = nil
            return
        }
        onset = o
    }

    private func pose(host: Double, _ pose: BodyPose) {
        if pose.p("leftWrist") != nil || pose.p("rightWrist") != nil {
            if !handsSeen { handsSeen = true }
            lastHandTime = host
        }
        if phase == .ready {
            if CACurrentMediaTime() - lastHandTime > 1, handsSeen { handsSeen = false }
            let l = testWatcher.isRaised("left", pose), r = testWatcher.isRaised("right", pose)
            if l != testLeftUp { testLeftUp = l }
            if r != testRightUp { testRightUp = r }
            let span = testWatcher.bothHandsShown(pose: pose, t: host).map { ($0 * 20).rounded() / 20 }
            if span != testSpan { testSpan = span }
            if let dir = testWatcher.swipe(pose: pose, t: host) {
                testSwipes += 1
                testLastSwipe = dir == .left ? "to your left" : "to your right"
            }
            return
        }
        guard phase == .recording, let start = startHost else { return }
        let t = host - start
        if t - lastPoseKept >= 0.2 {
            lastPoseKept = t
            poses.append(PoseSample(t: t.rounded3, j: pose.sample))
        }

        if beatIndex == -1, !openerDone {
            if watcher.openerMet(plan.opener, pose: pose, t: t) {
                openerDone = true
                let shown = rows.first?.t ?? 0
                updateRow(role: .opener) {
                    $0.gestureSeen = true
                    $0.reaction = (t - shown).rounded3
                    $0.gestureDetail = plan.opener == .bothHands ? "both wrists above shoulders"
                        : "\(plan.opener == .leftHand ? "left" : "right") wrist above shoulder"
                }
                log("opener_seen", plan.opener.rawValue)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    guard let self, self.beatIndex == -1, self.phase == .recording else { return }
                    self.goToBeat(0, by: "gesture")
                }
            }
            return
        }

        if let i = interrupt, i.role == .gesture {
            if let span = watcher.bothHandsShown(pose: pose, t: t), rows.last?.gestureSeen == nil {
                let shown = rows.last?.t ?? t
                updateRow(role: .gesture) {
                    $0.gestureSeen = true
                    $0.reaction = (t - shown).rounded3
                    $0.gestureDetail = String(format: "hands %.2f of the picture's height apart", span)
                }
                log("gesture_seen", String(format: "span=%.3f", span))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    guard let self, self.interrupt?.role == .gesture else { return }
                    self.closeInterrupt(by: "gesture")
                }
            }
            return
        }

        if current?.role == .gesture, rows.last?.role == .gesture, rows.last?.gestureSeen == nil {
            if let span = watcher.bothHandsShown(pose: pose, t: t) {
                let shown = rows.last?.t ?? t
                updateRow(role: .gesture) {
                    $0.gestureSeen = true
                    $0.reaction = (t - shown).rounded3
                    $0.gestureDetail = String(format: "hands %.2f of the picture's height apart", span)
                }
                log("gesture_seen", String(format: "span=%.3f", span))
            }
            return
        }

        // Dragging a piece moves a hand too, so a swipe means nothing here.
        if current?.board?.ask == .arrange { return }
        if let dir = watcher.swipe(pose: pose, t: t) {
            log("swipe", dir.rawValue)
            advance(by: "swipe")
        }
    }

    // MARK: Saving

    func finish(reason: String) {
        guard phase == .recording else { return }
        phase = .saving
        closeRow(role: interrupt?.role, by: reason == "time" ? "time" : "finish")
        closeRow(role: current?.role, by: reason == "time" ? "time" : "finish")
        for (id, b) in boards.sorted(by: { $0.key < $1.key }) { log("board_end", "\(id) \(TakeJSON.encode(b.pieces))") }
        log("end", reason)
        let duration = min(elapsed, TakePlan.length)
        camera.finishRecording { [weak self] ok in
            guard let self else { return }
            self.camera.stop()
            guard ok else { self.phase = .failed(StudioError.noVideo.localizedDescription); return }
            self.save(duration: duration)
        }
    }

    private func save(duration: Double) {
        guard let context else { return }
        let take = TakeRecord(id: takeId, bookId: bookId, storyId: storyId, perspective: plan.perspective,
                              arrowId: plan.arrowId, videoFile: takeId + ".mov")
        take.scriptId = scriptId
        take.duration = duration.rounded3
        take.cameraName = camera.cameraName
        take.logJSON = TakeJSON.encode(TakeLog(rows: rows, events: events))
        take.poseJSON = TakeJSON.encode(poses)
        take.videoSHA = TakeSigner.sha256(of: take.videoURL)
        let signed = TakeSigner.sign(take.manifest)
        take.signature = signed.signature
        take.publicKey = signed.publicKey
        context.insert(take)
        for b in boards.values where b.pieces.contains(where: \.placed) {
            let a = ArrangementRecord(boardId: b.graphic.id, room: Room.studio.rawValue, bookId: bookId, pieces: b.pieces)
            a.takeId = take.id
            a.keptAt = Date()
            context.insert(a)
        }
        try? context.save()
        EventLog.append("take_recorded",
                        detail: "\(take.id) \(take.perspectiveRaw) \(Int(duration))s video \(take.videoSHA.prefix(16))",
                        bookId: bookId, in: context)
        savedTakeId = take.id
    }
}

extension Double {
    var rounded3: Double { (self * 1000).rounded() / 1000 }
}
