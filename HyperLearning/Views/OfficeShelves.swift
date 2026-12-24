import SwiftUI
import SwiftData

/// The Office's three desks (v9 mock-ups, screens 11 and 12). The raw values are saved.
enum OfficeDesk: String, CaseIterable, Identifiable {
    case work, coaching, teaching
    var id: String { rawValue }
    var title: String {
        switch self {
        case .work: return "My work"
        case .coaching: return "Coaching"
        case .teaching: return "Teaching"
        }
    }
}

/// The tabs of "My work" in the Office. The raw values are saved.
enum OfficeTab: String, CaseIterable, Identifiable {
    case everything = "all", dashboards = "dash", mastery, sheets, play, boards
    var id: String { rawValue }
    /// Play is reached from the dashboards, so it has no tab of its own.
    static let shown: [OfficeTab] = [.everything, .dashboards, .mastery, .sheets, .boards]
    var title: String {
        switch self {
        case .everything: return "Everything"
        case .dashboards, .play: return "Dashboards"
        case .mastery: return "Mastery"
        case .sheets: return "Sheets"
        case .boards: return "Boards"
        }
    }
    var heading: String {
        switch self {
        case .everything: return "Your sheets and dashboards"
        case .dashboards: return "Do your values, arguments and stories agree?"
        case .play: return "Play all three together"
        case .mastery: return "What you can prove so far"
        case .sheets: return "What you say, and what you show"
        case .boards: return Room.office.boardQuestion
        }
    }
}

/// A sheet that comes with an HCS course. Only its name and what it is for: its questions are never in the app until it opens.
struct LockedSheet: Identifiable, Equatable {
    let name: String
    let line: String
    let about: String
    /// Rows and columns of the empty shape drawn beside it.
    let shape: (rows: Int, columns: Int)
    var id: String { name }

    static func == (a: LockedSheet, b: LockedSheet) -> Bool { a.name == b.name }

    static let all: [LockedSheet] = [
        LockedSheet(name: "Buzzsaw", line: "Weigh the ethics of a choice",
                    about: "Put a choice you face through a grid of ethical questions, then see which one you kept avoiding.", shape: (4, 4)),
        LockedSheet(name: "Decider (Tetra-Borg)", line: "Score your options",
                    about: "Set a few options side by side and score each one, so you can see what is really deciding it.", shape: (4, 5)),
        LockedSheet(name: "Commits", line: "What stops you keeping a goal?",
                    about: "Take one goal you keep putting off and look at what gets in its way.", shape: (3, 2)),
        LockedSheet(name: "Hero-J", line: "See your story as a whole",
                    about: "Lay your own story out from start to finish and see which part you are in.", shape: (2, 4)),
    ]

    /// The rest, by name only.
    static var others: [String] { Questionnaire.lockedNames.filter { n in !all.contains { $0.name == n } } }
}

