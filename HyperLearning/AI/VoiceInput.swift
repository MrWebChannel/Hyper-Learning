import SwiftUI
import Speech
import AVFoundation

/// Hold-to-talk dictation with Apple's on-device speech recognizer. Audio never leaves the iPad:
/// if on-device recognition isn't available, it says so instead of falling back to a server.
/// Deliberately not @MainActor: the audio tap and recognizer callbacks run on background threads,
/// and UI updates are sent back to the main queue.
@Observable
final class VoiceInput {
    static let shared = VoiceInput()

    private(set) var isRecording = false
    private(set) var activeField: UUID?
    var errorText: String?

    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var starting = false
    @ObservationIgnored private var releasedEarly = false

    /// Starts listening for one field. `base` is the field's text so far; speech is added after it.
    func start(field: UUID, base: String, update: @escaping (String) -> Void) {
        guard !isRecording, !starting else { return }
        starting = true
        releasedEarly = false
        SFSpeechRecognizer.requestAuthorization { status in
            AVAudioApplication.requestRecordPermission { micOK in
                DispatchQueue.main.async {
                    self.starting = false
                    guard status == .authorized, micOK else {
                        self.errorText = "To talk instead of type, allow Microphone and Speech Recognition for Hyper-Learning in Settings."
                        return
                    }
                    guard !self.releasedEarly else { return }     // finger lifted while the permission sheet was up
                    do {
                        try self.begin(field: field, base: base, update: update)
                    } catch {
                        self.errorText = error.localizedDescription
                        self.cleanUp()
                    }
                }
            }
        }
    }

    /// Nothing is recording, starting, or still finishing its last words.
    var isIdle: Bool { !isRecording && !starting && activeField == nil }

    /// Stops at once and drops anything still on its way (hands-free turns, whose words are already in).
    func cancel() {
        if starting { releasedEarly = true }
        guard activeField != nil else { return }
        let old = task
        cleanUp()
        old?.cancel()
    }

    /// Finger lifted: stop the microphone and let the last words come through.
    func finish() {
        if starting { releasedEarly = true }
        guard isRecording else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        isRecording = false
    }

    private func begin(field: UUID, base: String, update: @escaping (String) -> Void) throws {
        guard let recognizer, recognizer.isAvailable else { throw VoiceError.unavailable }
        guard recognizer.supportsOnDeviceRecognition else { throw VoiceError.notOnDevice }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = true
        request = req

        let input = engine.inputNode
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0), block: VoiceInput.tap(req))
        engine.prepare()
        try engine.start()

        isRecording = true
        activeField = field
        let prefix = base.trimmingCharacters(in: .whitespaces).isEmpty ? "" : base.trimmingCharacters(in: .whitespaces) + " "
        var spoken = SpokenText()
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let closes = result?.speechRecognitionMetadata != nil
            let done = error != nil || (result?.isFinal ?? false)
            DispatchQueue.main.async {
                // Words from a recording that was already stopped or replaced must not reach the new one.
                guard let self, self.request === req else { return }
                if let text, !text.isEmpty {
                    spoken.hear(text, closes: closes)
                    update(prefix + spoken.text)
                }
                if done { self.cleanUp() }
            }
        }
    }

    private static func tap(_ req: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in
            req.append(buffer)
            // The learner's own sound wave (SoundWaveView). Only the last moment is held, for drawing.
            if let f = buffer.floatChannelData {
                let step = buffer.stride
                MicWave.shared.push((0..<Int(buffer.frameLength)).map { f[0][$0 * step] }, rate: buffer.format.sampleRate)
            }
        }
    }

    private func cleanUp() {
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        request = nil
        task = nil
        isRecording = false
        activeField = nil
        MicWave.shared.clear()
        // Give the speaker back to Zu-zu.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
    }
}

enum VoiceError: LocalizedError {
    case unavailable, notOnDevice
    var errorDescription: String? {
        switch self {
        case .unavailable: return "Speech recognition isn't available right now."
        case .notOnDevice: return "On-device speech recognition isn't available here, and Hyper-Learning keeps your voice on the device. Please type for now."
        }
    }
}

/// A hold-to-talk microphone for a text field. What you say is added to the field and stays editable.
struct MicButton: View {
    @Binding var text: String
    @State private var id = UUID()
    private var voice: VoiceInput { VoiceInput.shared }

    var body: some View {
        let on = voice.isRecording && voice.activeField == id
        Image(systemName: on ? "mic.fill" : "mic")
            .font(.title3)
            .foregroundStyle(on ? Color.white : Color.accentColor)
            .frame(width: 38, height: 38)
            .background(Circle().fill(on ? Color.red : Color.accentColor.opacity(0.15)))
            .scaleEffect(on ? 1.12 : 1)
            .animation(.spring(duration: 0.25), value: on)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !voice.isRecording {
                            voice.start(field: id, base: text) { text = $0 }
                        }
                    }
                    .onEnded { _ in voice.finish() }
            )
            .accessibilityLabel("Hold to talk")
    }
}
