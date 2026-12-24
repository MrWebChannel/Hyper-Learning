import SwiftUI
import SwiftData

/// Teaching in the Office (v9 mock-ups, screen 12): a class around any PDF, what learners do each week, and their work back.
struct TeachingDesk: View {
    /// Opens the class as learners see it.
    let onTry: (CourseRecord) -> Void
    @Environment(\.modelContext) private var context
    @AppStorage("courseId") private var courseId = ""
    @AppStorage("my.name") private var myName = ""
    @Query(sort: \CourseRecord.createdAt) private var courses: [CourseRecord]
    @Query(sort: \BookRecord.addedAt) private var books: [BookRecord]
    @Query(sort: \BoardRecord.createdAt) private var madeBoards: [BoardRecord]
    @Query(sort: \ParcelRecord.sentAt, order: .reverse) private var parcels: [ParcelRecord]
    @State private var weekId = ""
    @State private var editing: CourseEdit?
    @State private var saving: ParcelToSave?
    @State private var opening = false
    @State private var showing: ParcelRecord?
    @State private var note = ""

    /// Classes made on this Mac. One from another teacher isn't yours to change.
    private var classes: [CourseRecord] { courses.filter { $0.kind == .college && $0.teacher.isEmpty } }
    private var course: CourseRecord? { classes.first { $0.id == courseId } ?? classes.first }
    private var boards: [BoardGraphic] { madeBoards.map(\.graphic) + BoardGraphic.builtIn }

