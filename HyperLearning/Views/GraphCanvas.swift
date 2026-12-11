import SwiftUI

/// The learner's cards and arrows. Drag a card to move it; tap to select; tap an arrow's label to edit it.
/// Green arrows raise, red arrows lower; thicker is stronger; dashed means no page backs it yet.
struct GraphCanvas: View {
    @Bindable var ws: Workspace
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    @State private var drag: [String: CGSize] = [:]

    static let cardSize = CGSize(width: 160, height: 72)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color(.systemGroupedBackground)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        ws.selectedCardId = nil
                        ws.selectedArrowId = nil
                        ws.connectFromId = nil
                    }

                Canvas { gc, _ in
                    for a in arrows { drawArrow(a, in: &gc) }
                }
                .allowsHitTesting(false)

                ForEach(arrows) { a in
                    arrowLabel(a)
                }

                ForEach(cards) { c in
                    cardView(c, in: geo.size)
                }

                if cards.isEmpty {
                    emptyHint
                }

                if ws.connectFromId != nil {
                    Text("Now tap the card this arrow points to.")
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(Color.accentColor.opacity(0.9)))
                        .foregroundStyle(.white)
                        .padding(12)
                }
            }
            .onAppear { ws.canvasSize = geo.size }
            .onChange(of: geo.size) { _, size in ws.canvasSize = size }
        }
        .clipped()
    }

    private var emptyHint: some View {
        VStack(spacing: 8) {
            Image(systemName: "rectangle.connected.to.line.below")
                .font(.largeTitle)
            Text("Your graph is empty")
                .font(.headline)
            Text("Read the PDF, answer the lens prompt above, and tap **Card**.\nThen select a card and draw arrows between cards.")
                .multilineTextAlignment(.center)
                .font(.callout)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    // MARK: Geometry

    private func position(_ c: CardRecord) -> CGPoint {
        let d = drag[c.id] ?? .zero
        return CGPoint(x: CGFloat(c.x) + d.width, y: CGFloat(c.y) + d.height)
    }

    private func card(_ id: String) -> CardRecord? { cards.first { $0.id == id } }

    /// Start and end points, trimmed to the card edges and nudged apart when two cards point at each other.
    private func endpoints(_ a: ArrowRecord) -> (CGPoint, CGPoint)? {
        guard let f = card(a.fromCardId), let t = card(a.toCardId) else { return nil }
        var p1 = position(f)
        var p2 = position(t)
        let dx = p2.x - p1.x, dy = p2.y - p1.y
        let len = max(1, hypot(dx, dy))
        if arrows.contains(where: { $0.fromCardId == a.toCardId && $0.toCardId == a.fromCardId }) {
            let nx = -dy / len * 9, ny = dx / len * 9
            p1.x += nx; p1.y += ny; p2.x += nx; p2.y += ny
        }
        let hw = Self.cardSize.width / 2 + 4, hh = Self.cardSize.height / 2 + 4
        let sx = dx == 0 ? CGFloat.greatestFiniteMagnitude : hw / abs(dx)
        let sy = dy == 0 ? CGFloat.greatestFiniteMagnitude : hh / abs(dy)
        let s = min(sx, sy, 0.45)
        return (CGPoint(x: p1.x + dx * s, y: p1.y + dy * s), CGPoint(x: p2.x - dx * s, y: p2.y - dy * s))
    }

    private func drawArrow(_ a: ArrowRecord, in gc: inout GraphicsContext) {
        guard let pts = endpoints(a) else { return }
        let start = pts.0, end = pts.1
        let active = ws.activeArrowId == a.id
        let selected = ws.selectedArrowId == a.id
        let color: Color = active ? .orange : a.effect.color
        let width = CGFloat(1.5 + a.strength.weight * 4) + (active || selected ? 2 : 0)
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        let dash: [CGFloat] = a.page > 0 ? [] : [7, 5]
        gc.stroke(line, with: .color(color.opacity(selected || active ? 1 : 0.75)),
                  style: StrokeStyle(lineWidth: width, lineCap: .round, dash: dash))

        let angle = atan2(end.y - start.y, end.x - start.x)
        let size: CGFloat = 10 + width
        var head = Path()
        head.move(to: end)
        head.addLine(to: CGPoint(x: end.x - size * cos(angle - .pi / 7), y: end.y - size * sin(angle - .pi / 7)))
        head.addLine(to: CGPoint(x: end.x - size * cos(angle + .pi / 7), y: end.y - size * sin(angle + .pi / 7)))
        head.closeSubpath()
        gc.fill(head, with: .color(color))
    }

    @ViewBuilder
    private func arrowLabel(_ a: ArrowRecord) -> some View {
        if let pts = endpoints(a) {
            let mid = CGPoint(x: (pts.0.x + pts.1.x) / 2, y: (pts.0.y + pts.1.y) / 2)
            HStack(spacing: 3) {
                Text(a.effect.symbol).fontWeight(.heavy)
                Text(a.strength.short)
                if let f = a.feeling {
                    Circle().fill(f.color).frame(width: 8, height: 8)
                }
            }
            .font(.caption)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color(.systemBackground)))
            .overlay(Capsule().strokeBorder(a.effect.color, lineWidth: ws.selectedArrowId == a.id ? 2.5 : 1))
            .contentShape(Capsule())
            .onTapGesture {
                ws.selectedArrowId = a.id
                ws.selectedCardId = nil
                ws.connectFromId = nil
            }
            .position(mid)
        }
    }

    private func cardView(_ c: CardRecord, in size: CGSize) -> some View {
        CardChip(text: c.text,
                 page: c.page,
                 isEnd: c.isEnd,
                 meter: ws.meters[c.id],
                 selected: ws.selectedCardId == c.id,
                 active: ws.activeCardId == c.id,
                 isSource: ws.connectFromId == c.id,
                 lensColor: ws.framework.steps.first { $0.id == c.lensId }?.color ?? .gray)
            .frame(width: Self.cardSize.width, height: Self.cardSize.height)
            .contentShape(Rectangle())
            .onTapGesture { ws.tapCard(c.id, arrows: arrows) }
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { v in drag[c.id] = v.translation }
                    .onEnded { v in
                        let hw = Double(Self.cardSize.width / 2), hh = Double(Self.cardSize.height / 2)
                        c.x = min(max(hw, c.x + Double(v.translation.width)), max(hw, Double(size.width) - hw))
                        c.y = min(max(hh, c.y + Double(v.translation.height)), max(hh, Double(size.height) - hh))
                        drag[c.id] = nil
                    }
            )
            .position(position(c))
    }
}

