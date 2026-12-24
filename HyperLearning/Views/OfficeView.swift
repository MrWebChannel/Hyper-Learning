import SwiftUI
import SwiftData

/// The Office (v9 mock-ups, screens 8 and 17): everything on shelves, three consilience dashboards, mastery, and the sheets.
/// Each dashboard asks the same thing: do your values (Mirror), arguments (Workshop) and stories (Studio) agree?
struct OfficeView: View {
    /// The PDFs of the chosen course, or nil for all courses. Values always come from the whole Mirror.
    let courseBooks: Set<String>?
    let openInWorkshop: (BookRecord, Int?) -> Void
    let go: (Room) -> Void
    @Environment(\.modelContext) private var context
    @Query private var selfCards: [SelfCardRecord]
    @Query private var allArrows: [ArrowRecord]
    @Query private var cards: [CardRecord]
    @Query(sort: \StoryRecord.createdAt, order: .reverse) private var allStories: [StoryRecord]
    @AppStorage("office.framework") private var frameworkRaw = FoundationFramework.haidt.rawValue
    /// Kole (2026-12-17): Consilience Play lives in the Office, beside the three dashboards.
    @AppStorage("office.view") private var tabRaw = OfficeTab.everything.rawValue
    @AppStorage("office.desk") private var deskRaw = OfficeDesk.work.rawValue
    @AppStorage("courseId") private var courseId = ""
    @State private var answerMode: String?
    @State private var answer = ""
    @State private var wording: String?

    private var arrows: [ArrowRecord] { allArrows.filter { courseBooks?.contains($0.bookId) ?? true } }
    private var stories: [StoryRecord] { allStories.filter { courseBooks?.contains($0.bookId) ?? true } }
    private var desk: OfficeDesk { OfficeDesk(rawValue: deskRaw) ?? .work }
    private var tab: OfficeTab { OfficeTab(rawValue: tabRaw) ?? .everything }
    private var framework: FoundationFramework { FoundationFramework(rawValue: frameworkRaw) ?? .haidt }

    private func cardName(_ id: String) -> String { cards.first { $0.id == id }?.text ?? "?" }

    private var input: Consilience.Input {
        let kept = selfCards.filter { $0.statusRaw == "kept" }
        return Consilience.Input(
            selfCards: kept.map { Consilience.Input.Tagged(text: $0.text, tags: FoundationTag.list($0.tagsRaw), weight: $0.isCore ? 3 : 1) },
            arrows: arrows.map {
                Consilience.Input.Tagged(text: "\(cardName($0.fromCardId)) \($0.effect.label.lowercased()) \(cardName($0.toCardId))",
                      tags: FoundationTag.list($0.tagsRaw), weight: $0.strength.weight)
            },
            stories: stories.map { Consilience.Input.Tagged(text: $0.title.isEmpty ? $0.attempt : $0.title, tags: FoundationTag.list($0.tagsRaw), weight: 1) }
        )
    }

    /// Stories that said "No, it didn't happen that way" about a link the graph has.
    private var brokenPredictions: [(story: StoryRecord, arrow: ArrowRecord)] {
        stories.compactMap { s in
            guard s.matchedRaw == "no",
                  let a = arrows.first(where: { $0.fromCardId == s.expectFromCardId && $0.toCardId == s.expectToCardId })
            else { return nil }
            return (s, a)
        }
    }

