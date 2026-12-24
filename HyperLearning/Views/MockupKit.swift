import SwiftUI
import SwiftData
import CoreText

// The pieces every room shares, measured from the v9 mock-ups: type, page header, tabs, buttons, chips, path.
// Sizes are the drawings' own (a 1440 x 900 window). Change a look here, not in each room.

/// The mock-ups' two typefaces: DM Sans for text, Fraunces for titles (both SIL Open Font License, in Resources/Fonts).
enum AppFonts {
    static let files = ["DMSans-Regular", "DMSans-Italic", "DMSans-Medium", "DMSans-SemiBold", "DMSans-Bold", "Fraunces-SemiBold"]

    /// Call once, before the first screen. A font that can't be found falls back to the system's.
    static func register() {
        for name in files {
            let url = Bundle.main.url(forResource: name, withExtension: "ttf")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Resources/Fonts")
            if let url { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        }
    }
}

extension Font {
    /// DM Sans at a fixed size.
    static func ui(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .medium: name = "DMSans-Medium"
        case .semibold: name = "DMSans-SemiBold"
        case .bold, .heavy, .black: name = "DMSans-Bold"
        default: name = "DMSans-Regular"
        }
        return .custom(name, fixedSize: size)
    }
}

/// Mac Catalyst shows an iPad app at 77% of its size, so everything looked smaller than the mock-ups.
/// This lays a room out at the drawings' width and enlarges it to undo that, as far as the window allows:
/// a small window shows the whole drawing smaller instead of dropping parts of it (Kole's v0.1.50 screenshot).
struct MockupScale: ViewModifier {
    /// Can be turned off in the Library's Tests menu.
    @AppStorage("ui.fullSize") private var fullSize = true

    /// How much to enlarge a room this wide. The drawings are 1440 points wide.
    static func factor(width: CGFloat) -> CGFloat {
        #if targetEnvironment(macCatalyst)
        return min(1 / 0.77, max(0.95, width / 1440))
        #else
        return 1
        #endif
    }

    func body(content: Content) -> some View {
        GeometryReader { geo in
            let k: CGFloat = fullSize ? Self.factor(width: geo.size.width) : 1
            content
                .frame(width: geo.size.width / k, height: geo.size.height / k, alignment: .topLeading)
                .scaleEffect(k, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }
}

/// The top of every room: its name, a title, and what sits on the right.
struct RoomHeader<Trailing: View>: View {
    let room: Room
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                SmallCaps(room.title, color: room.color)
                Text(title).font(Theme.serif(28)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 12)
            HStack(spacing: 12) {
                trailing()
                CourseSwitcher()
            }
            .layoutPriority(1)
        }
    }
}

/// Which course the rooms show. Reads and sets the choice itself, so any header can hold one.
struct CourseSwitcher: View {
    @Query(sort: \CourseRecord.createdAt) private var courses: [CourseRecord]
    @AppStorage("courseId") private var courseId = ""

    var body: some View {
        let course = courses.first { $0.id == courseId }
        Menu {
            Button { courseId = "" } label: {
                Label("All courses", systemImage: course == nil ? "checkmark" : "books.vertical")
            }
            ForEach(courses) { c in
                Button { courseId = c.id } label: {
                    Label(c.title, systemImage: c.id == courseId ? "checkmark" : "book.closed")
                }
            }
        } label: {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(course.map { BookCover.color($0.colorIndex) } ?? Theme.ink)
                    .frame(width: 14, height: 14)
                Text(course?.title ?? "All courses").font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                Image(systemName: "arrowtriangle.down.fill").font(.system(size: 7)).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.rule, lineWidth: 1.5))
        }
        .fixedSize()
    }
}

/// The rounded tabs beside a room's title.
struct PillTabs<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { o in
                Button { selection = o } label: {
                    Text(label(o))
                        .font(.ui(13.5, weight: .bold))
                        .padding(.horizontal, 16).padding(.vertical, 7)
                        .foregroundStyle(o == selection ? Color.white : Theme.quietInk)
                        .background(Capsule().fill(o == selection ? color : Color.clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.track))
        .fixedSize()
    }
}

/// The mock-ups' button: 12-point corners, bold 13.5.
struct FillButton: ButtonStyle {
    var color: Color = Theme.ink
    var text: Color = .white
    var wide = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(13.5, weight: .bold))
            .lineLimit(1)
            .foregroundStyle(text)
            .padding(.horizontal, 15).padding(.vertical, 9)
            .frame(maxWidth: wide ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: 12).fill(color))
            .opacity(!isEnabled ? 0.4 : (configuration.isPressed ? 0.75 : 1))
    }

    /// The pale button for second choices.
    static var quiet: FillButton { FillButton(color: Theme.quiet, text: Theme.ink) }
}

/// "‹ Back to the shelves": a plain bold link in the header.
struct BackLink: View {
    let text: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text("\u{2039} \(text)").font(.ui(14, weight: .bold)).foregroundStyle(Theme.quietInk).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}

/// A small label. `ChipKind` holds the mock-ups' color pairs.
struct Chip: View {
    let text: String
    var kind: ChipKind = .mine
    init(_ text: String, _ kind: ChipKind) { self.text = text; self.kind = kind }

