import SwiftUI
import SwiftData
import PDFKit

struct PageCheckPrompt {
    let hit: PageHit?
    let cardIds: [String]
}

enum LastRun {
    case walk(String)
    case sim(String, Effect)
}

/// The session for one book: the rulebook (build → test Zu-zu → find the break → one question → repair → reflect),
/// selection, and the in-memory runs. The app moves between steps by fixed rules, never because the AI decided to.
@MainActor
@Observable
final class Workspace {
    let bookId: String
    let framework = Framework.empathicSenseMaking

    var lensIndex = 0
    var promptIndex = 0

    /// The current step. Only `go(_:)` changes it, and only as the rulebook allows.
    private(set) var step: SessionStep = .build
    /// This book's open session: the saved step, the open question, confidence and counts.
    private(set) var session: SessionRecord?
    /// For the idle pop-up: when the learner last did something, and whether we already offered to reflect.
    @ObservationIgnored var lastActivity = Date()
    @ObservationIgnored var idleOffered = false
    /// Reflect starts with a quiet pause; the reflection fields appear when it ends.
    var reflectPauseEnds: Date?
    var selectedCardId: String?
    var selectedArrowId: String?
    var connectFromId: String?
    var currentPage = 1
    var showPDF = true

    var meters: [String: Double] = [:]

    /// Progress of the current walk or run, for "Zu-zu is playing your graph · 2 of 3".
    var progressIndex = 0
    var progressTotal = 0
    /// Fluid plays every arrow; crystal plays only page-backed arrows ("does it hold?").
    var simMode: SimMode = .fluid
    /// The last simulation, kept for the ending card and the level line.
    var simResult: SimResult?
    var simBeatShown = 0
    /// Which of the six S's the learner is on (0 Sense-Making, 3 Simulations).
    var sixS: Int { (simResult != nil || (isPlaying && !meters.isEmpty)) ? 3 : 0 }
    var isPlaying = false
    var activeCardId: String?
    var activeArrowId: String?

    var novaLine = "Hi, I'm \(Agent.name). My brain is your graph: I only know the cards and arrows you give me. Read, make a few cards, draw arrows, then test me."
    var currentBreak: Break?
    var pageCheck: PageCheckPrompt?
    var answerDraft = ""
    var muted = false
    var canvasSize = CGSize(width: 600, height: 480)
    var document: PDFDocument?

    @ObservationIgnored var context: ModelContext?
    let voice = NovaVoice()
    let pdfController = PDFController()
    @ObservationIgnored private var runTask: Task<Void, Never>?
    @ObservationIgnored private var lastRun: LastRun?

    init(bookId: String) {
        self.bookId = bookId
    }

    // MARK: Framework prompts

    var lens: FrameworkStep { framework.steps[lensIndex] }
    var promptItem: LensPrompt { lens.prompts[min(promptIndex, lens.prompts.count - 1)] }
    /// The question as shown: Kole's question with a hook from the page in its blank, or Kole's wording as is.
    var prompt: String { slotPhrase ?? promptItem.text }
    /// True when the shown question has a hook from the page (Kole's wording is then shown beneath it).
    var isRewritten: Bool { slotPhrase != nil }

    /// The phrase pulled from the PDF for the current question's slot, and its page.
    var slotPhrase: String?
    var slotPage = 0
    var slotStatus: SlotStatus = .idle
    /// A sentence from the page that speaks to the current lens, picked without AI. Always shown.
    var pageQuote: String?
    var quotePage = 0
    @ObservationIgnored private var slotTask: Task<Void, Never>?
    @ObservationIgnored private var slotCache: [String: String] = [:]

    enum SlotStatus: Equatable {
        case idle, noBlank, filling, filled, modelOff, notFound, waiting, failed(String)
    }

    var slotLoading: Bool { slotStatus == .filling }

    func selectLens(_ i: Int) {
        lensIndex = i
        promptIndex = 0
        touch()
        persist()
        refreshSlot()
    }

    func nextPrompt() {
        if promptIndex + 1 < lens.prompts.count {
            promptIndex += 1
        } else {
            lensIndex = (lensIndex + 1) % framework.steps.count
            promptIndex = 0
        }
        touch()
        persist()
        refreshSlot()
    }

