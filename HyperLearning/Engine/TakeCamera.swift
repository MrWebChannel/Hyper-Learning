import Foundation
import AVFoundation
import CoreImage
import Vision
import QuartzCore

/// The Studio camera: Continuity Camera only (an iPhone used as the Mac's camera).
/// Each frame is fitted to standard 16:9 (1280 x 720), the banner overlay is burned in, and it's written
/// with the microphone's audio to a .mov. Vision reads body points from the same frame.
/// Not @MainActor: capture callbacks run on `queue`; anything for the UI is sent to the main queue.
final class TakeCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    static let outWidth = 1280
    static let outHeight = 720

    let session = AVCaptureSession()
    private(set) var cameraName = ""
    private(set) var device: AVCaptureDevice?

    /// The live preview. Mirrored by default so it reads like a selfie; the recording is never mirrored,
    /// so the burned-in text reads the right way round.
    weak var previewLayer: AVCaptureVideoPreviewLayer? { didSet { applyPreview() } }
    var mirrorPreview = true { didSet { applyPreview() } }

    /// Follows how the camera is turned (an iPhone lying on its side gives the full wide frame).
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var rotationWatch: NSKeyValueObservation?
    private(set) var angle: CGFloat = 0

    /// Called on the main queue.
    var onPose: ((Double, BodyPose) -> Void)?
    var onLevel: ((Float) -> Void)?
    var onRecordingStarted: ((Double) -> Void)?
    /// Frames seen so far, about once a second, so the screen can show the camera is live.
    var onFrames: ((Int) -> Void)?

    private let queue = DispatchQueue(label: "studio.capture")
    /// The live picture on screen, drawn from the same frames that are recorded (about 15 a second).
    /// The system preview layer froze on Mac Catalyst, so the app draws its own.
    let feed = PreviewFeed()
    private let previewContext = CIContext()
    private var lastPreview: Double = 0
    /// Starting, stopping and reconfiguring the session can block for a second: never on the main thread,
    /// and never on the frame queue.
    private let sessionQueue = DispatchQueue(label: "studio.session")
    private var frames = 0
    /// How long setting up and starting the camera took, for the status panel.
    private(set) var startTimes = ""
    /// Body-point reading can be paused, to tell a slow camera from slow gesture reading.
    var visionEnabled = true
    private var cachedZoomRange: ClosedRange<CGFloat>?
    private var cachedCenterStage = false
    private let visionQueue = DispatchQueue(label: "studio.vision")
    private let videoOut = AVCaptureVideoDataOutput()
    private let audioOut = AVCaptureAudioDataOutput()
    private let ciContext = CIContext()

    private var writer: AVAssetWriter?
    private var videoIn: AVAssetWriterInput?
    private var audioIn: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var recording = false
    private var sessionStarted = false
    private var firstPTS = CMTime.invalid

    private let lock = NSLock()
    private var overlay: CIImage?

    private var visionBusy = false
    private var lastVision: Double = 0
    private var lastLevel: Double = 0

    // MARK: Finding the camera

    /// Every video camera this Mac can see right now (built-in, external, Continuity).
    static func allCameras() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    /// Is this the iPhone used as the Mac's camera? Apple flags it several ways, so accept any of them.
    /// Desk View (the top-down view of the desk) is never used.
    static func isIPhone(_ d: AVCaptureDevice) -> Bool {
        if d.localizedName.lowercased().contains("desk view") { return false }
        if d.isContinuityCamera || d.deviceType == .continuityCamera { return true }
        let name = d.localizedName.lowercased()
        return name.contains("iphone") && !name.contains("desk view")
    }

    /// Continuity Cameras that are connected now.
    static func continuityCameras() -> [AVCaptureDevice] {
        allCameras().filter(isIPhone)
    }

    /// Cameras a take can use, best first: the iPhone (widest), then a USB webcam, then the Mac's own camera.
    /// Kole, 2026-12-17: the Mac's cameras are fine for now (the iPhone app waits for the LLC).
    static func usableCameras() -> [AVCaptureDevice] {
        func rank(_ d: AVCaptureDevice) -> Int {
            if isIPhone(d) { return 0 }
            let n = d.localizedName.lowercased()
            if n.contains("macbook") || n.contains("facetime") || n.contains("imac") || n.contains("studio display") { return 2 }
            return 1
        }
        return allCameras()
            .filter { !$0.localizedName.lowercased().contains("desk view") }
            .sorted { rank($0) < rank($1) }
    }

    /// One line per camera the Mac sees, for the camera gate, so a missing iPhone is easy to diagnose.
    /// (On Mac Catalyst a USB webcam can report itself as "built-in wide angle", so the type is shown as reported.)
    static func cameraReport() -> [String] {
        allCameras().map { d in
            let kind: String
            switch d.deviceType {
            case .builtInWideAngleCamera: kind = "wide angle"
            case .continuityCamera: kind = "Continuity Camera"
            case .external: kind = "external"
            default: kind = d.deviceType.rawValue
            }
            return "\(d.localizedName) (\(kind)\(d.isContinuityCamera ? ", Continuity" : ""))"
        }
    }

    /// Whether the app's Info.plist carries the Continuity Camera key. Without it, macOS hides the iPhone camera.
    static var continuityKeyPresent: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "NSCameraUseContinuityCameraDeviceType") as? Bool) == true
    }

    // MARK: Setting up

    func configure(camera: AVCaptureDevice) throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        // Leave the camera's own default format: forcing 1080p made some webcams slow to start on Mac Catalyst.
        if session.canSetSessionPreset(.high) { session.sessionPreset = .high }

        let videoInput = try AVCaptureDeviceInput(device: camera)
        guard session.canAddInput(videoInput) else { throw StudioError.cameraBusy }
        session.addInput(videoInput)
        cameraName = camera.localizedName

        if let mic = AVCaptureDevice.default(for: .audio) {
            let audioInput = try AVCaptureDeviceInput(device: mic)
            if session.canAddInput(audioInput) { session.addInput(audioInput) }
        }

        videoOut.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOut.alwaysDiscardsLateVideoFrames = true
        videoOut.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(videoOut) else { throw StudioError.cameraBusy }
        session.addOutput(videoOut)

        audioOut.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(audioOut) { session.addOutput(audioOut) }

        device = camera
        // Only an iPhone can be turned on its stand; a webcam stays as it is.
        rotationWatch = nil
        rotation = nil
        angle = 0
        if Self.isIPhone(camera) {
            let coordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
            rotation = coordinator
            rotationWatch = coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) { [weak self] c, _ in
                let a = c.videoRotationAngleForHorizonLevelCapture
                DispatchQueue.main.async { self?.setAngle(a) }
            }
        }
        // Read these once here, not every time the screen redraws.
        let lo = camera.minAvailableVideoZoomFactor
        let hi = min(camera.maxAvailableVideoZoomFactor, lo * 3)
        cachedZoomRange = hi - lo > 0.05 ? lo...hi : nil
        cachedCenterStage = camera.activeFormat.isCenterStageSupported
        setZoom(cachedZoomRange?.lowerBound ?? 1)    // start at the widest view
    }

    /// Sets up the camera and starts it, off the main thread. `done` runs on the main queue.
    func configureAndStart(camera: AVCaptureDevice, done: @escaping (Error?) -> Void) {
        sessionQueue.async {
            do {
                let t0 = CACurrentMediaTime()
                if self.session.isRunning { self.session.stopRunning() }
                try self.configure(camera: camera)
                let t1 = CACurrentMediaTime()
                self.session.startRunning()
                let t2 = CACurrentMediaTime()
                self.startTimes = String(format: "set up %.1f s, started %.1f s", t1 - t0, t2 - t1)
                DispatchQueue.main.async { done(nil) }
            } catch {
                DispatchQueue.main.async { done(error) }
            }
        }
    }

    // MARK: Framing

    private func setAngle(_ a: CGFloat) {
        angle = a
        if let c = videoOut.connection(with: .video), c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
        applyPreview()
    }

    private func applyPreview() {
        guard let c = previewLayer?.connection else { return }
        if c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
        if c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false
            c.isVideoMirrored = mirrorPreview
        }
    }

    /// Wider to closer, if this camera can zoom. Nil when it can't.
    var zoomRange: ClosedRange<CGFloat>? { cachedZoomRange }

    var zoom: CGFloat { device?.videoZoomFactor ?? 1 }

    func setZoom(_ z: CGFloat) {
        guard let d = device, let r = zoomRange else { return }
        do {
            try d.lockForConfiguration()
            d.videoZoomFactor = min(max(z, r.lowerBound), r.upperBound)
            d.unlockForConfiguration()
        } catch {}
    }

    /// Center Stage keeps you framed as you move (the iPhone's ultra-wide camera does the work).
    var centerStageSupported: Bool { cachedCenterStage }
    var centerStageOn: Bool { AVCaptureDevice.isCenterStageEnabled }

    func setCenterStage(_ on: Bool) {
        guard centerStageSupported else { return }
        AVCaptureDevice.centerStageControlMode = .cooperative
        AVCaptureDevice.isCenterStageEnabled = on
    }

    /// For the log: how the take was framed.
    var framingNote: String {
        String(format: "zoom=%.2f angle=%.0f centerStage=%@", zoom, angle, centerStageOn ? "on" : "off")
    }

    func start() { sessionQueue.async { if !self.session.isRunning { self.session.startRunning() } } }
    func stop() { sessionQueue.async { if self.session.isRunning { self.session.stopRunning() } } }

    /// The banner (and countdown) to burn into every frame from now on. A 1280 x 720 transparent image.
    func setOverlay(_ image: CGImage?) {
        let ci = image.map { CIImage(cgImage: $0) }
        lock.lock(); overlay = ci; lock.unlock()
    }

    // MARK: Recording

    func beginRecording(to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        let w = try AVAssetWriter(outputURL: url, fileType: .mov)
        let vSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Self.outWidth,
            AVVideoHeightKey: Self.outHeight,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 5_000_000],
        ]
        let vi = AVAssetWriterInput(mediaType: .video, outputSettings: vSettings)
        vi.expectsMediaDataInRealTime = true
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vi, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Self.outWidth,
            kCVPixelBufferHeightKey as String: Self.outHeight,
        ])
        let aSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: 44_100,
            AVEncoderBitRateKey: 96_000,
        ]
        let ai = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings)
        ai.expectsMediaDataInRealTime = true
        guard w.canAdd(vi), w.canAdd(ai) else { throw StudioError.writer }
        w.add(vi)
        w.add(ai)
        guard w.startWriting() else { throw w.error ?? StudioError.writer }
        queue.sync {
            writer = w; videoIn = vi; audioIn = ai; adaptor = ad
            sessionStarted = false
            firstPTS = .invalid
            recording = true
        }
    }

    func finishRecording(_ done: @escaping (Bool) -> Void) {
        queue.async {
            self.recording = false
            guard let w = self.writer, self.sessionStarted else {
                self.writer?.cancelWriting()
                self.clearWriter()
                DispatchQueue.main.async { done(false) }
                return
            }
            self.videoIn?.markAsFinished()
            self.audioIn?.markAsFinished()
            w.finishWriting {
                let ok = w.status == .completed
                self.queue.async { self.clearWriter() }
                DispatchQueue.main.async { done(ok) }
            }
        }
    }

    private func clearWriter() {
        writer = nil; videoIn = nil; audioIn = nil; adaptor = nil
        sessionStarted = false
    }

    // MARK: Frames

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === audioOut {
            handleAudio(sampleBuffer, connection: connection)
            return
        }
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        frames += 1
        if frames % 30 == 1 {
            let n = frames
            DispatchQueue.main.async { self.onFrames?(n) }
        }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let frame = Self.fitted(CIImage(cvPixelBuffer: pixels))
        readPose(frame)
        let now = CACurrentMediaTime()
        if now - lastPreview >= 1.0 / 15 {
            lastPreview = now
            let small = frame.transformed(by: CGAffineTransform(scaleX: 0.75, y: 0.75))
            if let cg = previewContext.createCGImage(small, from: small.extent) {
                let feed = self.feed
                DispatchQueue.main.async { feed.image = cg }
            }
        }

        guard recording, let writer, let videoIn, let adaptor, writer.status == .writing else { return }
        if !sessionStarted {
            writer.startSession(atSourceTime: pts)
            sessionStarted = true
            firstPTS = pts
            let host = CACurrentMediaTime()
            DispatchQueue.main.async { self.onRecordingStarted?(host) }
        }
        guard videoIn.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { return }
        var out: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out)
        guard let out else { return }
        lock.lock(); let over = overlay; lock.unlock()
        let composed = over.map { $0.composited(over: frame) } ?? frame
        ciContext.render(composed, to: out,
                         bounds: CGRect(x: 0, y: 0, width: Self.outWidth, height: Self.outHeight),
                         colorSpace: CGColorSpaceCreateDeviceRGB())
        adaptor.append(out, withPresentationTime: pts)
    }

    /// Centre-crops any frame to 16:9 and scales it to 1280 x 720 with its origin at zero.
    /// Most webcams are already 16:9, so nothing is lost.
    static func fitted(_ image: CIImage) -> CIImage {
        let e = image.extent
        let target: CGFloat = CGFloat(outWidth) / CGFloat(outHeight)
        var crop = e
        if e.width / e.height > target {
            let w = e.height * target
            crop = CGRect(x: e.minX + (e.width - w) / 2, y: e.minY, width: w, height: e.height)
        } else {
            let h = e.width / target
            crop = CGRect(x: e.minX, y: e.minY + (e.height - h) / 2, width: e.width, height: h)
        }
        let scale = CGFloat(outWidth) / crop.width
        return image.cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale)))
    }

    private func handleAudio(_ sampleBuffer: CMSampleBuffer, connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        if now - lastLevel > 0.1, let level = connection.audioChannels.first?.averagePowerLevel {
            lastLevel = now
            DispatchQueue.main.async { self.onLevel?(level) }
        }
        guard recording, sessionStarted, let audioIn, audioIn.isReadyForMoreMediaData else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard CMTimeCompare(pts, firstPTS) >= 0 else { return }
        audioIn.append(sampleBuffer)
    }

    // MARK: Body points (about 12 a second, never the face)

    private func readPose(_ frame: CIImage) {
        let now = CACurrentMediaTime()
        guard visionEnabled, !visionBusy, now - lastVision >= 0.1 else { return }
        // Half size is plenty for wrists and shoulders, and twice as quick.
        let small = frame.transformed(by: CGAffineTransform(scaleX: 0.5, y: 0.5))
        visionBusy = true
        lastVision = now
        visionQueue.async { [weak self] in
            let request = VNDetectHumanBodyPoseRequest()
            let handler = VNImageRequestHandler(ciImage: small, options: [:])
            try? handler.perform([request])
            var pose: BodyPose?
            if let obs = request.results?.first, let all = try? obs.recognizedPoints(.all) {
                var pts: [String: CGPoint] = [:]
                for (name, joint) in TakeCamera.joints {
                    if let point = all[joint], point.confidence > 0.3 { pts[name] = point.location }
                }
                pose = BodyPose(points: pts)
            }
            self?.queue.async { self?.visionBusy = false }
            if let pose {
                DispatchQueue.main.async { self?.onPose?(now, pose) }
            }
        }
    }

    /// The only joints kept. No nose, eyes or ears.
    static let joints: [String: VNHumanBodyPoseObservation.JointName] = [
        "leftWrist": .leftWrist, "rightWrist": .rightWrist,
        "leftElbow": .leftElbow, "rightElbow": .rightElbow,
        "leftShoulder": .leftShoulder, "rightShoulder": .rightShoulder,
        "neck": .neck,
    ]
}

enum StudioError: LocalizedError {
    case cameraBusy, writer, noVideo
    var errorDescription: String? {
        switch self {
        case .cameraBusy: return "The iPhone camera is busy. Close other apps that use it and try again."
        case .writer: return "The take couldn't be saved on this Mac."
        case .noVideo: return "No video came through from the iPhone camera."
        }
    }
}

/// Just the latest preview picture, kept apart so only the preview redraws 15 times a second.
@Observable
final class PreviewFeed {
    var image: CGImage?
}
