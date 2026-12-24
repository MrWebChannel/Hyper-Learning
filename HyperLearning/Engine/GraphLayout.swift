import Foundation
import CoreGraphics

/// Where things sit on a graph: shared by the Workshop's graph and the Mirror's, so both stay readable.
enum GraphLayout {
    /// A node's touch area, label included. The circle sits near the top and the label hangs below it.
    static let hit = CGSize(width: 170, height: 96)
    static let radius: CGFloat = 17
    /// From the circle's centre down to the bottom of its label area.
    static let below: CGFloat = hit.height - (radius + 4)

    /// How far positions are drawn in, so no thought ends up past the edge when the window or the panel below changes.
    /// 1 means "as placed". The saved positions don't change.
    static func fit(_ points: [CGPoint], in size: CGSize) -> CGSize {
        let right = points.map(\.x).max() ?? 0, low = points.map(\.y).max() ?? 0
        let w = max(hit.width / 2, size.width - hit.width / 2), h = max(radius + 6, size.height - below)
        return CGSize(width: right > w ? w / right : 1, height: low > h ? h / low : 1)
    }

    /// The nearest point that keeps the whole node, label included, inside the canvas.
    static func inside(_ p: CGPoint, _ size: CGSize) -> CGPoint {
        CGPoint(x: min(max(hit.width / 2, p.x), max(hit.width / 2, size.width - hit.width / 2)),
                y: min(max(radius + 6, p.y), max(radius + 6, size.height - below)))
    }

    /// The room a label takes: about 7.6 points a letter at size 14, two lines at most, plus the small line under it.
    static func labelSize(_ text: String, footer: Bool) -> CGSize {
        let full = CGFloat(text.count) * 7.6 + 10
        return CGSize(width: min(hit.width, full), height: (full > hit.width ? 36 : 19) + (footer ? 18 : 0))
    }

    /// How far from a node's centre a connection should stop, so it never runs through the node's own label.
    static func reach(toward d: CGSize, label: CGSize) -> CGFloat {
        let circle = radius + 6
        let len = max(0.001, hypot(d.width, d.height))
        let ux = d.width / len, uy = d.height / len
        guard uy > 0 else { return circle }
        let top = radius + 8, bottom = min(top + label.height, below), half = label.width / 2
        // Does the line meet the label's top or side at all?
        guard abs(ux) * top <= half * uy || (abs(ux) > 0.001 && uy * half / abs(ux) >= top && uy * half / abs(ux) <= bottom) else { return circle }
        let outBottom = bottom / uy
        let outSide = abs(ux) > 0.001 ? half / abs(ux) : .infinity
        return max(circle, min(outBottom, outSide) + 5)
    }

    /// A connection's two ends, clear of both circles and both labels. `apart` moves it aside for a pair that runs both ways.
    static func ends(from a: CGPoint, label la: CGSize, to b: CGPoint, label lb: CGSize, apart: Bool) -> (CGPoint, CGPoint) {
        var p1 = a, p2 = b
        let dx = b.x - a.x, dy = b.y - a.y
        let len = max(1, hypot(dx, dy))
        if apart {
            let nx = -dy / len * 7, ny = dx / len * 7
            p1.x += nx; p1.y += ny; p2.x += nx; p2.y += ny
        }
        var s1 = reach(toward: CGSize(width: dx, height: dy), label: la)
        var s2 = reach(toward: CGSize(width: -dx, height: -dy), label: lb)
        // Too close together to clear both labels: always leave some line showing.
        let most = len * 0.8
        if s1 + s2 > most { let k = most / (s1 + s2); s1 *= k; s2 *= k }
        return (CGPoint(x: p1.x + dx / len * s1, y: p1.y + dy / len * s1),
                CGPoint(x: p2.x - dx / len * s2, y: p2.y - dy / len * s2))
    }

    /// Where a connection's small label goes: the middle, or nearer its start when another runs back the other way.
    static func labelSpot(_ ends: (CGPoint, CGPoint), apart: Bool) -> CGPoint {
        let t: CGFloat = apart ? 0.3 : 0.5
        return CGPoint(x: ends.0.x + (ends.1.x - ends.0.x) * t, y: ends.0.y + (ends.1.y - ends.0.y) * t)
    }

    /// A spot for a new thought: the emptiest of a few random ones, so it doesn't land on another.
    static func openSpot(in size: CGSize, avoiding taken: [CGPoint]) -> CGPoint {
        var best = CGPoint(x: size.width / 2, y: size.height / 2), bestGap: CGFloat = -1
        for _ in 0..<24 {
            let p = inside(CGPoint(x: CGFloat.random(in: 0...max(1, size.width)), y: CGFloat.random(in: 0...max(1, size.height))), size)
            // Labels are wide and flat, so sideways distance counts for less.
            let gap = taken.map { hypot(($0.x - p.x) * 0.55, $0.y - p.y) }.min() ?? .infinity
            if gap > bestGap { best = p; bestGap = gap }
        }
        return best
    }
}
