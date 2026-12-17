import SwiftUI
import SwiftData

/// The Office's starter sheets (Kole, 2026-12-17): RAISEC, Values-FM and MoralFoundation at signup, retaken in each
/// course; Self-Clarity, Brand Matrix and ODORS free beside them; the rest locked until a course edition unlocks it.
/// Below the sheets: said vs shown. Zu-zu asks about the biggest gap first, and the bars come after.
struct StarterSheetsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \QuestionnaireRunRecord.takenAt, order: .reverse) private var runs: [QuestionnaireRunRecord]
    @Query private var books: [BookRecord]
    @Query private var arrows: [ArrowRecord]
    @Query private var links: [MirrorLinkRecord]
    @Query private var stories: [StoryRecord]
    @AppStorage("openBookId") private var openBookId = ""

    @State private var taking: TakeRequest?
    @State private var showBars = false
    @State private var wording: String?
    @State private var answer = ""

    struct TakeRequest: Identifiable {
        let sheet: Questionnaire
        let courseId: String
        var id: String { sheet.id + "|" + courseId }
    }

    private var openBook: BookRecord? { books.first { $0.id == openBookId } }
    private func latest(_ id: String) -> QuestionnaireRunRecord? { runs.first { $0.sheetId == id } }
    private func bookTitle(_ id: String) -> String { id.isEmpty ? "signup" : (books.first { $0.id == id }?.title ?? "a course") }

    private var saidShownRows: [SaidShown.Row]? {
        guard let run = latest(Questionnaire.values.id) else { return nil }
        var items: [(tags: [FoundationTag], weight: Double)] = []
        for a in arrows { items.append((tags: FoundationTag.list(a.tagsRaw), weight: a.strength.weight)) }
        for l in links { if let v = l.value { items.append((tags: [v], weight: l.strength.weight)) } }
        for st in stories { items.append((tags: FoundationTag.list(st.tagsRaw), weight: 1.0)) }
        return SaidShown.rows(answers: run.answers, shown: items)
    }

    var body: some View {
        let rows = saidShownRows
        let gap = rows.flatMap { SaidShown.biggestGap($0) }
        HStack(alignment: .top, spacing: 24) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    SmallCaps("Starter sheets: at signup, and again in each course", color: Theme.violet)
                    ForEach(Questionnaire.free.filter(\.isStarter)) { q in sheetRow(q) }
                    SmallCaps("Also free", color: Theme.violet).padding(.top, 8)
                    ForEach(Questionnaire.free.filter { !$0.isStarter }) { q in sheetRow(q) }
                    SmallCaps("Unlocked by an HCS course edition", color: Theme.muted).padding(.top, 8)
                    FlowRow(spacing: 6) {
                        ForEach(Questionnaire.lockedNames, id: \.self) { n in
                            Label(n, systemImage: "lock.fill").font(.system(size: 12))
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .foregroundStyle(Theme.muted).background(Capsule().fill(Theme.segment))
                        }
                    }
                    Text("Each sheet is Kole's, for education only: modified and not validated.")
                        .font(.system(size: 11.5)).foregroundStyle(Theme.muted).padding(.top, 4)
                }
            }
            saidShownPanel(rows, gap).frame(width: 400)
        }
        .sheet(item: $taking) { req in
            QuestionnaireTaker(sheet: req.sheet) { answers in
                let run = QuestionnaireRunRecord(sheetId: req.sheet.id, courseId: req.courseId, answers: answers)
                context.insert(run)
                try? context.save()
                EventLog.append("questionnaire_taken", detail: "\(req.sheet.id) for \(bookTitle(req.courseId))", bookId: req.courseId, in: context)
                showBars = false
            }
        }
        .task(id: gapKey(gap)) { await reword(gap) }
    }

    // MARK: Sheets

    private func sheetRow(_ q: Questionnaire) -> some View {
        let last = latest(q.id)
        let needsCourse = q.isStarter && q.ready && last != nil && openBook != nil
            && !runs.contains { $0.sheetId == q.id && $0.courseId == openBookId }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(q.title).font(Theme.serif(18)).foregroundStyle(Theme.ink)
                    Text(q.comingNote ?? q.purpose).font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                }
                Spacer()
                if q.ready {
                    if needsCourse, let book = openBook {
                        Button("Retake for \(book.title)") { taking = TakeRequest(sheet: q, courseId: book.id) }
                            .buttonStyle(VioletButton(filled: true))
                    }
                    Button(last == nil ? "Take it" : "Take again") {
                        taking = TakeRequest(sheet: q, courseId: last == nil ? "" : openBookId)
                    }
                    .buttonStyle(VioletButton(filled: last == nil))
                }
            }
            if let last { result(q, last) }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
        .opacity(q.ready ? 1 : 0.6)
    }

    @ViewBuilder
    private func result(_ q: Questionnaire, _ run: QuestionnaireRunRecord) -> some View {
        let a = run.answers
        let when = "Last taken \(run.takenAt.formatted(date: .abbreviated, time: .omitted)) (\(bookTitle(run.courseId)))"
        VStack(alignment: .leading, spacing: 4) {
            switch q.id {
            case "raisec":
                let r = QScore.raisec(a)
                Text("Holland code: \(r.code)").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.violetDeep)
                Text(FoundationFramework.riasec.foundations.map { "\($0.title) \(r.counts[$0] ?? 0)" }.joined(separator: " \u{00B7} "))
                    .font(.system(size: 12)).foregroundStyle(Theme.ink)
            case "values-fm":
                let v = QScore.values(a)
                let top = MirrorPlay.circle.sorted { (v[$0] ?? 0) > (v[$1] ?? 0) }.prefix(3)
                Text("Top values: " + top.map(\.title).joined(separator: ", ")).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.violetDeep)
                Text(QScore.higherOrder(v).map { "\($0.0) \(String(format: "%.1f", $0.1))" }.joined(separator: " \u{00B7} "))
                    .font(.system(size: 12)).foregroundStyle(Theme.ink)
            case "self-clarity":
                let history = runs.filter { $0.sheetId == q.id }.reversed().map { "\(QScore.clarity($0.answers))" }
                Text("Clarity: \(QScore.clarity(a)) of 60 (average is about 38–40)").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.violetDeep)
                if history.count > 1 {
                    Text("Over time: " + history.joined(separator: " \u{2192} ")).font(.system(size: 12)).foregroundStyle(Theme.ink)
                }
            case "brand-matrix":
                let b = QScore.brand(a)
                Text(b.lines.map { "\($0.0) \($0.1)" }.joined(separator: " \u{00B7} ")).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.violetDeep)
                Text("A line of 30 or less is weak. Each line runs through your core.").font(.system(size: 12)).foregroundStyle(Theme.ink)
            case "odors":
                let o = QScore.odors(a)
                Text(o.map { "\($0.0) \($0.1)/\($0.2)" }.joined(separator: " \u{00B7} ")).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.violetDeep)
                Text(QScore.odorsNote(o)).font(.system(size: 12)).foregroundStyle(Theme.ink)
            default:
                EmptyView()
            }
            Text(when).font(.system(size: 11)).foregroundStyle(Theme.muted)
        }
    }

    // MARK: Said vs shown

    private func gapKey(_ gap: SaidShown.Gap?) -> String {
        switch gap {
        case .saidNotShown(let v)?: return "said-" + v.rawValue
        case .shownNotSaid(let v)?: return "shown-" + v.rawValue
        case nil: return "none"
        }
    }

    private func reword(_ gap: SaidShown.Gap?) async {
        wording = nil
        guard let gap else { return }
        let q = SaidShown.question(for: gap)
        wording = await AITasks.shared.draftQuestion(template: q.question, situation: q.context)
    }

    @ViewBuilder
    private func saidShownPanel(_ rows: [SaidShown.Row]?, _ gap: SaidShown.Gap?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                NovaFace(size: 34)
                Text("\(Agent.name): what you said vs what you show").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            }
            if rows == nil {
                Text("Take the Values sheet first. Then I'll compare what you said matters with the values your connections and stories actually carry.")
                    .font(.system(size: 13)).foregroundStyle(Theme.mutedOnDark)
            } else if let gap {
                let q = SaidShown.question(for: gap)
                Text(q.context).font(.system(size: 13)).foregroundStyle(Theme.mutedOnDark)
                Text(wording ?? q.question).font(Theme.serif(20)).foregroundStyle(.white)
                HStack(alignment: .top, spacing: 8) {
                    TextField("Say it in your own words", text: $answer, axis: .vertical)
                        .textFieldStyle(.plain).lineLimit(2...6).padding(10)
                        .foregroundStyle(.white)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
                    MicButton(text: $answer)
                }
                HStack(spacing: 8) {
                    Button("Save to my Mirror") { save(wording ?? q.question) }
                        .buttonStyle(ChipStyle(selected: true, dark: true))
                        .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button(showBars ? "Hide the bars" : "Show me the bars") { withAnimation { showBars.toggle() } }
                        .buttonStyle(ChipStyle(selected: false, dark: true))
                }
            } else {
                Text("What you said and what you show line up, or there aren't enough value tags on your connections and stories yet.")
                    .font(.system(size: 13)).foregroundStyle(Theme.mutedOnDark)
                Button(showBars ? "Hide the bars" : "Show me the bars") { withAnimation { showBars.toggle() } }
                    .buttonStyle(ChipStyle(selected: false, dark: true))
            }
            if showBars, let rows { bars(rows) }
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.stage))
    }

    private func bars(_ rows: [SaidShown.Row]) -> some View {
        let maxShown = max(0.01, rows.map { abs($0.shown) }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Said").font(Theme.label(11)).foregroundStyle(Color(hex: 0xC9BBFF))
                Text("Shown").font(Theme.label(11)).foregroundStyle(Theme.tealBright)
            }
            ForEach(rows) { r in
                HStack(spacing: 8) {
                    Text(r.value.title).font(.system(size: 12)).foregroundStyle(.white).frame(width: 96, alignment: .leading)
                    VStack(spacing: 3) {
                        ValueMeter(value: max(-1, min(1, r.said / 2.5)))
                        ValueMeter(value: r.shown / maxShown, color: Theme.tealBright)
                    }
                }
            }
            Text("Said: your Values sheet, centred on your own average. Shown: value tags on your connections and stories.")
                .font(.system(size: 11)).foregroundStyle(Theme.mutedOnDark)
        }
    }

    private func save(_ question: String) {
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let card = SelfCardRecord(text: text, bookId: "", sessionId: "office-said-shown")
        context.insert(card)
        try? context.save()
        EventLog.append("said_shown_answered", detail: "\(question) -> \(text)", bookId: "", in: context)
        answer = ""
    }
}

