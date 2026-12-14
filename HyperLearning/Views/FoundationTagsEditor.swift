import SwiftUI

extension FoundationFramework {
    /// Each framework's chip color.
    var color: Color {
        switch self {
        case .schwartz: return Theme.violet
        case .haidt: return Theme.gold
        case .riasec: return Theme.teal
        }
    }
}

/// Values and foundations on a self card or an arrow. Zu-zu suggests up to three (dashed);
/// the learner confirms (check) or drops (x) each one, and can add any tag from the menu.
/// Nothing counts in the Office until the learner has confirmed it.
struct FoundationTagsEditor: View {
    /// The words the tags are about: a reflection, or "Fire fast raises Team performance".
    let text: String
    @Binding var tagsRaw: String
    @Binding var suggestedRaw: String
    var compact = false
    var onChange: (String) -> Void = { _ in }

    @State private var asking = false

    private var tags: [FoundationTag] { FoundationTag.list(tagsRaw) }
    private var suggested: [FoundationTag] {
        FoundationTag.list(suggestedRaw).filter { s in !tags.contains { $0.foundation == s.foundation } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            if !compact {
                Text("Which values does it touch?").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.ink)
            }
            FlowRow(spacing: 6) {
                ForEach(tags) { t in confirmedChip(t) }
                ForEach(suggested) { t in suggestedChip(t) }
                addMenu
            }
            if asking {
                Text("\(Agent.name) is looking for values\u{2026}").font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
        }
        .task(id: text) { await suggestIfNeeded() }
    }

    private func confirmedChip(_ t: FoundationTag) -> some View {
        let c = t.foundation.framework.color
        return HStack(spacing: 4) {
            Image(systemName: t.upholds ? "arrow.up" : "arrow.down").font(.system(size: 9, weight: .bold))
            Text(t.foundation.title).font(.system(size: compact ? 10 : 12, weight: .bold))
            Button { remove(t) } label: { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)) }
                .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Capsule().fill(c))
        .help(t.upholds ? "Upholds \(t.foundation.title.lowercased()): \(t.foundation.gloss)"
                        : "Works against \(t.foundation.title.lowercased()): \(t.foundation.gloss)")
        .onTapGesture { flip(t) }
    }

    private func suggestedChip(_ t: FoundationTag) -> some View {
        let c = t.foundation.framework.color
        return HStack(spacing: 4) {
            Image(systemName: t.upholds ? "arrow.up" : "arrow.down").font(.system(size: 9, weight: .bold))
            Text(t.foundation.title).font(.system(size: compact ? 10 : 12, weight: .bold))
            Button { confirm(t) } label: { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
                .buttonStyle(.plain)
            Button { dismiss(t) } label: { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)) }
                .buttonStyle(.plain)
        }
        .foregroundStyle(c)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Capsule().strokeBorder(c, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
        .help("\(Agent.name)'s suggestion. Check to keep it.")
    }

    private var addMenu: some View {
        Menu {
            ForEach(FoundationFramework.allCases) { fw in
                Section(fw.title) {
                    ForEach(fw.foundations) { f in
                        Menu("\(f.title): \(f.gloss)") {
                            Button("Upholds it") { add(FoundationTag(f, upholds: true)) }
                            Button("Works against it") { add(FoundationTag(f, upholds: false)) }
                        }
                    }
                }
            }
        } label: {
            Label("Value", systemImage: "plus")
                .font(.system(size: compact ? 10 : 12, weight: .bold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(Theme.segment))
        }
        .fixedSize()
    }

    // MARK: Changes

    private func setTags(_ list: [FoundationTag], note: String) {
        tagsRaw = FoundationTag.store(list)
        onChange(note)
    }

    private func add(_ t: FoundationTag) {
        var list = tags.filter { $0.foundation != t.foundation }
        list.append(t)
        setTags(list, note: "added \(t.raw)")
    }

    private func confirm(_ t: FoundationTag) {
        var list = tags
        list.append(t)
        setTags(list, note: "confirmed \(t.raw)")
    }

    private func remove(_ t: FoundationTag) {
        setTags(tags.filter { $0.foundation != t.foundation }, note: "removed \(t.raw)")
    }

    /// Tapping a confirmed tag flips upholds / works against.
    private func flip(_ t: FoundationTag) {
        setTags(tags.map { $0.foundation == t.foundation ? FoundationTag(t.foundation, upholds: !t.upholds) : $0 },
                note: "flipped \(t.foundation.rawValue)")
    }

    private func dismiss(_ t: FoundationTag) {
        let left = FoundationTag.list(suggestedRaw).filter { $0.foundation != t.foundation }
        suggestedRaw = left.isEmpty ? "-" : FoundationTag.store(left)
    }

    /// Ask once per text. "-" records that Zu-zu asked and found nothing, so it doesn't ask again.
    private func suggestIfNeeded() async {
        guard suggestedRaw.isEmpty, tagsRaw.isEmpty, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        asking = true
        let found = await AITasks.shared.suggestTags(for: text)
        asking = false
        suggestedRaw = found.isEmpty ? "-" : FoundationTag.store(found)
    }
}

/// Lays chips out left to right, wrapping onto new lines.
struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + s.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