    var body: some View {
        let rows = Consilience.rows(framework, input)
        let score = Consilience.score(rows)
        let target = Consilience.biggestMismatch(rows)
        VStack(alignment: .leading, spacing: 12) {
            header
            switch desk {
            case .coaching: CoachingDesk()
            case .teaching: TeachingDesk(onTry: { courseId = $0.id; go(.library) })
            case .work:
            workTabs
            switch tab {
            case .everything:
                OfficeShelves(onDashboard: { frameworkRaw = $0.rawValue; tabRaw = OfficeTab.dashboards.rawValue; answerMode = nil },
                              onPlay: { tabRaw = OfficeTab.play.rawValue }, onSheets: { tabRaw = OfficeTab.sheets.rawValue },
                              onLibrary: { go(.library) })
            case .mastery:
                OfficeMastery(openInWorkshop: openInWorkshop, go: go)
            case .play:
                dashboardPicker(nil)
                ConsiliencePlayView()
            case .sheets:
                StarterSheetsView()
            case .boards:
                BoardsView(room: .office)
            case .dashboards:
                dashboardPicker(score)
            HStack(alignment: .top, spacing: 24) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        if courseBooks != nil {
                            Text("Arguments and stories are from this course only. Values are from your whole Mirror.")
                                .font(.ui(13)).foregroundStyle(Theme.ink)
                        }
                        columnHeads
                        ForEach(rows) { r in row(r) }
                        if framework == .haidt { consilienceRow(score, rows) }
                        Text("Values: a card in My core counts 3, any other kept card 1. Arguments: tagged links, weighted by strength. Stories: tagged stories. Only tags you confirmed count. No AI in the score.")
                            .font(.ui(11.5)).foregroundStyle(Theme.muted).padding(.top, 4)
                    }
                }
                sidePanel(target).frame(width: 330)
            }
            }
            }
        }
        .padding(.horizontal, 28).padding(.top, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.paper)
        .task(id: "\(frameworkRaw)|\(target?.id ?? "")|\(target?.verdict.rawValue ?? "")") { await reword(target) }
    }

    // MARK: Header and table

    private var header: some View {
        RoomHeader(room: .office, title: desk == .work ? tab.heading : (desk == .coaching ? "Coaching" : "Put a class around any PDF")) {
            PillTabs(options: OfficeDesk.allCases, selection: Binding(get: { desk }, set: { deskRaw = $0.rawValue }),
                     label: { $0.title }, color: Theme.ink)
        }
    }

    private var workTabs: some View {
        PillTabs(options: OfficeTab.shown,
                 selection: Binding(get: { tab == .play ? .dashboards : tab }, set: { tabRaw = $0.rawValue; answerMode = nil }),
                 label: { $0.title }, color: Theme.teal)
    }

    /// The three dashboards and Play, with how many line up. Play has no score of its own.
    private func dashboardPicker(_ score: (aligned: Int, counted: Int)?) -> some View {
        HStack(spacing: 8) {
            ForEach(FoundationFramework.allCases) { fw in
                Button(fw == .haidt ? "Moral foundations (Haidt 6+1)" : fw.title) {
                    frameworkRaw = fw.rawValue
                    tabRaw = OfficeTab.dashboards.rawValue
                    answerMode = nil
                }
                .buttonStyle(VioletButton(filled: tab == .dashboards && fw == framework))
            }
            Button { tabRaw = OfficeTab.play.rawValue } label: { Label("Do they agree?", systemImage: "play.fill") }
                .buttonStyle(VioletButton(filled: tab == .play))
            Spacer(minLength: 8)
            if let score {
                Text("\(score.aligned) of \(score.counted)").font(Theme.serif(26)).foregroundStyle(Theme.violetDeep)
                Text(framework == .schwartz ? "values line up" : (framework == .haidt ? "foundations line up" : "interests line up"))
                    .font(.ui(12)).foregroundStyle(Theme.muted)
            }
        }
    }

    private var columnHeads: some View {
        HStack(spacing: 10) {
            head("Foundation", nil, Theme.muted).frame(width: 118, alignment: .leading)
            head("Values", "Mirror", Theme.violet).frame(width: 62, alignment: .leading)
            head("Arguments", "Workshop", Theme.teal).frame(width: 100, alignment: .leading)
            head("Stories", "Studio", Theme.coral).frame(width: 100, alignment: .leading)
            head("Consilience", nil, Theme.muted).frame(width: 112, alignment: .leading)
            head("Why", nil, Theme.muted)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
    }

    private func head(_ title: String, _ sub: String?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            SmallCaps(title, color: color)
            if let sub { Text(sub).font(.ui(11)).foregroundStyle(color) }
        }
    }

    private func row(_ r: Consilience.Row) -> some View {
        HStack(spacing: 10) {
            Text(r.foundation.title).font(Theme.serif(16)).foregroundStyle(Theme.ink)
                .frame(width: 118, alignment: .leading)
                .help(r.foundation.gloss)
            valueDots(r.values).frame(width: 62, alignment: .leading)
            SignedBar(value: r.arguments, scale: 0.9, color: Theme.teal).frame(width: 100)
            SignedBar(value: r.stories, scale: 1, color: Color(hex: 0xE58A3A)).frame(width: 100)
            VerdictChip(verdict: r.verdict).frame(width: 112, alignment: .leading)
            Text(why(r)).font(.ui(11.5)).foregroundStyle(Theme.muted).lineLimit(3)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
    }

    private func valueDots(_ v: Double) -> some View {
        let n = min(3, Int(abs(v).rounded()))
        return HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(i < n ? (v >= 0 ? Theme.violet : Theme.coral) : Theme.violetPale).frame(width: 11, height: 11)
            }
        }
        .help(v < 0 ? "Your Mirror cards push against this" : "")
    }

    private func why(_ r: Consilience.Row) -> String {
        func q(_ e: [Consilience.Evidence]) -> String? {
            e.max(by: { abs($0.weight) < abs($1.weight) }).map { "\u{201C}\($0.text)\u{201D}" }
        }
        let parts = [q(r.valueEvidence), q(r.argumentEvidence), q(r.storyEvidence).map { "story: \($0)" }].compactMap { $0 }
        return parts.isEmpty ? "Nothing yet on any side" : parts.joined(separator: " \u{00B7} ")
    }

    private func consilienceRow(_ score: (aligned: Int, counted: Int), _ rows: [Consilience.Row]) -> some View {
        let counts = Dictionary(grouping: rows, by: \.verdict).mapValues(\.count)
        let summary = [Consilience.Verdict.aligned, .clash, .hollow, .unclaimed]
            .compactMap { v in counts[v].map { "\($0) \(v.label.lowercased())" } }
            .joined(separator: ", ")
        return HStack(spacing: 10) {
            Text("+1 Consilience").font(Theme.serif(16)).foregroundStyle(Theme.violetDeep).frame(width: 118, alignment: .leading)
            Text("Do the six agree across all three strands? \(summary.isEmpty ? "Nothing tagged yet." : summary)")
                .font(.ui(12.5, weight: .semibold)).foregroundStyle(Theme.violetDeep)
            Spacer()
            Text("\(score.aligned) of \(score.counted)").font(Theme.label(12)).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(Theme.violet))
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.violetPale))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.violet, lineWidth: 2))
    }

    // MARK: Zu-zu's one question

    @ViewBuilder private func sidePanel(_ target: Consilience.Row?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    NovaFace(size: 34)
                    Text("\(Agent.name): the biggest mismatch").font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
                }
                if let r = target {
                    let q = Consilience.question(for: r)
                    Text(q.context).font(.ui(13)).foregroundStyle(Theme.muted)
                    Text(wording ?? q.question).font(Theme.serif(20)).foregroundStyle(Theme.ink)
                    answerArea(r, question: wording ?? q.question)
                } else if let b = brokenPredictions.first {
                    Text("In your story \u{201C}\(b.story.title.isEmpty ? "untitled" : b.story.title)\u{201D}, it didn't happen the way your graph says: \(cardName(b.arrow.fromCardId)) \(b.arrow.effect.label.lowercased()) \(cardName(b.arrow.toCardId)).")
                        .font(.ui(13)).foregroundStyle(Theme.muted)
                    Text("Is that link wrong, or was something else going on in your story?").font(Theme.serif(20)).foregroundStyle(Theme.ink)
                } else {
                    Text("Nothing to ask yet. Tag values on your Mirror cards, your links in the Workshop and your stories in the Studio, and I'll look for where they disagree.")
                        .font(.ui(13)).foregroundStyle(Theme.muted)
                }
            }
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.coralPale))

            VStack(alignment: .leading, spacing: 6) {
                SmallCaps("The four results")
                ForEach([Consilience.Verdict.aligned, .clash, .hollow, .unclaimed], id: \.self) { v in
                    HStack(alignment: .top, spacing: 6) {
                        VerdictChip(verdict: v)
                        Text(v.meaning).font(.ui(12)).foregroundStyle(Theme.ink)
                    }
                }
                if !brokenPredictions.isEmpty {
                    Text("\(brokenPredictions.count) stor\(brokenPredictions.count == 1 ? "y" : "ies") didn't turn out the way your graph predicts.")
                        .font(.ui(12)).foregroundStyle(Theme.coral).padding(.top, 4)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private func answerArea(_ r: Consilience.Row, question: String) -> some View {
        if let mode = answerMode {
            Text(mode).font(Theme.label(12)).foregroundStyle(Theme.coralInk)
            HStack(alignment: .top, spacing: 8) {
                TextField("Say it in your own words", text: $answer, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(2...6).padding(10)
                    .foregroundStyle(Theme.ink)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                MicButton(text: $answer)
            }
            HStack(spacing: 8) {
                Button("Save to my Mirror") { save(r, mode: mode, question: question) }
                    .buttonStyle(ChipStyle(selected: true))
                    .disabled(answer.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Cancel") { answerMode = nil; answer = "" }
                    .buttonStyle(ChipStyle(selected: false))
            }
        } else {
            FlowRow(spacing: 8) {
                ForEach(["Change the argument", "Rethink the value", "Both can be true, because\u{2026}"], id: \.self) { m in
                    Button(m) { answerMode = m }
                        .buttonStyle(ChipStyle(selected: m == "Change the argument"))
                }
            }
        }
    }

    /// The answer goes to the Mirror as a new reflection, so it lands in the lotus like any other.
    private func save(_ r: Consilience.Row, mode: String, question: String) {
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let bookId = stories.first?.bookId ?? selfCards.first?.bookId ?? ""
        let card = SelfCardRecord(text: text, bookId: bookId, sessionId: "office")
        context.insert(card)
        try? context.save()
        EventLog.append("consilience_answered", detail: "\(r.foundation.rawValue) \(r.verdict.rawValue) [\(mode)] \(question) -> \(text)",
                        bookId: bookId, in: context)
        answer = ""
        answerMode = nil
    }

    private func reword(_ target: Consilience.Row?) async {
        wording = nil
        guard let r = target else { return }
        let q = Consilience.question(for: r)
        let out = await AITasks.shared.draftQuestion(template: q.question, situation: q.context)
        wording = out
    }
}

private struct VerdictChip: View {
    let verdict: Consilience.Verdict
    private var colors: (bg: Color, fg: Color) {
        switch verdict {
        case .aligned: return (Color(hex: 0xD9F2E3), Color(hex: 0x167A45))
        case .clash: return (Color(hex: 0xFDE2DC), Color(hex: 0xB83A22))
        case .hollow: return (Color(hex: 0xFFF1CC), Color(hex: 0x8A6400))
        case .unclaimed: return (Color(hex: 0xE3F0F7), Color(hex: 0x1F6E93))
        case .quiet: return (Color(hex: 0xEEEAE2), Color(hex: 0x8A8377))
        }
    }

    var body: some View {
        Text(verdict.label).font(Theme.label(11)).foregroundStyle(colors.fg)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(colors.bg))
            .fixedSize()
    }
}

/// A bar that grows right for "upholds" and left for "works against".
private struct SignedBar: View {
    let value: Double
    let scale: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2 - 1
            let w = min(half, half * abs(value) / (scale * 3))
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.rule).frame(width: 2, height: 20).offset(x: half)
                if value > 0.01 {
                    Capsule().fill(color).frame(width: max(6, w), height: 11).offset(x: half + 2)
                } else if value < -0.01 {
                    Capsule().fill(Theme.coral).frame(width: max(6, w), height: 11).offset(x: half - max(6, w))
                }
            }
            .frame(height: geo.size.height)
        }
        .frame(height: 22)
    }
}
