import SwiftUI

/// A live sound wave: glowing lines that follow the sound being heard, and a flat line when it's quiet.
struct SoundWaveView: View {
    let color: Color
    /// True while this speaker can be heard.
    let active: Bool
    /// The slice of sound being heard now, from -1 to 1.
    let samples: () -> [Float]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { _ in
            let now = active ? samples() : []
            Canvas { gc, size in
                // The real wave on top, with two softer echoes of it behind.
                draw(now, height: 0.35, width: 1.5, opacity: 0.35, in: &gc, size)
                draw(now, height: 0.65, width: 1.5, opacity: 0.55, in: &gc, size)
                draw(now, height: 1, width: 2.5, opacity: 1, in: &gc, size)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ s: [Float], height: CGFloat, width: CGFloat, opacity: Double,
                      in gc: inout GraphicsContext, _ size: CGSize) {
        let mid = size.height / 2
        var path = Path()
        path.move(to: CGPoint(x: 0, y: mid))
        if s.count > 1 {
            for i in s.indices {
                let along = CGFloat(i) / CGFloat(s.count - 1)
                // Calm at both ends, so the line meets the edges.
                let taper = sin(along * .pi)
                let y = mid - CGFloat(s[i]) * height * taper * (mid - 3)
                path.addLine(to: CGPoint(x: along * size.width, y: y))
            }
        } else {
            path.addLine(to: CGPoint(x: size.width, y: mid))
        }
        gc.stroke(path, with: .color(color.opacity(opacity)),
                  style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
}