/// Takes one sheet: Kole's items word for word, one row of answer chips each.
struct QuestionnaireTaker: View {
    let sheet: Questionnaire
    let done: ([Int]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var answers: [Int] = []

    private var answered: Int { answers.filter { $0 > 0 }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    SmallCaps("Education purpose only", color: Theme.violet)
                    Text(sheet.title).font(Theme.serif(26)).foregroundStyle(Theme.ink)
                    Text(sheet.instructions).font(.system(size: 14)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Text("\(answered) of \(sheet.items.count)").font(.system(size: 14).monospacedDigit()).foregroundStyle(Theme.muted)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(sheet.items.enumerated()), id: \.offset) { i, item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(i + 1). \(item.text)").font(.system(size: 15)).foregroundStyle(Theme.ink)
                            FlowRow(spacing: 6) {
                                ForEach(Array(sheet.scale.enumerated()), id: \.offset) { n, label in
                                    Button(label) { if i < answers.count { answers[i] = n + 1 } }
                                        .buttonStyle(VioletButton(filled: i < answers.count && answers[i] == n + 1))
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                    }
                }
            }
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(VioletButton(filled: false))
                Spacer()
                Text(answered < sheet.items.count ? "Skipped items count as no answer." : "All answered.")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
                Button("Save") { done(answers); dismiss() }
                    .buttonStyle(VioletButton(filled: true))
                    .disabled(answered == 0)
            }
        }
        .padding(24)
        .frame(minWidth: 720, minHeight: 640)
        .background(Theme.paper)
        .onAppear { if answers.isEmpty { answers = Array(repeating: 0, count: sheet.items.count) } }
    }
}
