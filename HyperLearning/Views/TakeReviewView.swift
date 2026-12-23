import SwiftUI
import SwiftData
import AVKit

/// After a take: the video (banner burned in), the timing log, and the transcript tied to graph points.
/// There's no retake button. The take is kept, signed, and counts as it is.
struct TakeReviewView: View {
    @Bindable var take: TakeRecord
    let onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Query private var allCards: [CardRecord]
    @State private var player: AVPlayer?
    @State private var verified: Bool?
    /// The video's own shape: takes made before v0.1.48 are vertical.
    @State private var shape: CGFloat = CGFloat(TakeCamera.outWidth) / CGFloat(TakeCamera.outHeight)
    @State private var transcribeError: String?

    /// Takes being transcribed right now, so opening the review twice doesn't start a second run.
    private static var running = Set<String>()

    private var cards: [CardRecord] { allCards.filter { $0.bookId == take.bookId } }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            videoColumn.frame(width: shape > 1 ? 440 : 320)
            VStack(alignment: .leading, spacing: 14) {
                header
                HStack(alignment: .top, spacing: 20) {
                    timingLog
                    transcriptPanel.frame(width: shape > 1 ? 320 : 380)
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.paper)
        .task(id: take.id) {
            player = AVPlayer(url: take.videoURL)
            if let track = try? await AVURLAsset(url: take.videoURL).loadTracks(withMediaType: .video).first,
               let size = try? await track.load(.naturalSize), size.width > 0, size.height > 0 {
                shape = size.width / size.height
            }
            let manifest = take.manifest, signature = take.signature, key = take.publicKey
            let url = take.videoURL, sha = take.videoSHA
            verified = await Task.detached(priority: .utility) {
                TakeSigner.verify(manifest: manifest, signature: signature, publicKey: key, videoURL: url, videoSHA: sha)
            }.value
            await transcribeIfNeeded()
        }
        .onDisappear { player?.pause() }
    }

    // MARK: Video

    private var videoColumn: some View {
        VStack(spacing: 12) {
            Group {
                if let player {
                    VideoPlayer(player: player)
                } else {
                    Rectangle().fill(Theme.stage)
                }
            }
            .aspectRatio(shape, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.ink, lineWidth: 4))

            HStack(spacing: 10) {
                Button {
                    player?.seek(to: .zero)
                    player?.play()
                } label: { Label("Replay", systemImage: "play.fill") }
                    .buttonStyle(CoralButton())
                ShareLink(item: take.videoURL) { Label("Share video", systemImage: "square.and.arrow.up") }
                    .buttonStyle(ChipStyle(selected: false, dark: false))
            }
            Text("No retakes. Record again later and the next take is told from a new perspective.")
                .font(.system(size: 12)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                SmallCaps("Studio \u{00B7} Review", color: Theme.coral)
                Text("Your take, its transcript and its signed log").font(Theme.serif(28)).foregroundStyle(Theme.ink)
                Text("\(take.perspective.label) \u{00B7} \(take.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: 14)).foregroundStyle(Theme.muted)
            }
            Spacer()
            signedBadge
            Button { onClose() } label: { Image(systemName: "xmark").font(.system(size: 16, weight: .bold)) }
                .buttonStyle(.plain).foregroundStyle(Theme.ink).padding(.leading, 8)
                .accessibilityLabel("Close review")
        }
    }