    /// Ties the question to the PDF page being read: a quoted sentence for the lens (no AI),
    /// and, for questions with a blank, a phrase from the page filled in by the on-device model.
    func refreshSlot() {
        slotTask?.cancel()
        slotPhrase = nil
        guard let doc = document else { slotStatus = .idle; return }
        let page = currentPage

        let quote = PageFinder.keySentence(doc, from: page, cues: promptItem.slot.map { slotCues($0) } ?? lens.cues)
        pageQuote = quote?.text
        quotePage = quote?.page ?? 0

        // Kole's question stays his. The AI only supplies a short hook from the page for the question's blank,
        // so the question asks about the learner's own situation, never the author's (Kole, 2026-12-14).
        guard let template = promptItem.template, let slot = promptItem.slot else { slotStatus = .noBlank; return }
        let key = "\(lens.id).\(promptIndex).\(page)"
        if let cached = slotCache[key] {
            slotPhrase = cached.isEmpty ? nil : cached
            slotPage = page
            slotStatus = cached.isEmpty ? .notFound : .filled
            return
        }
        guard AITasks.shared.isAvailable else { slotStatus = .modelOff; return }
        // Rulebook: the AI rewrites lens questions only while the learner is building.
        guard Rulebook.allows(.rewriteLensQuestion, in: step) else { slotStatus = .waiting; return }
        // The page being read, plus the next one when this one is short (a title page).
        // A short passage around the quoted sentence (short prompts fail less often on device).
        let text = PageFinder.passage(doc, around: quote?.text, page: quote?.page ?? page, maxChars: 900)
        slotStatus = .filling
        slotTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))      // wait until the learner stops scrolling
            if Task.isCancelled { return }
            let result = await AITasks.shared.fillSlot(slot, passage: text)
            guard let self, !Task.isCancelled, self.currentPage == page else { return }
            switch result {
            case .phrase(let phrase):
                let question = template.replacingOccurrences(of: "{}", with: phrase)
                self.slotCache[key] = question
                self.slotPhrase = question
                self.slotPage = page
                self.slotStatus = .filled
            case .notFound:
                self.slotCache[key] = ""
                self.slotStatus = .notFound
            case .failed(let why):
                self.slotStatus = .failed(why)          // not cached: "Try again" or the next page retries
            }
        }
    }

    func retrySlot() {
        slotCache = slotCache.filter { !$0.key.hasPrefix("\(lens.id).\(promptIndex).") }
        refreshSlot()
    }

    private func slotCues(_ kind: SlotKind) -> [String] {
        switch kind {
        case .situation: return framework.steps[0].cues
        case .group: return framework.steps[1].cues
        case .signposts: return framework.steps[2].cues
        case .activity: return framework.steps[3].cues
        case .outsideSystems: return framework.steps[4].cues
        }
    }

    // MARK: Helpers

    func say(_ text: String) {
        novaLine = text
        if !muted { voice.speak(text) }
    }

    func log(_ type: String, _ detail: String) {
        touch()
        guard let context else { return }
        try? context.save()      // save the change first, then log it
        EventLog.append(type, detail: detail, bookId: bookId, in: context)
    }

    /// Rulebook: "Ready to test" needs at least 3 cards and 2 arrows.
    func canTest(_ g: GraphSnapshot) -> Bool { g.cards.count >= 3 && g.arrows.count >= 2 }

    func whatsMissing(_ g: GraphSnapshot) -> String {
        let c = max(0, 3 - g.cards.count), a = max(0, 2 - g.arrows.count)
        var parts: [String] = []
        if c > 0 { parts.append("\(c) more card\(c == 1 ? "" : "s")") }
        if a > 0 { parts.append("\(a) more arrow\(a == 1 ? "" : "s")") }
        return "To test \(Agent.name), add " + parts.joined(separator: " and ") + "."
    }

    func clearRun() {
        stopRun()
        simResult = nil
        meters = [:]
        progressTotal = 0
    }

    func stopPlaying() {
        runTask?.cancel()
        runTask = nil
        voice.stop()
        isPlaying = false
        activeCardId = nil
        activeArrowId = nil
    }

    private func pause(_ line: String) async {
        try? await Task.sleep(for: .seconds(muted ? 1.1 : NovaVoice.duration(line)))
    }

    // MARK: Cards and arrows

    func addCard(text: String, note: String, cite: Bool) {
        guard let context else { return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let x = Double.random(in: 100...max(101, Double(canvasSize.width) - 100))
        let y = Double.random(in: 60...max(61, Double(canvasSize.height) - 60))
        let card = CardRecord(bookId: bookId, text: t, note: note, lensId: lens.id,
                              page: cite ? currentPage : 0, x: x, y: y)
        context.insert(card)
        log("card_added", t)
        selectedCardId = card.id
        selectedArrowId = nil
        nextPrompt()             // Kole: once a card is made, the next lens question comes up by itself
    }

    func tapCard(_ id: String, arrows: [ArrowRecord]) {
        guard let from = connectFromId else {
            selectedCardId = id
            selectedArrowId = nil
            return
        }
        connectFromId = nil
        guard from != id else { return }                       // I-5: no arrow from a card to itself
        if let existing = arrows.first(where: { $0.fromCardId == from && $0.toCardId == id }) {
            selectedArrowId = existing.id                      // I-5: one live arrow per ordered pair
            return
        }
        guard let context else { return }
        let arrow = ArrowRecord(bookId: bookId, from: from, to: id, page: currentPage)
        context.insert(arrow)
        log("arrow_added", "\(from) -> \(id)")
        selectedArrowId = arrow.id
        selectedCardId = nil
    }

    func deleteCard(_ card: CardRecord, arrows: [ArrowRecord]) {
        guard let context else { return }
        selectedCardId = nil
        for a in arrows where a.fromCardId == card.id || a.toCardId == card.id { context.delete(a) }
        log("card_retired", card.text)
        context.delete(card)
    }

    func deleteArrow(_ arrow: ArrowRecord) {
        guard let context else { return }
        selectedArrowId = nil
        log("arrow_retired", arrow.id)
        context.delete(arrow)
    }


    // MARK: The rulebook: steps, saving, resuming

    /// The only way the step changes. Returns false (and changes nothing) when the rulebook refuses the move.
    @discardableResult
    func go(_ trigger: Trigger) -> Bool {
        guard let next = Rulebook.next(step, on: trigger) else { return false }
        let from = step
        step = next
        touch()
        if from == .build && next == .testNova, let s = session {
            // Remember the sense-making prompt: "the page disagrees" steps back to it.
            s.backLensIndex = lensIndex
            s.backPromptIndex = promptIndex
        }
        if next == .reflect && from != .reflect {
            reflectPauseEnds = Date().addingTimeInterval(Rulebook.reflectPause)
        }
        if next == .build && from != .build {
            refreshSlot()            // the lens question may be tailored again
        }
        persist()
        return true
    }

    /// The learner did something: restart the idle clock.
    func touch() {
        lastActivity = Date()
        idleOffered = false
    }

    /// Opens this book's unfinished session, or starts a new one, and picks up where the learner left off.
    func openSession() {
        guard session == nil, let context else { return }
        let id = bookId
        let unfinished = (try? context.fetch(FetchDescriptor<SessionRecord>(
            predicate: #Predicate { $0.bookId == id },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])))?.first { $0.endedAt == nil }
        if let s = unfinished {
            session = s
            resume(s)
        } else {
            startSession()
        }
    }

    private func startSession() {
        guard let context else { return }
        let s = SessionRecord(bookId: bookId, frameworkId: framework.id)
        s.lensIndex = lensIndex
        s.promptIndex = promptIndex
        context.insert(s)
        session = s
        step = .build
        log("session_started", s.id)
    }

    private func resume(_ s: SessionRecord) {
        lensIndex = min(max(0, s.lensIndex), framework.steps.count - 1)
        promptIndex = max(0, s.promptIndex)
        let saved = SessionStep(rawValue: s.stepRaw) ?? .build
        switch saved {
        case .ask, .repair:
            if let kind = BreakKind(rawValue: s.breakKindRaw), !s.breakQuestion.isEmpty {
                currentBreak = Break(kind: kind, cardIds: s.breakCardIds.split(separator: ",").map(String.init),
                                     page: s.breakPage, question: s.breakQuestion,
                                     lensId: s.breakLensId.isEmpty ? nil : s.breakLensId)
                step = saved
                novaLine = saved == .ask ? "Welcome back. I was asking: \(s.breakQuestion)"
                                         : "Welcome back. You were fixing my brain. Change a card or an arrow, then press Test again."
            } else {
                step = .build
            }
        case .findBreak where s.checkPage > 0 || !s.checkCardIds.isEmpty:
            let hit = s.checkPage > 0 ? PageHit(page: s.checkPage, snippet: "", score: 0) : nil
            pageCheck = PageCheckPrompt(hit: hit, cardIds: s.checkCardIds.split(separator: ",").map(String.init))
            step = .findBreak
            if s.checkPage > 0 { currentPage = s.checkPage }
            novaLine = "Welcome back. Does page \(s.checkPage) agree with what my graph predicted?"
        case .reflect:
            step = .reflect
            novaLine = "Welcome back. Let's finish reflecting on this session."
        default:
            // A run or a page search can't be picked up halfway: start again from building.
            step = .build
        }
        log("session_resumed", "\(s.id) at \(step.rawValue)")
    }

    /// Saves the step, the lens prompt and any open question, so leaving mid-session loses nothing.
    func persist() {
        guard let s = session else { return }
        s.stepRaw = step.rawValue
        s.lensIndex = lensIndex
        s.promptIndex = promptIndex
        s.breakKindRaw = currentBreak?.kind.rawValue ?? ""
        s.breakCardIds = currentBreak?.cardIds.joined(separator: ",") ?? ""
        s.breakPage = currentBreak?.page ?? 0
        s.breakQuestion = currentBreak?.question ?? ""
        s.breakLensId = currentBreak?.lensId ?? ""
        s.checkPage = pageCheck?.hit?.page ?? 0
        s.checkCardIds = pageCheck?.cardIds.joined(separator: ",") ?? ""
        try? context?.save()
    }

    // MARK: Confidence and Reflect

    var needsConfidenceBefore: Bool { step == .build && (session?.confidenceBefore ?? 1) == 0 }

    func setConfidenceBefore(_ n: Int) {
        session?.confidenceBefore = n
        log("confidence_recorded", "before \(n)")
        persist()
    }

    /// The Reflect button. Allowed while building, repairing or checking a page; not mid-run or mid-question.
    var canReflect: Bool { !isPlaying && Rulebook.next(step, on: .pressReflect) != nil }

    func pressReflect() {
        guard canReflect else { return }
        pageCheck = nil
        currentBreak = nil
        log("reflect_pressed", step.rawValue)
        go(.pressReflect)
        say("Let's pause. Look away from the screen for ten seconds.")
    }

    /// Kole: the learner ends a session by pressing Reflect, but after 60 s of idle the app offers it once.
    /// Only after Zu-zu has been tested in this session, and never mid-run or mid-question.
    func shouldOfferReflect(now: Date = Date()) -> Bool {
        guard !idleOffered, canReflect, step == .build || step == .repair,
              (session?.tests ?? 0) > 0 else { return false }
        return now.timeIntervalSince(lastActivity) >= Rulebook.idleBeforeReflectOffer
    }

    func skipReflectPause() { reflectPauseEnds = nil }

    func finishReflect(note: String, confidence: Int) {
        guard step == .reflect else { return }
        let before = session?.confidenceBefore ?? 0
        session?.confidenceAfter = confidence
        session?.endedAt = Date()
        log("confidence_recorded", "after \(confidence)")
        log("reflected", note)
        let reflection = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !reflection.isEmpty, let context {
            // What the learner said about their own life waits in the Mirror until they keep it.
            // Zu-zu guesses which lotus square it belongs in; the learner still decides.
            let card = SelfCardRecord(text: reflection, bookId: bookId, sessionId: session?.id ?? "")
            context.insert(card)
            log("self_card_proposed", reflection)
            Task { @MainActor in
                let guess = await AITasks.shared.suggestPetal(for: reflection)
                card.suggestedRaw = guess.first.rawValue
                card.secondRaw = guess.second?.rawValue ?? ""
                card.reason = guess.reason
                try? context.save()
            }
        }
        log("session_ended", session?.id ?? "")
        reflectPauseEnds = nil
        go(.reflected)
        session = nil
        startSession()
        persist()
        let change = before > 0 ? "You went from \(before) to \(confidence) out of 5. " : ""
        let kept = reflection.isEmpty ? "" : "Your reflection is waiting in your Mirror. "
        say("Thanks. \(change)\(kept)Keep building whenever you're ready.")
    }

    // MARK: Test Zu-zu: walk the arrows

    /// The rulebook's gate for every test: enough graph, and a step that allows testing.
    private func mayStartTest(_ g: GraphSnapshot) -> Bool {
        guard canTest(g) else { say(whatsMissing(g)); return false }
        guard Rulebook.next(step, on: .startTest) != nil else {
            say(step == .ask ? "Answer my one question first, or say \u{201C}I don't know yet\u{201D}."
                             : "Finish reflecting first, then test me again.")
            return false
        }
        return true
    }

    /// The Stop button: end the run and go back to building.
    func stopRun() {
        stopPlaying()
        if step == .testNova { go(.backToBuild) }
    }

    func askNova(_ question: String, in g: GraphSnapshot) async {
        guard mayStartTest(g) else { return }
        log("question_to_nova", question)
        go(.startTest)
        guard Rulebook.allows(.matchAskToCard, in: step),
              let card = await AITasks.shared.matchAskToCard(question, cards: g.cards) else {
            go(.backToBuild)
            say("I don't have a card for that yet. That's a gap in my brain. Want to make one?")
            return
        }
        selectedCardId = card.id
        playNova(from: card.id, in: g, intro: "You're asking about \(card.text). ")
    }

    func playNova(from startId: String, in g: GraphSnapshot, intro: String = "") {
        guard mayStartTest(g) else { return }
        stopPlaying()
        guard let walk = NovaWalker.walk(from: startId, in: g) else {
            if step == .testNova { go(.backToBuild) }
            return
        }
        beginTest()
        lastRun = .walk(startId)
        meters = [:]
        progressIndex = 0
        progressTotal = walk.beats.count
        isPlaying = true
        log("nova_walked", "\(g.name(startId)): \(walk.beats.count) beats")

        runTask = Task { [weak self] in
            guard let self else { return }
            self.activeCardId = walk.start.id
            let first = intro + NovaWalker.introLine(walk)
            self.say(first)
            await self.pause(first)
            var lines: [String] = []
            for beat in walk.beats {
                if Task.isCancelled { return }
                self.activeArrowId = beat.arrow.id
                self.activeCardId = beat.to.id
                self.progressIndex += 1
                let line = NovaWalker.beatLine(beat)
                lines.append(line)
                self.say(line)
                await self.pause(line)
            }
            if Task.isCancelled { return }
            if !walk.beats.isEmpty {
                let names = [walk.start.text] + walk.beats.map(\.to.text)
                let template = NovaWalker.summaryTemplate(walk)
                var summary = template
                if Rulebook.allows(.wordWalk, in: self.step) {
                    summary = await AITasks.shared.wordWalk(template: template, beatLines: lines, cardNames: names)
                }
                if Task.isCancelled { return }
                self.say(summary)
                await self.pause(summary)
            }
            let end = NovaWalker.outcomeLine(walk, in: g)
            self.say(end)
            await self.pause(end)
            if Task.isCancelled { return }
            self.isPlaying = false
            self.activeArrowId = nil
            await self.afterWalk(walk, in: g)
        }
    }

    /// Entering a test: clear the last break and page check, and count the test.
    private func beginTest() {
        currentBreak = nil
        pageCheck = nil
        simResult = nil
        go(.startTest)
        session?.tests += 1
        persist()
    }

    private func afterWalk(_ walk: NovaWalk, in g: GraphSnapshot) async {
        go(.runFinished)
        var found: [Break] = []
        if case .deadEnd(let id) = walk.outcome {
            let name = g.name(id)
            let template = "When \(name) changes, who or what moves next, and which page tells you so?"
            let hint = PageFinder.search(document, texts: [name])?.page ?? 0   // a page hint, never the missing arrow
            found.append(Break(kind: .deadEnd, cardIds: [id], page: hint, question: template))
        }
        if let gap = feelingGap(in: g) { found.append(gap) }
        await settle(found, in: g, situation: situation(for: found, in: g))
    }

    // MARK: Simulation: "What happens if?"

    func simulate(from startId: String, push: Effect, in g: GraphSnapshot) {
        guard mayStartTest(g) else { return }
        stopPlaying()
        let played = simMode == .crystal ? g.crystalOnly : g
        let result = Simulator.run(start: startId, push: push, in: played)
        beginTest()
        lastRun = .sim(startId, push)
        simBeatShown = 0
        progressIndex = 0
        progressTotal = result.beats.count - 1
        isPlaying = true
        activeCardId = startId
        log("simulation_run", "\(g.name(startId)) \(push.rawValue) \(simMode.rawValue): \(result.beats.count - 1) beats")

        runTask = Task { [weak self] in
            guard let self else { return }
            var previous = result.beats.first ?? [:]
            withAnimation(.easeInOut(duration: 0.5)) { self.meters = previous }
            let intro = Simulator.introLine(start: startId, push: push, in: g)
            self.say(intro)
            await self.pause(intro)
            for (i, state) in result.beats.enumerated().dropFirst() {
                if Task.isCancelled { return }
                withAnimation(.easeInOut(duration: 0.7)) { self.meters = state }
                self.progressIndex = i
                self.simBeatShown = i
                let line = Simulator.narrate(beat: i, previous: previous, current: state, start: startId, in: g)
                previous = state
                self.say(line)
                await self.pause(line)
            }
            if Task.isCancelled { return }
            self.simResult = result
            let end = result.ending.sentence(in: g)
            self.say(end)
            await self.pause(end)
            if Task.isCancelled { return }
            self.isPlaying = false
            self.activeCardId = nil
            self.beginPageCheck(result, in: g)
        }
    }

    /// Show the page that best matches the outcome cards; the learner judges whether the book agrees.
    /// Finding the page is plain keyword search, not AI.
    private func beginPageCheck(_ result: SimResult, in g: GraphSnapshot) {
        go(.runFinished)
        let movers = result.movers(in: g)
        let hit = PageFinder.search(document, texts: movers.map { g.name($0) })
        pageCheck = PageCheckPrompt(hit: hit, cardIds: movers)
        persist()
        if let hit {
            currentPage = hit.page
            showPDF = true
            say("Here's page \(hit.page). Read it. Does the book agree with what my graph just predicted?")
        } else {
            say("I couldn't find a page about those cards. Does anything you've read agree with what my graph predicted?")
        }
    }

    func verdict(_ v: Verdict, in g: GraphSnapshot) async {
        guard step == .findBreak, let pc = pageCheck else { return }
        pageCheck = nil
        log("page_checked", "\(v.rawValue) p.\(pc.hit?.page ?? 0)")
        if v == .disagrees {
            stepBack(page: pc.hit?.page, cardIds: pc.cardIds, in: g)
        } else {
            var found: [Break] = []
            if let gap = feelingGap(in: g) { found.append(gap) }
            await settle(found, in: g, situation: situation(for: found, in: g))
        }
    }

    /// "The page disagrees": no question. Back to the sense-making prompt the learner was on, with the page open (Kole, 2026-12-14).
    private func stepBack(page: Int?, cardIds: [String], in g: GraphSnapshot) {
        session?.breaksFound += 1
        log("break_found", "\(BreakKind.bookDisagrees.rawValue) p.\(page ?? 0)")
        if let s = session {
            lensIndex = min(max(0, s.backLensIndex), framework.steps.count - 1)
            promptIndex = max(0, s.backPromptIndex)
        }
        if let page, page > 0 { currentPage = page }
        showPDF = true
        selectedCardId = cardIds.first
        go(.pageDisagrees)
        let source = (page ?? 0) > 0 ? "Page \(page ?? 0) tells it differently." : "The book tells it differently."
        say("\(source) Let's go back to \(lens.title): \(promptItem.text) Then change a card or an arrow, and test me again.")
    }

    // MARK: Breaks and the one question

    /// Two weights, one gap: a big difference between evidence strength and feeling is a Socratic trigger.
    private func feelingGap(in g: GraphSnapshot) -> Break? {
        guard let a = g.arrows.first(where: { $0.feeling != nil && abs($0.intensity.value - $0.strength.weight) >= 0.4 }),
              let feeling = a.feeling else { return nil }
        let felt = a.intensity.value > a.strength.weight
        let template = felt
            ? "The arrow from \(g.name(a.from)) to \(g.name(a.to)) feels \(a.intensity.label.lowercased()) \(feeling.label.lowercased()) to you, but you rated its evidence \(a.strength.label.lowercased()): what is the feeling responding to?"
            : "You rated the arrow from \(g.name(a.from)) to \(g.name(a.to)) \(a.strength.label.lowercased()), yet it barely stirs any feeling: why might it matter less to you than the evidence says?"
        return Break(kind: .feelingGap, cardIds: [a.from, a.to], page: a.page, question: template)
    }

    private func situation(for breaks: [Break], in g: GraphSnapshot) -> String {
        guard let b = Rulebook.mostImportant(breaks) else { return "" }
        switch b.kind {
        case .deadEnd:
            return "\(Agent.name) followed the learner's arrows and got stuck at the card '\(g.name(b.cardIds.first ?? ""))', which has no arrows out of it."
        case .feelingGap:
            return "One arrow's evidence strength and its felt intensity are far apart."
        case .missingBridge:
            return "None of the learner's cards connect to what the learner values."
        case .bookDisagrees:
            return ""
        }
    }

    /// The rulebook picks ONE break; with none, back to building.
    private func settle(_ breaks: [Break], in g: GraphSnapshot, situation: String) async {
        guard let b = Rulebook.mostImportant(breaks) else {
            session?.cleanTests += 1
            go(.noBreak)
            say("No break this time. Add another card, or press Play on a card to see what happens if.")
            return
        }
        await raiseBreak(b, situation: situation)
    }

    private func raiseBreak(_ b: Break, situation: String) async {
        guard go(.breakFound(b.kind)) else { return }
        session?.breaksFound += 1
        var b = b
        b.lensId = Rulebook.lensId(for: b.kind)
        let lens = framework.steps.first { $0.id == b.lensId }
        if Rulebook.allows(.draftQuestion, in: step) {
            b.question = await AITasks.shared.draftQuestion(template: b.question, situation: situation, lens: lens)
        }
        guard step == .ask else { return }
        currentBreak = b
        answerDraft = ""
        persist()
        log("break_found", b.kind.rawValue)
        log("question_asked", "\(b.lensId ?? "-"): \(b.question)")
        say(b.question)
    }

    func answer() {
        guard step == .ask else { return }
        let a = answerDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        log("question_answered", a)
        answerDraft = ""
        go(.answered)
        say("Thanks. Now fix my brain: add or change a card or an arrow. Then press Test again.")
    }

    func dontKnow() {
        guard step == .ask else { return }
        log("question_answered", "I don't know yet")
        currentBreak = nil
        go(.dontKnowYet)
        say("That's okay. I'll keep the question open. Let's pause: look away from the screen for ten seconds.")
    }

    func skipRepair() {
        guard step == .repair else { return }
        log("repair_skipped", currentBreak?.kind.rawValue ?? "")
        currentBreak = nil
        go(.skipRepair)
        say("That's okay. Let's pause: look away from the screen for ten seconds.")
    }

    /// "It ends there": the dead-end card is an outcome, not a gap.
    func markEnd(cards: [CardRecord], in g: GraphSnapshot) {
        guard step == .ask, let b = currentBreak, b.kind == .deadEnd, let id = b.cardIds.first,
              let card = cards.first(where: { $0.id == id }) else { return }
        card.isEnd = true
        log("break_dismissed", "ends at \(card.text)")
        currentBreak = nil
        go(.endsThere)
        say("Got it: \(card.text) is where that story ends.")
    }

    func retest(in g: GraphSnapshot) {
        guard step == .repair else { return }
        log("break_repaired", currentBreak?.kind.rawValue ?? "")
        switch lastRun {
        case .walk(let id)? where g.card(id) != nil:
            playNova(from: id, in: g)
        case .sim(let id, let push)? where g.card(id) != nil:
            simulate(from: id, push: push, in: g)
        default:
            currentBreak = nil
            go(.backToBuild)
            say("Pick a card and test me again.")
        }
    }
}
