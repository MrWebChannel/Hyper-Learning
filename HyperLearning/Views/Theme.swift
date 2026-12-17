import SwiftUI

/// The approved v3/v4 mock-up look: warm paper, teal for the learner's and the book's ideas,
/// coral for Zu-zu, violet for the self, gold dashes for bridges, a dark stage for the graph.
enum Theme {
    static let paper = Color(hex: 0xF6F2EA)
    static let ink = Color(hex: 0x1B2230)
    static let stage = Color(hex: 0x0E1522)        // the dark graph background
    static let stageRaised = Color(hex: 0x1A2333)
    static let teal = Color(hex: 0x0E7C7B)
    static let tealBright = Color(hex: 0x5EC4BE)   // teal on the dark stage
    static let tealPale = Color(hex: 0xD5ECE9)
    static let tealLabel = Color(hex: 0xCFE9E6)
    static let coral = Color(hex: 0xF26B4F)
    static let coralText = Color(hex: 0xFF9B84)
    static let coralDeep = Color(hex: 0x2A1A17)
    static let violet = Color(hex: 0x7A5AF8)
    static let violetPale = Color(hex: 0xECE6FF)
    static let violetDeep = Color(hex: 0x5B3FD6)
    static let gold = Color(hex: 0xE0A100)
    static let crystal = Color(hex: 0xBFE3F0)
    static let muted = Color(hex: 0x6B7280)
    static let mutedOnDark = Color(hex: 0x8893A6)
    static let segment = Color(hex: 0xECE6DB)
    static let rule = Color(hex: 0xD9D2C5)
    static let card = Color.white

    static func serif(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .serif) }
    static func label(_ size: CGFloat = 11) -> Font { .system(size: size, weight: .bold) }

    static let sixS = ["Sense-Making", "Scripting", "Scenarios", "Simulations", "Stand & Deliver", "Scaling"]
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension Plutchik {
    /// The mock-up's wheel colors.
    var wheelColor: Color {
        switch self {
        case .joy: return Color(hex: 0xF7C548)
        case .trust: return Color(hex: 0x8CCB5E)
        case .fear: return Color(hex: 0x2E9E6B)
        case .surprise: return Color(hex: 0x38A8C9)
        case .sadness: return Color(hex: 0x4F7BD9)
        case .disgust: return Color(hex: 0x9B6BD6)
        case .anger: return Color(hex: 0xE25555)
        case .anticipation: return Color(hex: 0xF29A3E)
        }
    }
}

/// The six S's as a progress path along the top: "1 OF 6 · SENSE-MAKING".
struct SixSPath: View {
    let title: String
    let current: Int
    var dark = false

