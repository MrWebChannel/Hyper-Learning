import Foundation
import CoreGraphics

/// The body points the Studio keeps from Vision: wrists, elbows, shoulders and neck. Never a face point.
/// Coordinates are Vision's: normalized 0...1 within the recorded frame, origin bottom-left, y up.
/// Left and right are the learner's own left and right.
struct BodyPose {
    static let kept = ["leftWrist", "rightWrist", "leftElbow", "rightElbow", "leftShoulder", "rightShoulder", "neck"]
    var points: [String: CGPoint]

    func p(_ name: String) -> CGPoint? { points[name] }

    var sample: [String: [Double]] {
        points.mapValues { [($0.x * 1000).rounded() / 1000, ($0.y * 1000).rounded() / 1000] }
    }
}

/// Reads gestures from a stream of poses: a raised hand for the opener, both hands up for the mid-take gesture,
/// and a sideways hand swipe to move to the next cue. Silence never moves anything.
final class GestureWatcher {
    enum Swipe: String { case left, right }

    /// Sideways positions are fractions of the width and upright ones of the height. Multiplying by the frame's shape
    /// puts both in frame heights, so a movement counts the same whatever the frame's shape.
    private let shape = Double(TakeCamera.outWidth) / Double(TakeCamera.outHeight)
    /// How far a hand travels for a swipe, in frame heights. The vertical takes needed 0.17; the wide frame lets you
    /// sit closer, so your hands look bigger and it asks for a little more.
    private let swipeTravel = 0.22

    private var raisedSince: [String: Double] = [:]
    private var bothSince: Double?
    private var track: [(t: Double, side: String, x: Double, y: Double)] = []
    private var lastSwipe: Double = -10

    /// Is this hand clearly up? Wrist above its shoulder (or high in the frame if the shoulder isn't seen).
    func isRaised(_ side: String, _ pose: BodyPose) -> Bool {
        guard let w = pose.p(side + "Wrist") else { return false }
        if let s = pose.p(side + "Shoulder") { return w.y > s.y + 0.04 }
        return w.y > 0.62
    }

    /// The opener: true once the asked-for hand(s) have stayed up for 0.4 s.
    func openerMet(_ gesture: OpenerGesture, pose: BodyPose, t: Double) -> Bool {
        for side in ["left", "right"] {
            if isRaised(side, pose) { raisedSince[side] = raisedSince[side] ?? t } else { raisedSince[side] = nil }
        }
        func held(_ side: String) -> Bool { (raisedSince[side].map { t - $0 } ?? 0) >= 0.4 }
        switch gesture {
        case .leftHand: return held("left")
        case .rightHand: return held("right")
        case .bothHands: return held("left") && held("right")
        }
    }

    /// The mid-take gesture: both hands visible and above the elbows for 0.5 s. Returns how far apart they are, in frame heights.
    func bothHandsShown(pose: BodyPose, t: Double) -> Double? {
        guard let l = pose.p("leftWrist"), let r = pose.p("rightWrist") else { bothSince = nil; return nil }
        func aboveElbow(_ side: String, _ w: CGPoint) -> Bool {
            guard let e = pose.p(side + "Elbow") else { return true }
            return w.y > e.y
        }
        let up = aboveElbow("left", l) && aboveElbow("right", r)
        guard up else { bothSince = nil; return nil }
        bothSince = bothSince ?? t
        guard t - (bothSince ?? t) >= 0.5 else { return nil }
        return hypot(Double(l.x - r.x) * shape, Double(l.y - r.y))
    }

    /// A sideways swipe: one hand, held up above its elbow, travels sideways at least `swipeTravel`
    /// within 0.6 s without moving much up or down. Then a 1.2 s pause before the next one counts.
    func swipe(pose: BodyPose, t: Double) -> Swipe? {
        for side in ["left", "right"] {
            guard let w = pose.p(side + "Wrist") else { continue }
            let up = pose.p(side + "Elbow").map { w.y > $0.y } ?? (w.y > 0.45)
            if up { track.append((t, side, Double(w.x), Double(w.y))) }
        }
        track.removeAll { t - $0.t > 0.6 }
        guard t - lastSwipe > 1.2 else { return nil }
        for side in ["left", "right"] {
            let pts = track.filter { $0.side == side }
            guard let first = pts.first, let last = pts.last, pts.count >= 3 else { continue }
            let dx = (last.x - first.x) * shape
            let dy = abs(last.y - first.y)
            if abs(dx) >= swipeTravel && dy < 0.15 {
                lastSwipe = t
                track.removeAll()
                return dx < 0 ? .left : .right
            }
        }
        return nil
    }

    func reset() {
        raisedSince = [:]
        bothSince = nil
        track = []
    }
}
