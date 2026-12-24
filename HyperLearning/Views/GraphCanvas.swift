import SwiftUI

/// The learner's graph on a white canvas. Ideas are teal nodes; drag to move, tap to select,
/// tap an arrow's label to edit it. Crystal (page-backed) arrows are solid double lines; fluid hunches
/// are dashes. While Zu-zu plays, the current idea glows coral; during Play, nodes fill or drain.
struct GraphCanvas: View {
    @Bindable var ws: Workspace
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    @State private var drag: [String: CGSize] = [:]

    @State private var size = CGSize(width: 600, height: 480)

    private static let hit = GraphLayout.hit
    static let radius = GraphLayout.radius

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Theme.canvas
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

                ForEach(arrows) { a in arrowLabel(a) }
                ForEach(cards) { c in node(c, in: geo.size) }

                if cards.isEmpty { emptyHint }

                if ws.connectFromId != nil {
                    Text("Now tap the thought this connection points to.")
                        .font(Theme.label(14))
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(Capsule().fill(Theme.gold))
                        .foregroundStyle(Theme.ink)
                        .padding(14)
                }
            }
            .coordinateSpace(name: "graph")
            .onAppear { ws.canvasSize = geo.size; size = geo.size }
            .onChange(of: geo.size) { _, s in ws.canvasSize = s; size = s }
        }
        .clipped()
    }

    private var emptyHint: some View {
        VStack(spacing: 10) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.ui(44))
                .foregroundStyle(Theme.teal)
            Text("Your graph is empty")
                .font(Theme.serif(26))
                .foregroundStyle(Theme.ink)
            Text("Answer the lens question on the left and tap Add a thought.\nThen select a thought and draw connections between thoughts.")
                .multilineTextAlignment(.center)
                .font(.ui(15))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    // MARK: Geometry

    private func center(_ c: CardRecord) -> CGPoint {
        let d = drag[c.id] ?? .zero
        let p = placed(c)
        return CGPoint(x: p.x + d.width, y: p.y + d.height)
    }

    /// Where a thought is drawn before any drag: its saved spot, drawn in when the canvas is smaller than the graph.
    private func placed(_ c: CardRecord) -> CGPoint {
        let f = GraphLayout.fit(cards.map { CGPoint(x: $0.x, y: $0.y) }, in: size)
        return GraphLayout.inside(CGPoint(x: CGFloat(c.x) * f.width, y: CGFloat(c.y) * f.height), size)
    }

    private func labelSize(_ c: CardRecord) -> CGSize {
        GraphLayout.labelSize(c.text, footer: c.page > 0 || ws.meters[c.id] != nil)
    }

    private func bothWays(_ a: ArrowRecord) -> Bool {
        arrows.contains { $0.fromCardId == a.toCardId && $0.toCardId == a.fromCardId }
    }

    private func card(_ id: String) -> CardRecord? { cards.first { $0.id == id } }

    private func endpoints(_ a: ArrowRecord) -> (CGPoint, CGPoint)? {
        guard let f = card(a.fromCardId), let t = card(a.toCardId) else { return nil }
        return GraphLayout.ends(from: center(f), label: labelSize(f), to: center(t), label: labelSize(t), apart: bothWays(a))
    }

    private func drawArrow(_ a: ArrowRecord, in gc: inout GraphicsContext) {
        guard let pts = endpoints(a) else { return }
        let start = pts.0, end = pts.1
        let active = ws.activeArrowId == a.id
        let selected = ws.selectedArrowId == a.id
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        let width = CGFloat(1 + a.strength.weight * 2.5)
        let headColor: Color

        if active {
            gc.stroke(line, with: .color(Theme.coral), style: StrokeStyle(lineWidth: width + 2.5, lineCap: .round))
            headColor = Theme.coral
        } else if a.page > 0 {
            // Crystal: a solid double line.
            gc.stroke(line, with: .color(Theme.crystal.opacity(selected ? 1 : 0.85)), style: StrokeStyle(lineWidth: width + 3))
            gc.stroke(line, with: .color(Theme.canvas), style: StrokeStyle(lineWidth: max(1, width - 0.5)))
            headColor = Theme.crystal
        } else {
            // Fluid: a dash with a soft edge.
            gc.stroke(line, with: .color(Theme.teal.opacity(0.1)), style: StrokeStyle(lineWidth: width + 7, lineCap: .round))
            gc.stroke(line, with: .color(Theme.teal.opacity(selected ? 1 : 0.85)),
                      style: StrokeStyle(lineWidth: width + 1, lineCap: .round, dash: [7, 6]))
            headColor = Theme.teal
        }

        let angle = atan2(end.y - start.y, end.x - start.x)
        let size: CGFloat = 11 + width
        var head = Path()
        head.move(to: end)
        head.addLine(to: CGPoint(x: end.x - size * cos(angle - .pi / 7), y: end.y - size * sin(angle - .pi / 7)))
        head.addLine(to: CGPoint(x: end.x - size * cos(angle + .pi / 7), y: end.y - size * sin(angle + .pi / 7)))
        head.closeSubpath()
        gc.fill(head, with: .color(headColor))
    }

    @ViewBuilder
    private func arrowLabel(_ a: ArrowRecord) -> some View {
        if let pts = endpoints(a) {
            let mid = GraphLayout.labelSpot(pts, apart: bothWays(a))
            let selected = ws.selectedArrowId == a.id
            HStack(spacing: 4) {
                Text(a.effect.symbol).font(.ui(14, weight: .heavy))
                    .foregroundStyle(a.effect == .raises ? Theme.teal : Theme.coralInk)
                Text(a.strength.short).font(.ui(12, weight: .bold)).foregroundStyle(Theme.ink)
                if let f = a.feeling {
                    Circle().fill(f.wheelColor).overlay(Circle().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1)).frame(width: 10, height: 10)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().strokeBorder(selected ? Theme.ink : Theme.rule, lineWidth: selected ? 2 : 1))
            .contentShape(Capsule())
            .onTapGesture {
                ws.selectedArrowId = a.id
                ws.selectedCardId = nil
                ws.connectFromId = nil
            }
            .position(mid)
        }
    }

    /// The drag offset, limited so the node stays inside the canvas.
    private func clamped(_ c: CardRecord, _ t: CGSize, in size: CGSize) -> CGSize {
        let p = placed(c)
        let to = GraphLayout.inside(CGPoint(x: p.x + t.width, y: p.y + t.height), size)
        return CGSize(width: to.x - p.x, height: to.y - p.y)
    }

    private func node(_ c: CardRecord, in size: CGSize) -> some View {
        let gap = ws.step == .ask && ws.currentBreak?.kind == .deadEnd && ws.currentBreak?.cardIds.first == c.id
        return IdeaNode(text: c.text,
                        page: c.page,
                        isEnd: c.isEnd,
                        meter: ws.meters[c.id],
                        selected: ws.selectedCardId == c.id,
                        active: ws.activeCardId == c.id,
                        isSource: ws.connectFromId == c.id,
                        isGap: gap)
            .frame(width: Self.hit.width, height: Self.hit.height, alignment: .top)
            .contentShape(Rectangle())
            .onTapGesture { ws.tapCard(c.id, arrows: arrows) }
            .gesture(
                // Measured in the canvas's own space, not the moving node's, so the node doesn't fight the pointer.
                // Kept inside the canvas while dragging, so nothing snaps on release.
                DragGesture(minimumDistance: 4, coordinateSpace: .named("graph"))
                    .onChanged { v in
                        var t = Transaction()
                        t.disablesAnimations = true
                        withTransaction(t) { drag[c.id] = clamped(c, v.translation, in: size) }
                    }
                    .onEnded { v in
                        let d = clamped(c, v.translation, in: size)
                        var t = Transaction()
                        t.disablesAnimations = true
                        withTransaction(t) {
                            // Save every thought where it is drawn, so nothing else jumps when this one lands.
                            let spots = cards.map { ($0, placed($0)) }
                            for (card, p) in spots { card.x = Double(p.x); card.y = Double(p.y) }
                            c.x += Double(d.width)
                            c.y += Double(d.height)
                            drag[c.id] = nil
                        }
                    }
            )
            // The node's circle sits at (x, y); the label hangs below it.
            .position(x: center(c).x, y: center(c).y + Self.hit.height / 2 - (Self.radius + 4))
    }
}

