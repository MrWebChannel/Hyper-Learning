import SwiftUI

/// The learner's graph on the dark stage. Ideas are glowing teal nodes; drag to move, tap to select,
/// tap an arrow's label to edit it. Crystal (page-backed) arrows are solid double lines; fluid hunches
/// are glowing dashes. While Zu-zu plays, the current idea glows coral; during Play, nodes fill or drain.
struct GraphCanvas: View {
    @Bindable var ws: Workspace
    let cards: [CardRecord]
    let arrows: [ArrowRecord]
    @State private var drag: [String: CGSize] = [:]

    static let hit = CGSize(width: 170, height: 96)    // a node's touch area, label included
    static let radius: CGFloat = 17

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Theme.stage
                    .contentShape(Rectangle())
                    .onTapGesture {
                        ws.selectedCardId = nil
                        ws.selectedArrowId = nil
                        ws.connectFromId = nil
                    }

                Ellipse()
                    .fill(Theme.tealBright.opacity(0.06))
                    .frame(width: geo.size.width * 0.8, height: 70)
                    .position(x: geo.size.width / 2, y: geo.size.height - 50)
                    .allowsHitTesting(false)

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
            .onAppear { ws.canvasSize = geo.size }
            .onChange(of: geo.size) { _, size in ws.canvasSize = size }
        }
        .clipped()
    }

    private var emptyHint: some View {
        VStack(spacing: 10) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 44))
                .foregroundStyle(Theme.tealBright)
            Text("Your graph is empty")
                .font(Theme.serif(26))
                .foregroundStyle(.white)
            Text("Answer the lens question on the left and tap Add a thought.\nThen select a thought and draw connections between thoughts.")
                .multilineTextAlignment(.center)
                .font(.system(size: 15))
                .foregroundStyle(Theme.mutedOnDark)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }

    // MARK: Geometry

    private func center(_ c: CardRecord) -> CGPoint {
        let d = drag[c.id] ?? .zero
        return CGPoint(x: CGFloat(c.x) + d.width, y: CGFloat(c.y) + d.height)
    }

    private func card(_ id: String) -> CardRecord? { cards.first { $0.id == id } }

    private func endpoints(_ a: ArrowRecord) -> (CGPoint, CGPoint)? {
        guard let f = card(a.fromCardId), let t = card(a.toCardId) else { return nil }
        var p1 = center(f)
        var p2 = center(t)
        let dx = p2.x - p1.x, dy = p2.y - p1.y
        let len = max(1, hypot(dx, dy))
        if arrows.contains(where: { $0.fromCardId == a.toCardId && $0.toCardId == a.fromCardId }) {
            let nx = -dy / len * 7, ny = dx / len * 7
            p1.x += nx; p1.y += ny; p2.x += nx; p2.y += ny
        }
        let s = min((Self.radius + 6) / len, 0.45)
        return (CGPoint(x: p1.x + dx * s, y: p1.y + dy * s), CGPoint(x: p2.x - dx * s, y: p2.y - dy * s))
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
            gc.stroke(line, with: .color(Theme.stage), style: StrokeStyle(lineWidth: max(1, width - 0.5)))
            headColor = Theme.crystal
        } else {
            // Fluid: a glowing dash.
            gc.stroke(line, with: .color(Theme.tealBright.opacity(0.18)), style: StrokeStyle(lineWidth: width + 7, lineCap: .round))
            gc.stroke(line, with: .color(Theme.tealBright.opacity(selected ? 1 : 0.85)),
                      style: StrokeStyle(lineWidth: width + 1, lineCap: .round, dash: [7, 6]))
            headColor = Theme.tealBright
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
            let mid = CGPoint(x: (pts.0.x + pts.1.x) / 2, y: (pts.0.y + pts.1.y) / 2)
            let selected = ws.selectedArrowId == a.id
            HStack(spacing: 4) {
                Text(a.effect.symbol).font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(a.effect == .raises ? Theme.tealBright : Theme.coralText)
                Text(a.strength.short).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.tealLabel)
                if let f = a.feeling {
                    Circle().fill(f.wheelColor).frame(width: 9, height: 9)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Theme.stageRaised))
            .overlay(Capsule().strokeBorder(selected ? Color.white : Color.white.opacity(0.15), lineWidth: selected ? 2 : 1))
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
        let hw = Self.hit.width / 2, hh = Self.hit.height / 2
        let x = min(max(hw, CGFloat(c.x) + t.width), max(hw, size.width - hw))
        let y = min(max(Self.radius + 6, CGFloat(c.y) + t.height), max(hh, size.height - hh))
        return CGSize(width: x - CGFloat(c.x), height: y - CGFloat(c.y))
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

/// One idea: a glowing node with its label underneath.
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
        guard let m = meter else { return Theme.tealBright }
        if m > 0.05 { return Theme.coral }
        if m < -0.05 { return Color(hex: 0x4F7BD9) }
        return Theme.tealBright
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
                    Text("?").font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.coral)
                        .offset(x: r + 10, y: -r - 6)
                }
                Circle()
                    .fill(fill)
                    .frame(width: r * 2, height: r * 2)
                    .shadow(color: fill.opacity(0.6), radius: active ? 12 : 5)
                if selected || isSource {
                    Circle()
                        .strokeBorder(isSource ? Theme.gold : Color.white, lineWidth: 3)
                        .frame(width: r * 2 + 8, height: r * 2 + 8)
                }
                if isEnd {
                    Image(systemName: "flag.checkered")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.stage)
                }
            }
            .frame(height: GraphCanvas.radius * 2 + 8)
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(fill == Theme.coral ? Color(hex: 0xFFB4A3) : Theme.tealLabel)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            HStack(spacing: 6) {
                if page > 0 { Text("p.\(page)") }
                if let m = meter { Text(String(format: "%+.2f", m)).monospacedDigit() }
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.mutedOnDark)
        }
        .animation(.easeInOut(duration: 0.4), value: meter)
        .animation(.spring(duration: 0.3), value: active)
    }
}