/// "Everything" in the Office (v9 mock-ups, screen 8): what is on by default, what your courses opened, and what is locked.
struct OfficeShelves: View {
    let onDashboard: (FoundationFramework) -> Void
    let onPlay: () -> Void
    let onSheets: () -> Void
    let onLibrary: () -> Void
    @Query(sort: \QuestionnaireRunRecord.takenAt, order: .reverse) private var runs: [QuestionnaireRunRecord]
    @State private var locked = LockedSheet.all[0]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    shelf("On by default", "Everyone has these", Theme.teal) {
                        card("Personal values", "Dashboard, Schwartz") { onDashboard(.schwartz) }
                        card("Moral foundations", "Dashboard, Haidt 6+1") { onDashboard(.haidt) }
                        card("Interests", "Dashboard, RIASEC") { onDashboard(.riasec) }
                        card("Do they agree?", "Play all three together", action: onPlay)
                        card("Interests sheet", state(.raisec), action: onSheets)
                        card("Values sheet", state(.values), action: onSheets)
                        card("Self-clarity", state(.clarity), action: onSheets)
                        card("Brand matrix, ODORS", pair, action: onSheets)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        heading("Unlocked by your courses", "Yours for good once opened", Theme.coral)
                        Text("Nothing here yet. When a course comes with its own sheets, they appear here.")
                            .font(.ui(13.5)).foregroundStyle(Theme.muted)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Color(hex: 0xCFC7B8), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                    }
                    shelf("Locked", "You can read what each one does", Theme.muted) {
                        ForEach(LockedSheet.all) { s in lockedCard(s) }
                    }
                    Text("Also locked: " + LockedSheet.others.joined(separator: ", ") + ".")
                        .font(.ui(13)).foregroundStyle(Theme.muted)
                }
                .padding(.bottom, 14)
            }
            detail.frame(width: 330).padding(.bottom, 14)
        }
    }

    // MARK: Shelves

    private func heading(_ title: String, _ line: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Circle().fill(color).frame(width: 11, height: 11)
            Text(title).font(.ui(16, weight: .bold)).foregroundStyle(Theme.ink)
            Text(line).font(.ui(13.5)).foregroundStyle(Theme.muted)
        }
    }

    private func shelf<C: View>(_ title: String, _ line: String, _ color: Color, @ViewBuilder _ cards: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading(title, line, color)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 11) { cards() }
        }
    }

    private func card(_ title: String, _ line: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(14.5, weight: .bold)).foregroundStyle(Theme.ink)
                Text(line).font(.ui(13)).foregroundStyle(Theme.muted)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 15).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func lockedCard(_ s: LockedSheet) -> some View {
        Button { locked = s } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: 6) {
                    Text(s.name).font(.ui(14.5, weight: .bold)).foregroundStyle(Theme.quietInk)
                    Spacer(minLength: 0)
                    Image(systemName: "lock.fill").font(.system(size: 12)).foregroundStyle(Theme.muted)
                }
                Text(s.line).font(.ui(13)).foregroundStyle(Theme.muted)
                Spacer(minLength: 6)
                Chip("Locked", .gray)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 15).padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 88, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.segment.opacity(0.7)))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .strokeBorder(s == locked ? Theme.ink : Color(hex: 0xBDB5A5), style: StrokeStyle(lineWidth: s == locked ? 1.5 : 1, dash: [4, 3])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: How far along each sheet is

    private func state(_ q: Questionnaire) -> String {
        guard let run = runs.first(where: { $0.sheetId == q.id }) else { return "\(q.items.count) items" }
        let answered = run.answers.filter { $0 > 0 }.count
        return answered < q.items.count ? "\(answered) of \(q.items.count) answered" : "Done, \(q.items.count) items"
    }

    private var pair: String {
        let done = [Questionnaire.brand, .odors].filter { q in runs.contains { $0.sheetId == q.id } }.count
        return done == 0 ? "2 short sheets" : "\(done) of 2 taken"
    }

    // MARK: The locked sheet you clicked

    private var detail: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill").font(.system(size: 13)).foregroundStyle(Theme.muted)
                SmallCaps("Locked")
            }
            Text(locked.name).font(Theme.serif(25)).foregroundStyle(Theme.ink)
            Text(locked.about).font(.ui(15)).foregroundStyle(Theme.ink)
            VStack(spacing: 7) {
                ForEach(0..<locked.shape.rows, id: \.self) { r in
                    HStack(spacing: 7) {
                        ForEach(0..<locked.shape.columns, id: \.self) { c in
                            RoundedRectangle(cornerRadius: 6)
                                .fill(r == 0 || c == 0 ? Color(hex: 0xE3DBCB) : Color.white)
                                .frame(height: 30)
                        }
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.paper))
            .accessibilityHidden(true)
            Text("You see a sketch before you own it. The questions stay hidden.").font(.ui(13)).foregroundStyle(Theme.muted)
            Rectangle().fill(Theme.rule).frame(height: 1)
            SmallCaps("How to open it")
            Text("It comes with an HCS course. Opening one with your key arrives in a later build.")
                .font(.ui(14)).foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
            Button("Go to my courses", action: onLibrary).buttonStyle(FillButton())
        }
        .modifier(WhiteCard(fillsHeight: true))
    }
}
