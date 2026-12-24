import Foundation
import AVFoundation

enum MediaError: LocalizedError {
    case notALink, notPlayable, webPage
    var errorDescription: String? {
        switch self {
        case .notALink: return "Paste a full address that starts with https://"
        case .notPlayable: return "That file doesn't play as audio or video on this Mac."
        case .webPage: return "That address isn't an audio or video file. It has to point straight at one (it often ends in .mp3, .m4a or .mp4). Pages such as YouTube don't work here."
        }
    }
}

/// Clips for the Studio. Files are copied into the app's own Media folder; links are only checked, never downloaded.
enum MediaStore {
    struct Found {
        let title: String
        let isVideo: Bool
        let place: String
        let duration: Double
    }

    static var folder: URL {
        let url = URL.applicationSupportDirectory.appending(path: "Media", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func importFile(_ source: URL) async throws -> Found {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let name = UUID().uuidString + "." + source.pathExtension
        let dest = folder.appending(path: name)
        try FileManager.default.copyItem(at: source, to: dest)
        do {
            let info = try await look(at: dest)
            return Found(title: source.deletingPathExtension().lastPathComponent, isVideo: info.isVideo, place: name, duration: info.duration)
        } catch {
            try? FileManager.default.removeItem(at: dest)
            throw MediaError.notPlayable
        }
    }

    static func checkLink(_ raw: String) async throws -> Found {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), url.scheme == "https", url.host() != nil else { throw MediaError.notALink }
        do {
            let info = try await look(at: url)
            let name = url.deletingPathExtension().lastPathComponent
            return Found(title: name.isEmpty || name == "/" ? (url.host() ?? "Clip") : name, isVideo: info.isVideo, place: text, duration: info.duration)
        } catch {
            throw MediaError.webPage
        }
    }

    private static func look(at url: URL) async throws -> (isVideo: Bool, duration: Double) {
        let asset = AVURLAsset(url: url)
        let (playable, length) = try await asset.load(.isPlayable, .duration)
        let seconds = length.seconds
        guard playable, seconds.isFinite, seconds > 0 else { throw MediaError.notPlayable }
        let video = try await asset.loadTracks(withMediaType: .video)
        return (!video.isEmpty, seconds)
    }

    static func deleteFile(_ media: MediaRecord) {
        guard !media.isLink, let url = media.url else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// How loud the clip is along its length, from 0 to 1, for drawing. Nil for links and files that can't be read.
    static func loudness(of url: URL, bars: Int) -> [Float]? {
        guard url.isFileURL, let file = try? AVAudioFile(forReading: url), file.length > 0 else { return nil }
        let step = max(1, Int(file.length) / bars)
        // A short look at the start of each bar is enough for a picture, and quick even for a long file.
        let look = AVAudioFrameCount(min(step, 2048))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: look) else { return nil }
        var out: [Float] = []
        for i in 0..<bars {
            let at = AVAudioFramePosition(i * step)
            guard at < file.length else { break }
            file.framePosition = at
            guard (try? file.read(into: buffer, frameCount: look)) != nil, let data = buffer.floatChannelData else { break }
            var peak: Float = 0
            for n in 0..<Int(buffer.frameLength) { peak = max(peak, abs(data[0][n])) }
            out.append(peak)
        }
        guard let top = out.max(), top > 0 else { return nil }
        return out.map { $0 / top }
    }
}