    @ViewBuilder private var signedBadge: some View {
        let text = "\(take.cameraName.isEmpty ? "Camera" : take.cameraName) \u{00B7} \(TakeRecorderView.clock(Int(take.duration.rounded())))"
        switch verified {
        case .some(true):
            Label("Signed \u{00B7} " + text, systemImage: "checkmark.seal.fill")
                .font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.teal)
                .padding(.horizontal, 12).padding(.vertical, 7).background(Capsule().fill(Theme.tealPale))
        case .some(false):
            Label("Signature doesn't match: the video or log changed", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.coral)
                .padding(.horizontal, 12).padding(.vertical, 7).background(Capsule().fill(Theme.coral.opacity(0.12)))
        case .none:
            ProgressView().controlSize(.small)
        }
    }

    // MARK: Timing log

    private var timingLog: some View {
        let log = take.log
        let reactions = log.rows.compactMap(\.reaction)
        let average = reactions.isEmpty ? nil : reactions.reduce(0, +) / Double(reactions.count)
        return VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Timing log")
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    Text("Time"); Text("Prompt"); Text("Cue"); Text("Reaction"); Text("")
                }
                .font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
                Divider()
                ForEach(log.rows) { row in
                    GridRow {
                        Text(Self.stamp(row.t)).font(.system(size: 13, design: .monospaced))
                        Text(row.role.label).font(.system(size: 13, weight: .bold))
                        Text(row.cue).font(.system(size: 13)).lineLimit(2)
                        Text(row.reaction.map { String(format: "%.1f s", $0) } ?? "\u{2013}").font(.system(size: 13, design: .monospaced))
                        flags(row)
                    }
                    .foregroundStyle(Theme.ink)
                }
            }
            Text("Prompt order, the opener, the curveball and the gesture were picked at record time."
                 + (average.map { String(format: " Average reaction %.1f s.", $0) } ?? "")
                 + " \(log.events.count) events, \(take.poseCount) pose samples (no face points).")
                .font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }

    @ViewBuilder private func flags(_ row: PromptRow) -> some View {
        HStack(spacing: 6) {
            if let seen = row.gestureSeen {
                Image(systemName: seen ? "checkmark" : "xmark")
                    .foregroundStyle(seen ? Theme.teal : Theme.coral)
                    .help(row.gestureDetail)
            }
            if row.expanded { Text("expanded").foregroundStyle(Theme.teal) }
            if row.advancedBy == "swipe" { Image(systemName: "hand.wave").foregroundStyle(Theme.muted).help("moved on with a hand swipe") }
        }
        .font(.system(size: 12, weight: .bold))
    }

    static func stamp(_ t: Double) -> String {
        let m = Int(t) / 60
        let s = t - Double(m * 60)
        return String(format: "%02d:%04.1f", m, s)
    }

    // MARK: Transcript

    private var transcriptPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SmallCaps("Transcript \u{00B7} tied to graph points")
            if take.transcriptStatus == "pending" {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Transcribing on this Mac\u{2026}").font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
            } else if take.transcriptStatus.hasPrefix("failed") {
                Text(take.transcriptStatus.replacingOccurrences(of: "failed: ", with: ""))
                    .font(.system(size: 13)).foregroundStyle(Theme.coral)
                Button("Try again") {
                    take.transcriptStatus = "pending"
                    Task { await transcribeIfNeeded() }
                }
                .buttonStyle(ChipStyle(selected: false, dark: false))
            } else if take.transcript.isEmpty {
                Text("No speech was found in this take.").font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(take.transcript.enumerated()), id: \.offset) { _, seg in
                        segmentRow(seg)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }

    private func segmentRow(_ seg: TranscriptSegment) -> some View {
        let matches = TakeGraphMatch.thoughts(in: seg.text, cards: cards)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button { player?.seek(to: CMTime(seconds: seg.start, preferredTimescale: 600)); player?.play() } label: {
                    Text(Self.stamp(seg.start)).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                Text("\u{201C}\(seg.text)\u{201D}").font(.system(size: 14)).foregroundStyle(Theme.ink)
                    .padding(.horizontal, matches.isEmpty ? 0 : 4)
                    .background(matches.isEmpty ? Color.clear : Theme.tealPale)
            }
            if !matches.isEmpty {
                HStack(spacing: 6) {
                    ForEach(matches) { c in
                        Text(c.page > 0 ? "p. \(c.page)" : "thought")
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(Theme.teal))
                            .help(c.text)
                    }
                }
            }
        }
    }

    private func transcribeIfNeeded() async {
        guard take.transcriptStatus == "pending", !Self.running.contains(take.id) else { return }
        Self.running.insert(take.id)
        defer { Self.running.remove(take.id) }
        do {
            let segments = try await TakeTranscriber.transcribe(videoURL: take.videoURL)
            take.transcriptJSON = TakeJSON.encode(segments)
            take.transcriptStatus = "done"
            try? context.save()
            EventLog.append("take_transcribed",
                            detail: "\(take.id) \(segments.count) phrases sha \(TakeSigner.sha256(take.transcriptJSON).prefix(16))",
                            bookId: take.bookId, in: context)
        } catch {
            take.transcriptStatus = "failed: " + error.localizedDescription
            try? context.save()
        }
    }
}

/// Which of the learner's thoughts a spoken phrase talks about: shared content words (simple stems).
enum TakeGraphMatch {
    private static let stop: Set<String> = ["about", "after", "again", "their", "there", "these", "those", "which", "while",
                                            "would", "could", "should", "because", "being", "every", "other", "where", "when",
                                            "what", "with", "that", "this", "have", "from", "they", "them", "were", "into", "more", "some", "than", "then", "your"]

    static func stems(_ s: String) -> Set<String> {
        Set(s.lowercased()
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
            .filter { $0.count > 3 && !stop.contains($0) }
            .map { String($0.prefix(5)) })
    }

    static func thoughts(in text: String, cards: [CardRecord]) -> [CardRecord] {
        let said = stems(text)
        guard !said.isEmpty else { return [] }
        return cards.filter { c in
            let words = stems(c.text)
            guard !words.isEmpty else { return false }
            return words.intersection(said).count >= min(2, words.count)
        }
        .prefix(3)
        .map { $0 }
    }
}
