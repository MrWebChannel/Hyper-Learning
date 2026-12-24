import SwiftUI

/// The small drawing on each mirror's card. Drawn on a 150 x 84 grid and scaled to fit.
struct MirrorIcon: View {
    let model: MirrorModel
    /// On a violet background the palest shapes turn white, or they would vanish.
    var onViolet = false

    private static let dark = Theme.violet
    private static let mid = Color(hex: 0xA897FB)
    private static let pale = Theme.violetPale

    var body: some View {
        Canvas { gc, size in
            let s: CGFloat = min(size.width / 150, size.height / 84)
            let pen = Pen(s: s, dx: (size.width - 150 * s) / 2, dy: (size.height - 84 * s) / 2)
            draw(&gc, pen)
        }
        .accessibilityHidden(true)
    }

    private struct Pen {
        let s: CGFloat, dx: CGFloat, dy: CGFloat

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: dx + x * s, y: dy + y * s) }

        func box(_ gc: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
            let r = CGRect(x: dx + x * s, y: dy + y * s, width: w * s, height: h * s)
            gc.fill(Path(roundedRect: r, cornerRadius: 4 * s), with: .color(c))
        }

        func frame(_ gc: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
            let r = CGRect(x: dx + x * s, y: dy + y * s, width: w * s, height: h * s)
            gc.stroke(Path(roundedRect: r, cornerRadius: 5 * s), with: .color(c), lineWidth: 5 * s)
        }

        func dot(_ gc: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: Color) {
            gc.fill(Path(ellipseIn: CGRect(x: dx + (x - r) * s, y: dy + (y - r) * s, width: 2 * r * s, height: 2 * r * s)), with: .color(c))
        }

        func line(_ gc: inout GraphicsContext, _ points: [(CGFloat, CGFloat)], _ c: Color, _ w: CGFloat, dash: [CGFloat] = []) {
            var p = Path()
            for (i, q) in points.enumerated() {
                if i == 0 { p.move(to: pt(q.0, q.1)) } else { p.addLine(to: pt(q.0, q.1)) }
            }
            gc.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: w * s, lineCap: .round, dash: dash.map { $0 * s }))
        }

        func shape(_ gc: inout GraphicsContext, _ points: [(CGFloat, CGFloat)], _ c: Color) {
            var p = Path()
            for (i, q) in points.enumerated() {
                if i == 0 { p.move(to: pt(q.0, q.1)) } else { p.addLine(to: pt(q.0, q.1)) }
            }
            p.closeSubpath()
            gc.fill(p, with: .color(c))
        }
    }

    private func draw(_ gc: inout GraphicsContext, _ p: Pen) {
        let dark = Self.dark, mid = Self.mid, pale = onViolet ? Color.white : Self.pale
        switch model.id {
        case "lotus":
            for i in 0..<9 {
                let x = CGFloat(39 + (i % 3) * 25), y = CGFloat(5 + (i / 3) * 25)
                p.box(&gc, x, y, 22, 22, i == 4 ? dark : pale)
            }
        case "johari":
            p.box(&gc, 38, 6, 42, 42, dark); p.box(&gc, 83, 6, 28, 42, pale)
            p.box(&gc, 38, 51, 42, 28, mid); p.box(&gc, 83, 51, 28, 28, pale)
        case "swot":
            p.box(&gc, 38, 6, 35, 34, dark); p.box(&gc, 76, 6, 35, 34, pale)
            p.box(&gc, 38, 43, 35, 34, mid); p.box(&gc, 76, 43, 35, 34, pale)
        case "influence":
            let spots: [(CGFloat, CGFloat)] = [(75, 10), (110, 26), (110, 58), (75, 74), (40, 58), (40, 26)]
            for q in spots { p.line(&gc, [(75, 42), q], mid, 3); p.dot(&gc, q.0, q.1, 8, mid) }
            p.dot(&gc, 75, 42, 13, dark)
        case "layers":
            p.box(&gc, 46, 8, 58, 18, pale); p.box(&gc, 36, 32, 78, 18, mid); p.box(&gc, 26, 56, 98, 20, dark)
        case "ladder":
            p.line(&gc, [(58, 80), (64, 4)], dark, 4); p.line(&gc, [(92, 80), (86, 4)], dark, 4)
            for i in 0..<5 {
                let k = CGFloat(i), y: CGFloat = 70 - k * 15
                p.line(&gc, [(59 + k * 1.3, y), (91 - k * 1.3, y)], mid, 4)
            }
        case "iceberg":
            p.line(&gc, [(20, 30), (130, 30)], mid, 2.5, dash: [5, 5])
            p.shape(&gc, [(60, 30), (74, 8), (92, 30)], mid)
            p.shape(&gc, [(42, 34), (108, 34), (94, 66), (74, 80), (52, 62)], dark)
        case "whys":
            for i in 0..<5 { p.box(&gc, CGFloat(26 + i * 20), CGFloat(6 + i * 15), 26, 11, i == 4 ? dark : mid) }
        case "premortem":
            p.line(&gc, [(20, 62), (44, 56), (64, 26), (88, 20)], mid, 4)
            p.line(&gc, [(96, 12), (112, 28)], Theme.coral, 5); p.line(&gc, [(112, 12), (96, 28)], Theme.coral, 5)
            p.line(&gc, [(104, 40), (96, 60), (78, 68), (52, 70)], dark, 3, dash: [5, 6])
        case "opposite":
            p.box(&gc, 22, 8, 44, 26, dark); p.box(&gc, 84, 8, 44, 26, mid)
            p.line(&gc, [(44, 38), (68, 56)], Theme.ink, 3); p.line(&gc, [(106, 38), (82, 56)], Theme.ink, 3)
            p.box(&gc, 50, 56, 50, 22, pale)
        case "stops":
            let fills: [Color] = [dark, mid, pale]
            for i in 0..<3 {
                let y = CGFloat(i) * 25
                p.box(&gc, 22, 8 + y, 46, 18, fills[i]); p.line(&gc, [(72, 17 + y), (104, 42)], Theme.ink, 2.5)
            }
            p.dot(&gc, 116, 42, 11, dark)
        case "frames":
            p.frame(&gc, 24, 14, 46, 56, Theme.teal); p.frame(&gc, 80, 14, 46, 56, Theme.coral)
            p.line(&gc, [(36, 42), (58, 42)], dark, 5); p.line(&gc, [(92, 42), (114, 42)], dark, 5)
        default:
            drawShape(&gc, p)
        }
    }

    /// Mirrors without their own drawing (the learner's) show their shape.
    private func drawShape(_ gc: inout GraphicsContext, _ p: Pen) {
        let dark = Self.dark, mid = Self.mid, pale = onViolet ? Color.white : Self.pale
        switch model.shape {
        case .forces:
            p.line(&gc, [(75, 6), (75, 78)], Theme.ink, 3)
            let rows: [(CGFloat, CGFloat)] = [(24, 18), (44, 34), (64, 24)]
            for r in rows { p.line(&gc, [(r.1, r.0), (62, r.0)], Theme.teal, 7); p.line(&gc, [(150 - r.1, r.0), (88, r.0)], Theme.coral, 7) }
        case .rings:
            p.dot(&gc, 75, 42, 38, pale); p.dot(&gc, 75, 42, 26, mid); p.dot(&gc, 75, 42, 13, dark)
        case .fishbone:
            p.line(&gc, [(14, 42), (116, 42)], dark, 4); p.shape(&gc, [(116, 28), (138, 42), (116, 56)], dark)
            p.line(&gc, [(36, 14), (52, 42), (36, 70)], mid, 3.5); p.line(&gc, [(68, 14), (84, 42), (68, 70)], mid, 3.5)
        case .scale:
            p.line(&gc, [(22, 42), (128, 42)], mid, 4)
            p.dot(&gc, 22, 42, 8, pale); p.dot(&gc, 128, 42, 8, pale); p.dot(&gc, 58, 42, 11, dark)
        case .boxes, .lotus:
            let rows = model.partRows.prefix(4)
            let h: CGFloat = 72 / CGFloat(max(1, rows.count))
            for (r, row) in rows.enumerated() {
                let shown = min(4, row.count)
                let w: CGFloat = 88 / CGFloat(max(1, shown))
                for c in 0..<shown {
                    p.box(&gc, 31 + CGFloat(c) * w, 6 + CGFloat(r) * h, w - 3, h - 3, (r + c) == 0 ? dark : ((r + c) % 2 == 1 ? mid : pale))
                }
            }
        }
    }
}