/// One idea: a node with its label underneath.
struct IdeaNode: View {
    let text: String
    let page: Int
    let isEnd: Bool
    let meter: Double?
    let selected: Bool
    let active: Bool
    let isSource: Bool
    let isGap: Bool

    private var fill: Color {
        guard let m = meter else { return Theme.teal }
        if m > 0.05 { return Theme.coral }
        if m < -0.05 { return Color(hex: 0x4F7BD9) }
        return Theme.teal
    }

    var body: some View {
        let r = GraphCanvas.radius * (1 + CGFloat(min(1, abs(meter ?? 0))) * 0.35)
        VStack(spacing: 5) {
            ZStack {
                if active {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.coral.opacity(0.7), Theme.coral.opacity(0)],
                                             center: .center, startRadius: 0, endRadius: r * 2.6))
                        .frame(width: r * 5.2, height: r * 5.2)
                }
                if isGap {
                    Circle()
                        .strokeBorder(Theme.coral, style: StrokeStyle(lineWidth: 2.5, dash: [5, 4]))
                        .frame(width: r * 2 + 16, height: r * 2 + 16)
                    Text("?").font(.ui(13, weight: .heavy)).foregroundStyle(Theme.coral)
                        .offset(x: r + 10, y: -r - 6)
                }
                Circle()
                    .fill(fill)
                    .frame(width: r * 2, height: r * 2)
                    .shadow(color: fill.opacity(active ? 0.6 : 0.25), radius: active ? 12 : 4, y: active ? 0 : 1)
                if selected || isSource {
                    Circle()
                        .strokeBorder(isSource ? Theme.gold : Theme.ink, lineWidth: 3)
                        .frame(width: r * 2 + 8, height: r * 2 + 8)
                }
                if isEnd {
                    Image(systemName: "flag.checkered")
                        .font(.ui(11))
                        .foregroundStyle(.white)
                }
            }
            .frame(height: GraphCanvas.radius * 2 + 8)
            Text(text)
                .font(.ui(14, weight: .semibold))
                .foregroundStyle(fill == Theme.coral ? Theme.coralInk : Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.canvas.opacity(0.9)))
            HStack(spacing: 6) {
                if page > 0 { Text("p.\(page)") }
                if let m = meter { Text(String(format: "%+.2f", m)).monospacedDigit() }
            }
            .font(.ui(11))
            .foregroundStyle(Theme.muted)
        }
        .animation(.easeInOut(duration: 0.4), value: meter)
        .animation(.spring(duration: 0.3), value: active)
    }
}