    var body: some View {
        let on = dark ? Theme.tealBright : Theme.teal
        let off = dark ? Color.white.opacity(0.2) : Theme.rule
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(dark ? Color.white.opacity(0.6) : Theme.muted)
                    .lineLimit(1)
                Spacer()
                Text("\(current + 1) OF 6 · \(Theme.sixS[current].uppercased())")
                    .font(Theme.label(12))
                    .tracking(1.2)
                    .foregroundStyle(on)
            }
            HStack(spacing: 4) {
                ForEach(0..<6, id: \.self) { i in
                    if i > 0 {
                        Rectangle().fill(i <= current ? on : off).frame(height: 2)
                    }
                    Circle()
                        .fill(i <= current ? on : off)
                        .frame(width: i == current ? 14 : 9, height: i == current ? 14 : 9)
                        .overlay(Circle().stroke(on.opacity(i == current ? 0.25 : 0), lineWidth: 8))
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

enum Room: String, CaseIterable, Identifiable {
    case library, workshop, mirror, studio, office
    var id: String { rawValue }
    var title: String {
        switch self {
        case .library: return "Library"
        case .workshop: return "Workshop"
        case .mirror: return "Mirror"
        case .studio: return "Studio"
        case .office: return "Office"
        }
    }
    var icon: String {
        switch self {
        case .library: return "books.vertical.fill"
        case .workshop: return "point.3.connected.trianglepath.dotted"
        case .mirror: return "camera.macro"
        case .studio: return "play.rectangle.fill"
        case .office: return "chart.bar.doc.horizontal"
        }
    }
}

/// The rooms in the bottom bar.
struct RoomBar: View {
    @Binding var room: Room
    var dark = false

    var body: some View {
        HStack {
            ForEach(Room.allCases) { r in
                Button { room = r } label: {
                    VStack(spacing: 4) {
                        Image(systemName: r.icon).font(.system(size: 22))
                        Text(r.title).font(Theme.label(12))
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(r == room ? (dark ? Theme.tealBright : Theme.teal)
                                               : (dark ? Color(hex: 0x5B6475) : Color(hex: 0x9A9387)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
        // Kole (v0.1.34): the Mac window's rounded bottom corners cut off the labels, so leave room below them.
        .padding(.bottom, 18)
        .fixedSize(horizontal: false, vertical: true)
        .background(dark ? Color(hex: 0x0B111C) : Color.white)
        .overlay(alignment: .top) {
            Rectangle().fill(dark ? Color(hex: 0x1E2738) : Color(hex: 0xECE6DB)).frame(height: 1)
        }
    }
}

/// Zu-zu's face: a coral circle with a smile.
struct NovaFace: View {
    var size: CGFloat = 44
    var speaking = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle().fill(Theme.coral)
            Canvas { gc, sz in
                let s = sz.width
                gc.fill(Path(ellipseIn: CGRect(x: s * 0.28, y: s * 0.34, width: s * 0.11, height: s * 0.11)), with: .color(.white))
                gc.fill(Path(ellipseIn: CGRect(x: s * 0.61, y: s * 0.34, width: s * 0.11, height: s * 0.11)), with: .color(.white))
                var smile = Path()
                smile.move(to: CGPoint(x: s * 0.31, y: s * 0.6))
                smile.addQuadCurve(to: CGPoint(x: s * 0.69, y: s * 0.6), control: CGPoint(x: s * 0.5, y: s * 0.75))
                gc.stroke(smile, with: .color(.white), style: StrokeStyle(lineWidth: max(2, s * 0.06), lineCap: .round))
            }
            Circle()
                .stroke(Theme.coral.opacity(speaking ? 0.6 : 0), lineWidth: 4)
                .scaleEffect(pulse ? 1.35 : 1)
                .opacity(pulse ? 0 : 1)
        }
        .frame(width: size, height: size)
        .onChange(of: speaking, initial: true) { _, on in
            if on {
                withAnimation(.easeOut(duration: 1).repeatForever(autoreverses: false)) { pulse = true }
            } else {
                withAnimation(.default) { pulse = false }
            }
        }
    }
}

/// The big rounded action button from the mock-ups (dark ink, or coral for Zu-zu's asks).
struct BigButtonStyle: ButtonStyle {
    var color: Color = Theme.ink
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(RoundedRectangle(cornerRadius: 18).fill(color.opacity(configuration.isPressed ? 0.8 : 1)))
    }
}

/// Small pill buttons (chips), used on the dark stage and on paper.
struct ChipStyle: ButtonStyle {
    var selected = false
    var dark = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(13))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(selected ? (dark ? Theme.stage : .white) : (dark ? .white : Theme.ink))
            .background(Capsule().fill(selected ? (dark ? Theme.tealBright : Theme.teal)
                                                : (dark ? Color.white.opacity(0.1) : Theme.segment)))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// The mock-up's segmented control: a beige track with the chosen option filled.
struct Segmented<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String
    var color: Color = Theme.teal

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { o in
                Button { selection = o } label: {
                    Text(label(o))
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .foregroundStyle(o == selection ? Color.white : Theme.muted)
                        .background(RoundedRectangle(cornerRadius: 10).fill(o == selection ? color : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 13).fill(Theme.segment))
    }
}

struct SmallCaps: View {
    let text: String
    var color: Color = Theme.muted
    init(_ text: String, color: Color = Theme.muted) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(Theme.label(11)).tracking(1.4).foregroundStyle(color)
    }
}