struct CardChip: View {
    let text: String
    let page: Int
    let isEnd: Bool
    let meter: Double?
    let selected: Bool
    let active: Bool
    let isSource: Bool
    let lensColor: Color

    private var border: Color {
        if active { return .orange }
        if isSource { return .accentColor }
        if selected { return .accentColor }
        return lensColor.opacity(0.6)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(.secondarySystemGroupedBackground))
            if let m = meter {
                GeometryReader { g in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Rectangle()
                            .fill(m >= 0 ? Color.green.opacity(0.38) : Color.red.opacity(0.38))
                            .frame(height: g.size.height * CGFloat(min(1, abs(m))))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            VStack(spacing: 3) {
                Text(text)
                    .font(.callout.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 6) {
                    if page > 0 { Text("p.\(page)") }
                    if isEnd { Image(systemName: "flag.checkered") }
                    if let m = meter { Text(String(format: "%+.2f", m)).monospacedDigit() }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .padding(8)
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(border, lineWidth: selected || active || isSource ? 3 : 1.5)
        }
        .shadow(color: active ? Color.orange.opacity(0.7) : Color.black.opacity(0.1), radius: active ? 14 : 3, y: 1)
        .scaleEffect(active ? 1.06 : 1)
        .animation(.spring(duration: 0.3), value: active)
    }
}
