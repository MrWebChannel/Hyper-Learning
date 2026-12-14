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

    var step: SessionStep = .build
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
    /// The question as shown: Kole's question rewritten for the page being read, or Kole's wording as is.
    var prompt: String { slotPhrase ?? promptItem.text }
    /// True when the shown question is the on-device rewrite (Kole's wording is then shown beneath it).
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
        case idle, noBlank, filling, filled, modelOff, notFound, failed(String)
    }

    var slotLoading: Bool { slotStatus == .filling }

    func selectLens(_ i: Int) {
        lensIndex = i
        promptIndex = 0
        refreshSlot()
    }

    func nextPrompt() {
        if promptIndex + 1 < lens.prompts.count {
            promptIndex += 1
        } else {
            lensIndex = (lensIndex + 1) % framework.steps.count
            promptIndex = 0
        }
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

        guard AITasks.shared.isAvailable else { slotStatus = .modelOff; return }
        let original = promptItem.text
        let lensName = "\(lens.title), \(lens.thinker)"
        let focus = lens.focus
        let key = "\(lens.id).\(promptIndex).\(page)"
        if let cached = slotCache[key] {
            slotPhrase = cached.isEmpty ? nil : cached
            slotPage = page
            slotStatus = cached.isEmpty ? .notFound : .filled
            return
        }
        // The page being read, plus the next one when this one is short (a title page).
        // A short passage around the quoted sentence (short prompts fail less often on device).
        let text = PageFinder.passage(doc, around: quote?.text, page: quote?.page ?? page, maxChars: 900)
        slotStatus = .filling
        slotTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))      // wait until the learner stops scrolling
            if Task.isCancelled { return }
            let result = await AITasks.shared.rewriteQuestion(original, lens: lensName, focus: focus, passage: text)
            guard let self, !Task.isCancelled, self.currentPage == page else { return }
            switch result {
            case .phrase(let phrase):
                self.slotCache[key] = phrase
                self.slotPhrase = phrase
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
        stopPlaying()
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

    // MARK: Test Zu-zu: walk the arrows

    func askNova(_ question: String, in g: GraphSnapshot) async {
        guard canTest(g) else { say(whatsMissing(g)); return }
        log("question_to_nova", question)
        guard let card = await AITasks.shared.matchAskToCard(question, cards: g.cards) else {
            say("I don't have a card for that yet. That's a gap in my brain. Want to make one?")
            return
        }
        selectedCardId = card.id
        playNova(from: card.id, in: g, intro: "You're asking about \(card.text). ")
    }

    func playNova(from startId: String, in g: GraphSnapshot, intro: String = "") {
        guard canTest(g) else { say(whatsMissing(g)); return }
        stopPlaying()
        guard let walk = NovaWalker.walk(from: startId, in: g) else { return }
        lastRun = .walk(startId)
        step = .testNova
        currentBreak = nil
        pageCheck = nil
        meters = [:]
        simResult = nil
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
                let summary = await AITasks.shared.wordWalk(template: NovaWalker.summaryTemplate(walk),
                                                            beatLines: lines, cardNames: names)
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

    private func afterWalk(_ walk: NovaWalk, in g: GraphSnapshot) async {
        step = .findBreak
        if case .deadEnd(let id) = walk.outcome {
            let name = g.name(id)
            let template = "When \(name) changes, what changes next, and which page tells you so?"
            let hint = PageFinder.search(document, texts: [name])?.page ?? 0   // a page hint, never the missing arrow
            await raiseBreak(Break(kind: .deadEnd, cardIds: [id], page: hint, question: template),
                        situation: "\(Agent.name) followed the learner's arrows and got stuck at the card '\(name)', which has no arrows out of it.")
        } else {
            await checkFeelingGaps(in: g)
        }
    }

    // MARK: Simulation: "What happens if?"

    func simulate(from startId: String, push: Effect, in g: GraphSnapshot) {
        guard canTest(g) else { say(whatsMissing(g)); return }
        stopPlaying()
        let played = simMode == .crystal ? g.crystalOnly : g
        let result = Simulator.run(start: startId, push: push, in: played)
        lastRun = .sim(startId, push)
        simResult = nil
        simBeatShown = 0
        progressIndex = 0
        progressTotal = result.beats.count - 1
        step = .testNova
        currentBreak = nil
        pageCheck = nil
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
    private func beginPageCheck(_ result: SimResult, in g: GraphSnapshot) {
        step = .findBreak
        let movers = result.movers(in: g)
        let hit = PageFinder.search(document, texts: movers.map { g.name($0) })
        pageCheck = PageCheckPrompt(hit: hit, cardIds: movers)
        if let hit {
            currentPage = hit.page
            showPDF = true
            say("Here's page \(hit.page). Read it. Does the book agree with what my graph just predicted?")
        } else {
            say("I couldn't find a page about those cards. Does anything you've read agree with what my graph predicted?")
        }
    }

    func verdict(_ v: Verdict, in g: GraphSnapshot) async {
        guard let pc = pageCheck else { return }
        pageCheck = nil
        log("page_checked", "\(v.rawValue) p.\(pc.hit?.page ?? 0)")
        if v == .disagrees {
            let names = pc.cardIds.map { g.name($0) }
            let template = "Which arrow would you change so your graph tells the same story as page \(pc.hit?.page ?? currentPage)?"
            await raiseBreak(Break(kind: .bookDisagrees, cardIds: pc.cardIds, page: pc.hit?.page ?? 0, question: template),
                        situation: "The learner's graph predicted changes in \(names.joined(separator: ", ")), and the learner judged that the page disagrees.")
        } else {
            await checkFeelingGaps(in: g)
        }
    }

    // MARK: Breaks and the one question

    /// Two weights, one gap: a big difference between evidence strength and feeling is a Socratic trigger.
    private func checkFeelingGaps(in g: GraphSnapshot) async {
        let gap = g.arrows.first { $0.feeling != nil && abs($0.intensity.value - $0.strength.weight) >= 0.4 }
        if let a = gap, let feeling = a.feeling {
            let felt = a.intensity.value > a.strength.weight
            let template = felt
                ? "The arrow from \(g.name(a.from)) to \(g.name(a.to)) feels \(a.intensity.label.lowercased()) \(feeling.label.lowercased()) to you, but you rated its evidence \(a.strength.label.lowercased()): what is the feeling responding to?"
                : "You rated the arrow from \(g.name(a.from)) to \(g.name(a.to)) \(a.strength.label.lowercased()), yet it barely stirs any feeling: why might it matter less to you than the evidence says?"
            await raiseBreak(Break(kind: .feelingGap, cardIds: [a.from, a.to], page: a.page, question: template),
                        situation: "One arrow's evidence strength and its felt intensity are far apart.")
        } else {
            step = .build
            say("No break this time. Add another card, or press Play on a card to see what happens if.")
        }
    }

    private func raiseBreak(_ b: Break, situation: String) async {
        var b = b
        b.question = await AITasks.shared.draftQuestion(template: b.question, situation: situation)
        currentBreak = b
        step = .ask
        answerDraft = ""
        log("break_found", b.kind.rawValue)
        log("question_asked", b.question)
        say(b.question)
    }

    func answer() {
        let a = answerDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        log("question_answered", a)
        answerDraft = ""
        step = .repair
        say("Thanks. Now fix my brain: add or change a card or an arrow. Then press Test again.")
    }

    func dontKnow() {
        log("question_answered", "I don't know yet")
        currentBreak = nil
        step = .reflect
        say("That's okay. Let's pause for a moment.")
    }

    /// "It ends there": the dead-end card is an outcome, not a gap.
    func markEnd(cards: [CardRecord], in g: GraphSnapshot) {
        guard let b = currentBreak, b.kind == .deadEnd, let id = b.cardIds.first,
              let card = cards.first(where: { $0.id == id }) else { return }
        card.isEnd = true
        log("break_dismissed", "ends at \(card.text)")
        currentBreak = nil
        step = .build
        say("Got it: \(card.text) is where that story ends.")
    }

    func retest(in g: GraphSnapshot) {
        log("break_repaired", currentBreak?.kind.rawValue ?? "")
        currentBreak = nil
        switch lastRun {
        case .walk(let id)? where g.card(id) != nil:
            playNova(from: id, in: g)
        case .sim(let id, let push)? where g.card(id) != nil:
            simulate(from: id, push: push, in: g)
        default:
            step = .build
            say("Pick a card and test me again.")
        }
    }

    func finishReflect(note: String, confidence: Int) {
        log("reflected", "confidence \(confidence): \(note)")
        step = .build
        say("Thanks. Keep building whenever you're ready.")
    }
}