    var body: some View {
        Text(text).font(.ui(11, weight: .bold)).lineLimit(1).foregroundStyle(kind.text)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(kind.fill))
    }
}

enum ChipKind {
    case on, course, blue, mine, violet, coral, gray

    var text: Color {
        switch self {
        case .on: return Theme.teal
        case .course: return Color(hex: 0xC2410C)
        case .blue: return Color(hex: 0x1D4ED8)
        case .mine: return Color(hex: 0x8A6200)
        case .violet: return Theme.violetDeep
        case .coral: return Theme.coral
        case .gray: return Theme.muted
        }
    }
    var fill: Color {
        switch self {
        case .on: return Theme.tealPaper
        case .course: return Color(hex: 0xFBE7DC)
        case .blue: return Color(hex: 0xE1E9FC)
        case .mine: return Color(hex: 0xFFF1C9)
        case .violet: return Theme.violetPale
        case .coral: return Color(hex: 0xFDE9E3)
        case .gray: return Color(hex: 0xEDE8DE)
        }
    }
}

extension CourseKind {
    var chip: ChipKind {
        switch self {
        case .college: return .on
        case .course: return .course
        case .coaching: return .blue
        }
    }
}

/// A white card with 16-point corners.
struct WhiteCard: ViewModifier {
    var padding: CGFloat = 18
    var fillsHeight = false
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
    }
}

/// Zu-zu asking something, on the mock-ups' dark brown card.
struct ZuzuCard<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NovaFace(size: 38)
            VStack(alignment: .leading, spacing: 6) {
                SmallCaps(Agent.name, color: Color(hex: 0xF4A38F))
                content()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: 0x2C1D18)))
    }
}

/// The six steps as a white capsule: done steps ticked, the current one dark (screen 16). Click a step to read it.
struct PathCapsule: View {
    let progress: StepProgress
    let subject: String
    @State private var openStep: LearningStep?

    var body: some View {
        HStack(spacing: 10) {
            ForEach(LearningStep.allCases) { step in
                if step != .senseMaking {
                    let reached = progress.isDone(LearningStep(rawValue: step.rawValue - 1) ?? .senseMaking)
                    Rectangle().fill(reached ? Theme.teal : Color(hex: 0xDDD5C6)).frame(height: 3).frame(minWidth: 8)
                }
                button(step)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .background(Capsule().fill(Color.white))
    }

    private func button(_ step: LearningStep) -> some View {
        let done = progress.isDone(step)
        let current = step == progress.current
        return Button { openStep = step } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(done || current ? Theme.teal : Color.white)
                    Circle().stroke(done || current ? Theme.teal : Color(hex: 0xCFC7B8), lineWidth: 2)
                    if done {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy))
                    } else {
                        Text("\(step.number)").font(.ui(13, weight: .bold))
                    }
                }
                .foregroundStyle(done || current ? Color.white : Theme.muted)
                .frame(width: 26, height: 26)
                Text(step.title).font(.ui(14, weight: .bold)).lineLimit(1)
                    .foregroundStyle(current ? Color.white : (done ? Theme.ink : Theme.muted))
            }
            .padding(.leading, current ? 6 : 0).padding(.trailing, current ? 14 : 0).padding(.vertical, 6)
            .background(Capsule().fill(current ? Theme.ink : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Step \(step.number), \(step.title)\(done ? ", done" : "")")
        .popover(isPresented: Binding(get: { openStep == step }, set: { if !$0 && openStep == step { openStep = nil } })) {
            StepCard(step: step, progress: progress, subject: subject)
        }
    }
}

/// One step explained: Kole's definition, what to do for it here, and what there is so far.
private struct StepCard: View {
    let step: LearningStep
    let progress: StepProgress
    let subject: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps("Step \(step.number) of 6", color: Theme.teal)
            Text(step.title).font(Theme.serif(24)).foregroundStyle(Theme.ink)
            Text(step.definition).font(.ui(15)).foregroundStyle(Theme.ink)
            Divider()
            Text(step.doing).font(.ui(14)).foregroundStyle(Theme.ink)
            if step.isBuilt {
                Text(subject.isEmpty ? progress.evidence(step) : "\(subject). \(progress.evidence(step))")
                    .font(.ui(13)).foregroundStyle(Theme.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(width: 340, alignment: .leading)
        .background(Color.white)
        .presentationCompactAdaptation(.popover)
    }
}

/// A person on camera with a cue banner, as the mock-ups draw a Studio take.
struct TakePicture: View {
    let cue: String
    var body: some View {
        Canvas { gc, size in
            let mid = size.width / 2
            gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0xB8C4C6)))
            let body = CGRect(x: mid - 56, y: size.height * 0.79, width: 112, height: size.height)
            gc.fill(Path(ellipseIn: body), with: .color(Color(hex: 0x5A6680)))
            gc.fill(Path(ellipseIn: CGRect(x: mid - 24, y: size.height * 0.27, width: 48, height: 48)), with: .color(Color(hex: 0x6C7894)))
        }
        .overlay(alignment: .bottom) {
            Text(cue).font(.ui(12.5, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9).fill(Theme.stage.opacity(0.7)))
                .padding(.horizontal, 12).padding(.bottom, 9)
        }
    }
}
