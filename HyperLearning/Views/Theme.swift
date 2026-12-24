import SwiftUI

/// The approved v3/v4 mock-up look: warm paper, teal for the learner's and the book's ideas,
/// coral for Zu-zu, violet for the self, gold dashes for bridges, white behind the graphs.
enum Theme {
    static let paper = Color(hex: 0xF6F2EA)
    static let ink = Color(hex: 0x1B2230)
    static let stage = Color(hex: 0x0E1522)        // behind video only; graphs are light (Kole, 2026-12-24)
    static let canvas = Color.white                // behind every graph
    static let teal = Color(hex: 0x0E7C7B)
    static let tealBright = Color(hex: 0x5EC4BE)   // teal over video
    static let tealPale = Color(hex: 0xD5ECE9)
    static let coral = Color(hex: 0xF26B4F)
    static let coralText = Color(hex: 0xFF9B84)    // coral words over video
    static let coralInk = Color(hex: 0xB83A22)     // coral words on paper and white
    static let coralPale = Color(hex: 0xFDE8E2)
    static let violet = Color(hex: 0x7A5AF8)
    static let violetPale = Color(hex: 0xECE6FF)
    static let violetDeep = Color(hex: 0x5B3FD6)
    static let gold = Color(hex: 0xE0A100)
    static let crystal = Color(hex: 0x3B87A6)
    static let blue = Color(hex: 0x1D4ED8)          // coaching
    static let muted = Color(hex: 0x6B7280)
    static let mutedOnDark = Color(hex: 0x8893A6)
    static let segment = Color(hex: 0xECE6DB)
    static let rule = Color(hex: 0xD9D2C5)
    static let card = Color.white

    static let quiet = Color(hex: 0xF1EDE5)        // second-choice buttons
    static let track = Color(hex: 0xECE6DA)        // behind tabs and progress bars
    static let quietInk = Color(hex: 0x6B6458)     // tabs and links that aren't chosen
    static let tealPaper = Color(hex: 0xE2F3F1)

    static func serif(_ size: CGFloat) -> Font { .custom("Fraunces-SemiBold", fixedSize: size) }
    static func label(_ size: CGFloat = 11) -> Font { .ui(size, weight: .bold) }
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
    var color: Color {
        switch self {
        case .library, .office: return Theme.ink
        case .workshop: return Theme.teal
        case .mirror: return Theme.violet
        case .studio: return Theme.coral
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

/// The rooms in the bottom bar: names only, as in the mock-ups.
struct RoomBar: View {
    @Binding var room: Room
    @AppStorage("ui.fullSize") private var fullSize = true
    @State private var width: CGFloat = 1440

    var body: some View {
        // The same enlargement as the rooms above it.
        let k: CGFloat = fullSize ? MockupScale.factor(width: width) : 1
        HStack(spacing: 44 * k) {
            ForEach(Room.allCases) { r in
                Button { room = r } label: {
                    Text(r.title).font(.ui(13 * k, weight: .bold))
                        .foregroundStyle(r == room ? r.color : Color(hex: 0x9A9387))
                        // Wider than the word, so it's easy to hit.
                        .padding(.horizontal, 14 * k).padding(.vertical, 18 * k)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            GeometryReader { geo in
                Color.white.onChange(of: geo.size.width, initial: true) { _, w in width = w }
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(Theme.segment).frame(height: 1) }
    }
}

/// Zu-zu's face: a coral circle with a Z, as in the mock-ups.
struct NovaFace: View {
    var size: CGFloat = 44
    var speaking = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle().fill(Theme.coral)
            Text("Z").font(Theme.serif(size * 0.42)).foregroundStyle(.white)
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
            .font(.ui(18, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(RoundedRectangle(cornerRadius: 18).fill(color.opacity(configuration.isPressed ? 0.8 : 1)))
    }
}

/// Small rounded buttons (chips).
struct ChipStyle: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(13))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(selected ? Color.white : Theme.ink)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Theme.teal : Theme.quiet))
            // Keeps an unchosen button visible on paper, not only on white.
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.clear : Theme.rule, lineWidth: 1))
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
                        .font(.ui(15, weight: .bold))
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
        Text(text.uppercased()).font(Theme.label(11)).tracking(1.3).foregroundStyle(color)
    }
}