    var body: some View {
        Group {
            if let c = course {
                let sections = c.sections
                let mine = books.filter { $0.courseId == c.id }
                let week = sections.first { $0.id == weekId } ?? sections.first
                HStack(alignment: .top, spacing: 18) {
                    weeks(c, sections, mine, open: week).frame(width: 268)
                    plan(c, sections, mine, week)
                    ScrollView {
                        VStack(spacing: 14) {
                            guards
                            back(c)
                        }
                        .padding(.bottom, 14)
                    }
                    .frame(width: 350)
                }
                .padding(.bottom, 14)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Put a class around any PDF").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                    Text("Name the class, add its PDF, and list the weeks with the page each one starts on. The PDF is never changed.")
                        .font(.ui(15)).foregroundStyle(Theme.muted)
                    Button("+ New class") { editing = CourseEdit(course: nil, kind: .college) }.buttonStyle(FillButton(color: Theme.teal))
                }
                .modifier(WhiteCard(padding: 24))
            }
        }
        .sheet(item: $editing) { e in CourseEditor(course: e.course, kind: e.kind, books: books) { courseId = $0 } }
        .sheet(item: $showing) { r in WorkSheet(record: r) }
        .modifier(ParcelSaver(item: $saving, onSaved: { note = "Saved. Now send it to your class, with the PDF." }))
        .modifier(ParcelOpener(isPresented: $opening) { if case .classWork(let id) = $0 { courseId = id } })
    }

    // MARK: Weeks

    private func weeks(_ c: CourseRecord, _ sections: [CourseSection], _ mine: [BookRecord], open: CourseSection?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Menu {
                ForEach(classes) { o in Button(o.title) { courseId = o.id; note = "" } }
                Button("New class\u{2026}") { editing = CourseEdit(course: nil, kind: .college) }
            } label: {
                Text("\(c.title) \u{25BE}").font(Theme.serif(18)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 10)
            SmallCaps("Weeks").padding(.horizontal, 12).padding(.top, 4)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(sections.enumerated()), id: \.element.id) { i, s in
                        Button { weekId = s.id } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                SmallCaps("Week \(i + 1)", color: Theme.teal)
                                Text(s.title.isEmpty ? s.number : s.title).font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
                                Text(place(s, sections, mine)).font(.ui(12.5)).foregroundStyle(Theme.muted)
                            }
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11).fill(s.id == open?.id ? Theme.tealPaper : Color.clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button("Edit weeks and PDFs") { editing = CourseEdit(course: c) }.buttonStyle(FillButton(color: Theme.quiet, text: Theme.ink, wide: true))
            Text("The PDF is never changed. Your class sits beside it.").font(.ui(12.5)).foregroundStyle(Theme.muted).padding(.horizontal, 12)
        }
        .modifier(WhiteCard(padding: 12, fillsHeight: true))
    }

    private func pages(_ s: CourseSection, _ sections: [CourseSection], _ mine: [BookRecord]) -> Range<Int>? {
        CourseText.pages(of: s, in: sections, firstBook: mine.first?.id ?? "")
    }

    private func place(_ s: CourseSection, _ sections: [CourseSection], _ mine: [BookRecord]) -> String {
        guard let b = mine.first(where: { $0.id == s.bookId }) ?? mine.first else { return "No PDF yet" }
        guard let p = pages(s, sections, mine) else { return b.title }
        return b.title + (p.upperBound == Int.max ? ", from p. \(p.lowerBound)" : ", p. \(p.lowerBound) to \(p.upperBound - 1)")
    }

    // MARK: What learners do

    private func plan(_ c: CourseRecord, _ sections: [CourseSection], _ mine: [BookRecord], _ week: CourseSection?) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            if let w = week {
                let n = (sections.firstIndex { $0.id == w.id } ?? 0) + 1
                let list = w.activities ?? ClassActivity.standard(for: w)
                Text("Week \(n): what learners do, in order").font(Theme.serif(21)).foregroundStyle(Theme.ink)
                ScrollView {
                    VStack(spacing: 9) {
                        ForEach(list) { a in activity(a, title: a.title(pages: pages(w, sections, mine), boards: BoardGraphic.builtIn), in: w, list) }
                    }
                }
            } else {
                Text("No weeks yet").font(Theme.serif(21)).foregroundStyle(Theme.ink)
                Text("List them with \u{201C}Edit weeks and PDFs\u{201D}. Give each one the page it starts on.").font(.ui(14.5)).foregroundStyle(Theme.muted)
                Spacer()
            }
            HStack(spacing: 8) {
                Text("Your name").font(.ui(13.5)).foregroundStyle(Theme.muted)
                TextField("Your name", text: $myName).textFieldStyle(.plain).font(.ui(14.5)).foregroundStyle(Theme.ink)
                    .padding(9).background(RoundedRectangle(cornerRadius: 10).fill(Color.white)).frame(maxWidth: 220)
            }
            FlowRow(spacing: 10) {
                Button("Save the class file") { send(c, mine) }.buttonStyle(FillButton(color: Theme.teal))
                    .disabled(sections.isEmpty || myName.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Try it as a learner") { fillIn(c); onTry(c) }.buttonStyle(FillButton(color: .white, text: Theme.ink))
            }
            Text(note.isEmpty ? "Learners open the file in their Library and add the PDF themselves." : note)
                .font(.ui(13)).foregroundStyle(note.isEmpty ? Theme.muted : Theme.teal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func activity(_ a: ClassActivity, title: String, in w: CourseSection, _ list: [ClassActivity]) -> some View {
        let i = list.firstIndex { $0.id == a.id } ?? 0
        return HStack(spacing: 12) {
            Menu {
                if i > 0 { Button("Move up") { change(w, list) { $0.swapAt(i, i - 1) } } }
                if i + 1 < list.count { Button("Move down") { change(w, list) { $0.swapAt(i, i + 1) } } }
                if a.kind == .board {
                    // Only boards every copy of the app has: your own don't travel with the class yet.
                    ForEach(BoardGraphic.builtIn) { b in Button("Use \u{201C}\(b.title)\u{201D}") { change(w, list) { $0[i].ref = b.id } } }
                }
            } label: {
                Image(systemName: "line.3.horizontal").font(.system(size: 14)).foregroundStyle(Theme.muted).frame(width: 24, height: 28).contentShape(Rectangle())
            }
            .fixedSize()
            .accessibilityLabel("Move or change")
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.ui(15, weight: .bold)).foregroundStyle(a.on ? Theme.ink : Theme.muted)
                Text(a.line).font(.ui(12.5)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Toggle("", isOn: Binding(get: { a.on }, set: { v in change(w, list) { $0[i].on = v } })).labelsHidden().tint(Theme.teal)
                .accessibilityLabel(title)
        }
        .padding(.horizontal, 13).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12).fill(a.on ? Color.white : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.rule, style: StrokeStyle(lineWidth: 1.5, dash: a.on ? [] : [5, 4])))
    }

    private func change(_ w: CourseSection, _ list: [ClassActivity], _ f: (inout [ClassActivity]) -> Void) {
        guard let c = course else { return }
        var all = c.sections
        guard let at = all.firstIndex(where: { $0.id == w.id }) else { return }
        var new = list
        f(&new)
        all[at].activities = new
        c.sections = all
        note = ""
        try? context.save()
    }

    /// Writes down the lists nobody changed yet, so the class page shows them too.
    private func fillIn(_ c: CourseRecord) {
        guard c.sections.contains(where: { $0.activities == nil }) else { return }
        c.sections = c.sections.map { s in
            var out = s
            out.activities = s.activities ?? ClassActivity.standard(for: s)
            return out
        }
        try? context.save()
    }

    private func send(_ c: CourseRecord, _ mine: [BookRecord]) {
        // The ids of the PDFs here mean nothing on a learner's Mac, and neither do ticks.
        let clean = c.sections.map { s in
            var out = s
            out.done = false
            out.pdf = (mine.first { $0.id == s.bookId } ?? mine.first)?.title
            out.bookId = ""
            out.activities = (s.activities ?? ClassActivity.standard(for: s)).map { a in
                var b = a
                b.done = false
                return b
            }
            return out
        }
        let plan = ClassPlan(title: c.title, blurb: c.blurb, domains: c.domainsRaw, goals: c.goalsRaw, colorIndex: c.colorIndex,
                             sections: clean, pdfs: mine.map(\.title))
        let p = Parcel.sealed(.classPlan, about: c.id, from: myName.trimmingCharacters(in: .whitespaces), plan)
        saving = ParcelToSave(parcel: p, body: "", name: "Class, \(c.title)")
    }

    // MARK: On the right

    private var guards: some View {
        VStack(alignment: .leading, spacing: 0) {
            SmallCaps("Hard to hand to an AI", color: Theme.coral).padding(.bottom, 7)
            guardRow("On", "Changes to the graph and board are logged")
            guardRow("On", "A gesture and a question picked at the last second")
            guardRow("On", "\(Agent.name) asks how it connects to your own life")
            guardRow("On", "The file is signed when it is saved")
            guardRow("Later", "Pasting is counted, then stopped")
            Text("This makes cheating harder and easier to spot. It cannot prove that no AI helped.")
                .font(.ui(13)).foregroundStyle(Theme.muted).padding(.top, 9)
        }
        .modifier(WhiteCard())
    }

    private func guardRow(_ state: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.rule).frame(height: 1)
            HStack(alignment: .top, spacing: 10) {
                Text(state).font(.ui(14, weight: .bold)).foregroundStyle(state == "On" ? Theme.teal : Theme.muted).frame(width: 38, alignment: .leading)
                Text(text).font(.ui(14)).foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 9)
        }
    }

    /// The newest file from each learner.
    private func latest(_ c: CourseRecord) -> [ParcelRecord] {
        var seen = Set<String>()
        return parcels.filter { p in
            guard p.incoming, p.kind == .classWork, p.about == c.id else { return false }
            return seen.insert(p.letter(ClassWork.self)?.learnerId ?? p.id).inserted
        }
    }

    private func back(_ c: CourseRecord) -> some View {
        let list = latest(c)
        return VStack(alignment: .leading, spacing: 8) {
            SmallCaps("What you get back")
            Text("Three questions per learner").font(.ui(15, weight: .bold)).foregroundStyle(Theme.ink)
            Text("Is it thought through? Could \(Agent.name) learn from it? Can the learner explain it?").font(.ui(14)).foregroundStyle(Theme.ink)
            Text("You give the grade.").font(.ui(14)).foregroundStyle(Theme.ink)
            ForEach(list) { r in
                Button { showing = r } label: {
                    HStack(spacing: 10) {
                        Initial(name: r.from, color: Theme.teal, size: 30)
                        Text(r.from.isEmpty ? "No name" : r.from).font(.ui(14.5, weight: .bold)).foregroundStyle(Theme.ink)
                        Spacer(minLength: 4)
                        Text(r.grade.isEmpty ? "Not graded" : r.grade).font(.ui(13)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Button("Open a learner's file") { opening = true }.buttonStyle(FillButton.quiet)
        }
        .modifier(WhiteCard())
    }
}

extension ClassActivity {
    /// The list a week starts with. Its ids are fixed by the week, so ticks and moves find the same rows each time.
    static func standard(for s: CourseSection) -> [ClassActivity] {
        standard.map { a in
            var b = a
            b.id = s.id + "." + a.kind.rawValue
            return b
        }
    }
}

// MARK: - One learner's work

/// The evidence behind the three questions. The app counts; the teacher judges.
private struct WorkSheet: View {
    @Bindable var record: ParcelRecord
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(record.from.isEmpty ? "A learner" : record.from).font(Theme.serif(24)).foregroundStyle(Theme.ink)
                    Text("Sent \(record.sentAt.formatted(date: .abbreviated, time: .shortened))").font(.ui(13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Chip(record.signedOK ? "Signed, unchanged" : "Changed after signing", record.signedOK ? .on : .coral)
                Button("Done") { try? context.save(); dismiss() }.buttonStyle(FillButton(color: Theme.teal))
            }
            .padding(20)
            Divider()
            ScrollView {
                if let w = record.letter(ClassWork.self) {
                    VStack(alignment: .leading, spacing: 14) {
                        question("Is it thought through?") {
                            ForEach(Array(w.sections.enumerated()), id: \.offset) { _, s in
                                line("\(s.label): \(s.thoughts) thoughts, \(s.connections) connections, \(s.ticked) of \(s.asked) steps ticked")
                            }
                            ForEach(Array(w.graphs.enumerated()), id: \.offset) { _, g in GraphLines(graph: g) }
                            ForEach(Array(w.boards.enumerated()), id: \.offset) { _, b in
                                line("Board, \(b.title). How: \(b.how) Why: \(b.why)")
                            }
                        }
                        question("Could \(Agent.name) learn from it?") {
                            line("\(Agent.name) was tested \(w.tests) time\(w.tests == 1 ? "" : "s") on these graphs.")
                            line("\(w.logged) logged changes. " + (w.logIntact ? "The log is complete." : "The log has a gap or a change in it."))
                        }
                        question("Can the learner explain it?") {
                            if w.takes.isEmpty { line("No video yet.") }
                            ForEach(Array(w.takes.enumerated()), id: \.offset) { _, t in
                                Text("\(t.title), \(ScriptText.clock(Int(t.duration.rounded())))").font(.ui(14, weight: .bold)).foregroundStyle(Theme.ink)
                                line(t.words.isEmpty ? "No transcript." : "\u{201C}\(t.words)\u{201D}")
                            }
                            if !w.takes.isEmpty { line("Ask the learner for the video files to watch them.") }
                        }
                        ParcelField(label: "Your grade", hint: "In any form you use", text: $record.grade)
                        ParcelField(label: "Your notes", hint: "Only on this Mac", text: $record.note)
                    }
                    .padding(20)
                }
            }
        }
        .frame(minWidth: 580, idealWidth: 700, minHeight: 540, idealHeight: 720)
        .background(Theme.paper)
    }

    private func question<C: View>(_ q: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(q).font(Theme.serif(19)).foregroundStyle(Theme.ink)
            content()
        }
        .modifier(WhiteCard(padding: 16))
    }

    private func line(_ t: String) -> some View { Text(t).font(.ui(14)).foregroundStyle(Theme.ink) }
}

// MARK: - The learner's side

/// This week's list on a section's page.
struct WeekList: View {
    let activities: [ClassActivity]
    let pages: Range<Int>?
    let onStart: (ClassActivity) -> Void
    let onTick: (ClassActivity) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What to do, in order").font(Theme.serif(21)).foregroundStyle(Theme.ink)
            ScrollView {
                VStack(spacing: 9) {
                    ForEach(activities) { a in
                        let title = a.title(pages: pages, boards: BoardGraphic.builtIn)
                        HStack(spacing: 13) {
                            Button { onTick(a) } label: {
                                Image(systemName: a.done ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).foregroundStyle(a.done ? Theme.teal : Theme.rule)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(a.done ? "\(title), done" : "Mark \(title) as done")
                            VStack(alignment: .leading, spacing: 1) {
                                SmallCaps(a.room.title, color: a.room.color)
                                Text(title).font(.ui(15.5, weight: .bold)).foregroundStyle(Theme.ink)
                                Text(a.line).font(.ui(13)).foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 0)
                            Button("Start") { onStart(a) }
                                .buttonStyle(a.id == activities.first { !$0.done }?.id ? FillButton(color: Theme.teal) : FillButton.quiet)
                        }
                        .padding(.horizontal, 15).padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Send your work in a class to its teacher. Shows what goes in before it is saved.
struct SendWorkSheet: View {
    let course: CourseRecord
    let work: CourseWork
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StoryRecord.createdAt) private var stories: [StoryRecord]
    @Query(sort: \ArrangementRecord.createdAt) private var arrangements: [ArrangementRecord]
    @Query private var madeBoards: [BoardRecord]
    @Query(sort: \EventRecord.seq) private var events: [EventRecord]
    @AppStorage("my.name") private var name = ""
    @AppStorage("my.id") private var myId = ""
    @State private var saving: ParcelToSave?
    @State private var saved = false

    private var ids: Set<String> { Set(work.books.map(\.id)) }
    private var teacher: String { course.teacher.isEmpty ? "your teacher" : course.teacher }
    private var takes: [TakeRecord] { work.takes.filter { ids.contains($0.bookId) } }
    /// Only the Workshop's boards: the Mirror's never leave this Mac.
    private var boards: [ArrangementRecord] {
        arrangements.filter { $0.roomRaw == Room.workshop.rawValue && $0.keptAt != nil && ids.contains($0.bookId) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Send your work to \(teacher)").font(Theme.serif(24)).foregroundStyle(Theme.ink)
                Spacer()
                Button(saved ? "Close" : "Cancel") { dismiss() }.buttonStyle(FillButton.quiet)
                Button("Save the file") { save() }.buttonStyle(FillButton(color: Theme.teal))
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ParcelField(label: "Your name", hint: "As your teacher knows you", text: $name)
            VStack(alignment: .leading, spacing: 6) {
                SmallCaps("What goes in it", color: Theme.teal)
                line("\(work.books.count) graph\(work.books.count == 1 ? "" : "s") from this class, with pages")
                line("\(boards.count) board\(boards.count == 1 ? "" : "s"), with your how and why")
                line("\(takes.count) take\(takes.count == 1 ? "" : "s"): the length and the words, not the video")
                line("How many times you tested \(Agent.name), and how many changes were logged")
                Text("Nothing from your Mirror is in it.").font(.ui(14, weight: .bold)).foregroundStyle(Theme.violetDeep)
            }
            .modifier(WhiteCard(padding: 16))
            Text(saved ? "Saved. Now send the file to \(teacher)." : "The file is signed on this Mac, so your teacher can see if it was changed.")
                .font(.ui(14)).foregroundStyle(saved ? Theme.teal : Theme.muted)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(minWidth: 540, idealWidth: 620, minHeight: 440, idealHeight: 480)
        .background(Theme.paper)
        .modifier(ParcelSaver(item: $saving, onSaved: { saved = true }))
    }

    private func line(_ t: String) -> some View { Text(t).font(.ui(14.5)).foregroundStyle(Theme.ink) }

    private func save() {
        if myId.isEmpty { myId = "learner." + UUID().uuidString }
        let sections = course.sections
        let graphics = madeBoards.map(\.graphic) + BoardGraphic.builtIn
        let letter = ClassWork(
            learnerId: myId,
            sections: sections.map { s in
                let p = work.progress(on: s, in: sections)
                let asked = (s.activities ?? []).filter(\.on)
                return ClassWork.Section(label: s.label, thoughts: p.thoughts, connections: p.connections, ticked: asked.filter(\.done).count, asked: asked.count)
            },
            graphs: work.books.map { SharedGraph.make($0, cards: work.cards, arrows: work.arrows) },
            tests: work.books.reduce(0) { $0 + work.tests($1.id) },
            takes: takes.map { t in
                let s = stories.first { $0.id == t.storyId }?.title ?? ""
                return VideoNote.make(t, title: s.isEmpty ? t.perspective.label : s)
            },
            boards: boards.map { a in ClassWork.Board(title: graphics.first { $0.id == a.boardId }?.title ?? "Board", how: a.how, why: a.why) },
            logged: events.filter { ids.contains($0.bookId) }.count,
            logIntact: EventLog.verify(events) == nil)
        let who = name.trimmingCharacters(in: .whitespaces)
        let p = Parcel.sealed(.classWork, about: course.id, from: who, letter)
        saving = ParcelToSave(parcel: p, body: "", name: "\(course.title), \(who)")
    }
}
