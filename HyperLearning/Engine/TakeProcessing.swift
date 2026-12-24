import Foundation
import AVFoundation
import Speech
import CryptoKit

/// Turns a take's audio into a timed transcript, on this Mac only.
/// First choice: Apple's SpeechAnalyzer (macOS 26). If that can't run, the older on-device recognizer.
/// Audio never leaves the Mac: if neither can run on the device, it says so instead of using a server.
enum TakeTranscriber {
    static func transcribe(videoURL: URL) async throws -> [TranscriptSegment] {
        let audioURL = FileManager.default.temporaryDirectory.appending(path: videoURL.deletingPathExtension().lastPathComponent + ".m4a")
        try? FileManager.default.removeItem(at: audioURL)
        guard let export = AVAssetExportSession(asset: AVURLAsset(url: videoURL), presetName: AVAssetExportPresetAppleM4A) else {
            throw TranscribeError.noAudio
        }
        try await export.export(to: audioURL, as: .m4a)
        defer { try? FileManager.default.removeItem(at: audioURL) }

        if SpeechTranscriber.isAvailable,
           let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) {
            do {
                return try await analyze(audioURL, locale: locale)
            } catch {
                // fall through to the older recognizer
            }
        }
        return try await recognize(audioURL)
    }

    private static func analyze(_ url: URL, locale: Locale) async throws -> [TranscriptSegment] {
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                            attributeOptions: [.audioTimeRange])
        if let install = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await install.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber], options: nil)
        let collector = Task { () -> [TranscriptSegment] in
            var out: [TranscriptSegment] = []
            for try await result in transcriber.results where result.isFinal {
                let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    out.append(TranscriptSegment(start: result.range.start.seconds,
                                                 end: result.range.end.seconds, text: text))
                }
            }
            return out
        }
        let file = try AVAudioFile(forReading: url)
        if let last = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collector.value
    }

    private static func recognize(_ url: URL) async throws -> [TranscriptSegment] {
        let status = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard status == .authorized else { throw TranscribeError.notAllowed }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.supportsOnDeviceRecognition else { throw TranscribeError.notOnDevice }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true

        return try await withCheckedThrowingContinuation { c in
            var resumed = false
            _ = recognizer.recognitionTask(with: request) { result, error in
                guard !resumed else { return }
                if let result, result.isFinal {
                    resumed = true
                    c.resume(returning: group(result.bestTranscription.segments))
                } else if let error {
                    resumed = true
                    c.resume(throwing: error)
                }
            }
        }
    }

    /// Word timings into phrases: a new phrase after a 0.7 s gap or 14 words.
    private static func group(_ words: [SFTranscriptionSegment]) -> [TranscriptSegment] {
        var out: [TranscriptSegment] = []
        var current: [SFTranscriptionSegment] = []
        func flush() {
            guard let f = current.first, let l = current.last else { return }
            out.append(TranscriptSegment(start: f.timestamp, end: l.timestamp + l.duration,
                                         text: current.map(\.substring).joined(separator: " ")))
            current = []
        }
        for w in words {
            if let l = current.last, w.timestamp - (l.timestamp + l.duration) > 0.7 || current.count >= 14 { flush() }
            current.append(w)
        }
        flush()
        return out
    }
}

enum TranscribeError: LocalizedError {
    case noAudio, notAllowed, notOnDevice
    var errorDescription: String? {
        switch self {
        case .noAudio: return "The take has no audio to transcribe."
        case .notAllowed: return "Allow Speech Recognition for Hyper-Learning in System Settings → Privacy & Security."
        case .notOnDevice: return "On-device transcription isn't available on this Mac, and Hyper-Learning keeps your voice on the device."
        }
    }
}

/// Signs each take on this Mac with a P-256 key, so a professor can check the video and its log weren't changed.
/// For now the key is a file in the app's own folder; it moves to the Keychain / Secure Enclave
/// once the app is signed by HCS Studio LLC.
enum TakeSigner {
    private static var keyURL: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "Keys", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "take-signing.key")
    }

    static func key() -> P256.Signing.PrivateKey {
        if let data = try? Data(contentsOf: keyURL), let k = try? P256.Signing.PrivateKey(rawRepresentation: data) {
            return k
        }
        let k = P256.Signing.PrivateKey()
        try? k.rawRepresentation.write(to: keyURL, options: .atomic)
        return k
    }

    static func sign(_ text: String) -> (signature: String, publicKey: String) {
        let k = key()
        let sig = (try? k.signature(for: Data(text.utf8)))?.derRepresentation.base64EncodedString() ?? ""
        return (sig, k.publicKey.rawRepresentation.base64EncodedString())
    }

    /// Checks the signature, and that the video file still matches its recorded SHA-256.
    /// Takes plain values (not the record), so it can run off the main thread.
    static func verify(manifest: String, signature: String, publicKey: String, videoURL: URL, videoSHA: String) -> Bool {
        verify(manifest, signature: signature, publicKey: publicKey) && sha256(of: videoURL) == videoSHA
    }

    /// Checks a signature over a text.
    static func verify(_ text: String, signature: String, publicKey: String) -> Bool {
        guard let pubData = Data(base64Encoded: publicKey),
              let sigData = Data(base64Encoded: signature),
              let pub = try? P256.Signing.PublicKey(rawRepresentation: pubData),
              let sig = try? P256.Signing.ECDSASignature(derRepresentation: sigData) else { return false }
        return pub.isValidSignature(sig, for: Data(text.utf8))
    }

    /// SHA-256 of a file, read in 1 MB pieces.
    static func sha256(of url: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
