import SwiftUI

/// "Six more ways to look at yourself" (v9 mock-ups, screen 18): six mirrors side by side, each showing its newest look.
/// Clicking one opens it.
struct SixMirrors: View {
    let thoughts: [SelfCardRecord]
    let looks: [MirrorLookRecord]          // newest first
    let placements: [MirrorPlacementRecord]
    let onOpen: (String) -> Void
    let onBack: () -> Void

    static let title = "Six more ways to look at yourself"
    static let ids = ["influence", "layers", "views", "frames", "opposite", "stops"]
    static var models: [MirrorModel] { ids.compactMap { id in MirrorModel.builtIn.first { $0.id == id } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoomHeader(room: .mirror, title: Self.title) { BackLink(text: "All mirrors", action: onBack) }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 3), spacing: 14) {
                    ForEach(Self.models) { m in
                        Button { onOpen(m.id) } label: { card(m) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Open \(m.name). \(m.question)")
                    }
                }
                .padding(.bottom, 14)
            }
        }
        .padding(.horizontal, 28).padding(.top, 18)
    }

    private func card(_ m: MirrorModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                MirrorIcon(model: m).frame(width: 62, height: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.name).font(Theme.serif(19)).foregroundStyle(Theme.ink)
                    Text(m.question).font(.ui(13)).foregroundStyle(Theme.violetDeep)
                }
            }
            .frame(minHeight: 58, alignment: .top)
            Spacer(minLength: 0)
            if m.shape == .scale { scale(m) } else { boxes(m) }
            Spacer(minLength: 0)
            Text(m.credit).font(.ui(12)).foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 345, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
        .contentShape(Rectangle())
    }

    /// The thoughts in one part of the newest look, in the order they were placed.
    private func placed(_ m: MirrorModel, _ partId: String) -> [(place: MirrorPlacementRecord, text: String)] {
        guard let look = looks.first(where: { $0.mirrorId == m.id }) else { return [] }
        return placements.filter { $0.lookId == look.id && $0.partId == partId }.compactMap { p in
            thoughts.first { $0.id == p.selfCardId }.map { (p, $0.text) }
        }
    }

    private func color(_ t: MirrorTone) -> Color {
        switch t {
        case .plain, .accent: return Theme.violet
        case .good: return Theme.teal
        case .bad: return Theme.coral
        }
    }

    // MARK: Boxes

    private func boxes(_ m: MirrorModel) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(m.partRows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 8) { ForEach(row) { p in box(m, p) } }
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func box(_ m: MirrorModel, _ p: MirrorPart) -> some View {
        let inside = placed(m, p.id)
        return VStack(alignment: .leading, spacing: 4) {
            Text(p.title).font(.ui(12, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(p.tone == .plain ? Theme.muted : (p.tone == .accent ? Theme.violetDeep : (p.tone == .bad ? Theme.coralInk : Theme.teal)))
            if let first = inside.first {
                Text(first.text).font(.ui(12.5, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(2)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(color(p.tone), lineWidth: 1))
                if inside.count > 1 { Text("+ \(inside.count - 1) more").font(.ui(11)).foregroundStyle(Theme.muted) }
            } else {
                Text("Add a thought").font(.ui(12.5)).foregroundStyle(Theme.muted).lineLimit(1)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.muted.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(p.tone == .accent ? Theme.violetPale : Theme.paper))
    }

    // MARK: The line

    private func scale(_ m: MirrorModel) -> some View {
        let all = m.parts.flatMap { placed(m, $0.id) }
        let shown = Array(all.sorted { $0.place.position < $1.place.position }.prefix(2))
        return VStack(alignment: .leading, spacing: 10) {
            if shown.isEmpty {
                Text("Add a thought").font(.ui(12.5)).foregroundStyle(Theme.muted)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.muted.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .frame(maxWidth: .infinity)
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(shown, id: \.place.id) { s in
                        Text(s.text).font(.ui(12.5, weight: .semibold)).foregroundStyle(Theme.ink).lineLimit(2)
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.violet, lineWidth: 1))
                    }
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: 0xA897FB)).frame(height: 5)
                    ForEach(all, id: \.place.id) { s in
                        Circle().fill(Theme.violet).frame(width: 18, height: 18)
                            .offset(x: (geo.size.width - 18) * CGFloat(min(1, max(0, s.place.position))))
                    }
                }
                .frame(height: geo.size.height)
            }
            .frame(height: 20)
            HStack {
                Text(m.ends.0)
                Spacer(minLength: 8)
                Text(m.ends.1)
            }
            .font(.ui(12, weight: .bold)).foregroundStyle(Theme.muted)
            if all.count > shown.count { Text("+ \(all.count - shown.count) more").font(.ui(11)).foregroundStyle(Theme.muted) }
        }
    }
}

/// The way in, at the top of "All mirrors".
struct SixMirrorsDoor: View {
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(SixMirrors.title).font(Theme.serif(21)).foregroundStyle(Theme.ink)
                    Text(SixMirrors.models.map(\.name).joined(separator: ", ") + ".")
                        .font(.ui(13)).foregroundStyle(Theme.violetDeep)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text("See all six").font(.ui(14, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.violet))
                    .fixedSize()
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.violetPale))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
