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
    case understanding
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
    /// Kole: a snooze on the "Ready to reflect?" pop-up, so it stops coming back over and over.
    @ObservationIgnored var reflectSnoozedUntil: Date?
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

    var novaLine = "Hi, I'm \(Agent.name). My brain is your graph: I only know the thoughts and connections you give me. Read, add a few thoughts, connect them, then tap my face to hear what I understand."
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
    /// Kole's question, word for word. It is never reworded (rules doc, rule 1).
    var prompt: String { promptItem.text }

    /// The checked "On this page" line under Kole's question: the author's case as an example, in the third person.
    var pageLine: String?
    var slotPage = 0
    var slotStatus: SlotStatus = .idle
    /// The page sentence shown as the quote: the one the model picked, or the cue-word pick when the model is off.
    var pageQuote: String?
    var quotePage = 0
    @ObservationIgnored private var slotTask: Task<Void, Never>?
    @ObservationIgnored private var slotCache: [String: PageLineResult] = [:]
    /// The sentence each lens picked on each page, so another lens on the same page looks for a different example.
    @ObservationIgnored private var pickedOnPage: [Int: [String: String]] = [:]
    /// Set when a new question comes up, so Zu-zu reads it aloud (with its page line) once the line is ready.
    @ObservationIgnored private var speakQuestionWhenReady = false

    enum SlotStatus: Equatable {
        case idle, filling, filled, rewritten, quoteOnly, modelOff, nothingFits, noSentences, waiting, failed(String)
    }

    var slotLoading: Bool { slotStatus == .filling }

    func selectLens(_ i: Int) {
        lensIndex = i
        promptIndex = 0
        touch()
        persist()
        speakQuestionWhenReady = true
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
        speakQuestionWhenReady = true
        refreshSlot()
    }

    /// Ties Kole's question to the PDF page being read (rules doc, "the lens question card").
    /// The question itself never changes. The app cleans the page into real sentences, the on-device model picks
    /// the one that shows the author's case of what the lens looks for and writes one checked "On this page" line.
    /// Model off or unsure: a sentence picked by cue words is shown as the quote, and no line.
    func refreshSlot() {
        slotTask?.cancel()
        pageLine = nil
        guard let doc = document else { slotStatus = .idle; return }
        let page = currentPage

        // The quote without AI (also the fallback): the best real sentence on this page or the next few.
        let quote = PageFinder.keySentence(doc, from: page, cues: lens.cues)
        pageQuote = quote?.text
        quotePage = quote?.page ?? 0

        let key = "\(lens.id).\(promptIndex).\(page)"
        if let cached = slotCache[key] {
            apply(cached, page: page)
            speakQuestionIfAsked()
            return
        }
        guard AITasks.shared.isAvailable else { slotStatus = .modelOff; speakQuestionIfAsked(); return }
        // Rulebook: the AI ties lens questions to the page only while the learner is building.
        guard Rulebook.allows(.rewriteLensQuestion, in: step) else { slotStatus = .waiting; speakQuestionIfAsked(); return }
        let sentences = PageFinder.realSentences(doc, page: page)
        guard !sentences.isEmpty else {
            // A title or reference page: nothing to tie the question to (and nothing worth quoting from it).
            slotStatus = .noSentences
            speakQuestionIfAsked()
            return
        }
        slotStatus = .filling
        let question = promptItem.text
        let lens = self.lens
        let avoid = Set((pickedOnPage[page] ?? [:]).filter { $0.key != lens.id }.values)
        slotTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))      // wait until the learner stops scrolling
            if Task.isCancelled { return }
            let result = await AITasks.shared.pageLine(question: question, lens: lens, sentences: sentences, avoid: avoid)
            guard let self, !Task.isCancelled, self.currentPage == page else { return }
            if case .failed = result {} else { self.slotCache[key] = result }   // failures aren't cached: "Try again" retries
            self.apply(result, page: page)
            self.speakQuestionIfAsked()
        }
    }

    private func apply(_ result: PageLineResult, page: Int) {
        switch result {
        case .line(let line, let sentence):
            pickedOnPage[page, default: [:]][lens.id] = sentence
            pageLine = line
            pageQuote = sentence
            quotePage = page
            slotPage = page
            slotStatus = .filled
        case .quote(let sentence, _, let why, let voiced):
            pickedOnPage[page, default: [:]][lens.id] = sentence
            log("page_line_rejected", why)
            pageQuote = sentence
            quotePage = page
            if let voiced {
                pageLine = voiced
                slotPage = page
                slotStatus = .rewritten
            } else {
                slotStatus = .quoteOnly
            }
        case .quoteStands(let sentence):
            pickedOnPage[page, default: [:]][lens.id] = sentence
            pageQuote = sentence
            quotePage = page
            slotStatus = .quoteOnly
        case .nothingFits:
            slotStatus = .nothingFits
        case .failed(let why):
            slotStatus = .failed(why)
        }
    }

    func retrySlot() {
        slotCache = slotCache.filter { !$0.key.hasPrefix("\(lens.id).\(promptIndex).") }
        refreshSlot()
    }

    /// Kole: the lens questions are spoken too. Zu-zu reads the question as written, then the page line after a pause.
    /// Never over a walk or a run, and only once per new question (turning pages doesn't repeat it).
    private func speakQuestionIfAsked() {
        guard speakQuestionWhenReady else { return }
        speakQuestionWhenReady = false
        guard !isPlaying, !muted else { return }
        voice.speak(spokenQuestion)
    }

    /// The question as Zu-zu reads it: Kole's words, then "On this page," and the line when there is one.
    var spokenQuestion: String {
        var text = promptItem.text
        if let line = pageLine { text += " … On this page: " + line }
        return text
    }

    /// The speaker button on the lens card.
    func readQuestionAloud() {
        guard !isPlaying else { return }
        voice.speak(spokenQuestion)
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
        if c > 0 { parts.append("\(c) more thought\(c == 1 ? "" : "s")") }
        if a > 0 { parts.append("\(a) more connection\(a == 1 ? "" : "s")") }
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
                                         : "Welcome back. You were fixing my brain. Change a thought or a connection, then press Test again."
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

    /// The Reflect button. Kole (v0.1.33): "Reflect does not respond". The button used to grey out mid-run and
    /// mid-question with no word why, so now it always answers: it stops a run, sets an open question aside,
    /// and goes to Reflect from any step but Reflect itself.
    var canReflect: Bool { step != .reflect }

    func pressReflect() {
        log("reflect_pressed", step.rawValue)
        guard step != .reflect else {
            say("We're already reflecting. Make a bridge below, or press Done when you're ready.")
            return
        }
        if isPlaying || step == .testNova { stopRun() }
        pageCheck = nil
        currentBreak = nil
        if step == .testNova { go(.backToBuild) }
        guard go(.pressReflect) else {
            say("I couldn't move to Reflect from \(step.title). Press Reflect again in a moment.")
            return
        }
        say("Let's pause. Look away from the screen for ten seconds. Then bridge what the book says to what it means to you.")
    }

    /// Kole: the learner ends a session by pressing Reflect, but after 60 s of idle the app offers it once.
    /// Only after Zu-zu has been tested in this session, and never mid-run or mid-question.
    func shouldOfferReflect(now: Date = Date()) -> Bool {
        guard !idleOffered, !isPlaying, step == .build || step == .repair,
              (session?.tests ?? 0) > 0 else { return false }
        if let until = reflectSnoozedUntil, now < until { return false }
        return now.timeIntervalSince(lastActivity) >= Rulebook.idleBeforeReflectOffer
    }

    func skipReflectPause() { reflectPauseEnds = nil }

    /// Snooze the idle pop-up: for some minutes, or (with nil) for the rest of this session.
    func snoozeReflectOffer(minutes: Double?) {
        reflectSnoozedUntil = minutes.map { Date().addingTimeInterval($0 * 60) } ?? .distantFuture
        log("reflect_snoozed", minutes.map { "\(Int($0)) min" } ?? "this session")
        touch()
    }

    // MARK: Bridges (Reflect is where they're made; Kole, 2026-12-17)

    /// Zu-zu's positionality question on a bridge. Fixed words: Reflect asks the AI for nothing.
    static let whereFeltQuestion = "Where have you felt that?"

    /// Joins a Workshop thought to a Mirror thought, from either side. A new belief typed here lands in the Mirror,
    /// kept (the learner wrote it), with Zu-zu's lotus square as a suggestion only.
    func makeBridge(cardId: String, selfCardId: String?, newBelief: String, effect: Effect, feeling: Plutchik?,
                    whereFelt: String, startedFrom: String) {
        guard step == .reflect, let context else { return }
        var beliefId = selfCardId ?? ""
        let typed = newBelief.trimmingCharacters(in: .whitespacesAndNewlines)
        if beliefId.isEmpty {
            guard !typed.isEmpty else { return }
            let belief = SelfCardRecord(text: typed, bookId: bookId, sessionId: session?.id ?? "")
            belief.kindRaw = "belief"
            belief.statusRaw = "kept"
            context.insert(belief)
            beliefId = belief.id
            log("mirror_thought_added", "bridge: \(typed)")
            Task { @MainActor in
                let guess = await AITasks.shared.suggestPetal(for: typed)
                belief.suggestedRaw = guess.first.rawValue
                belief.secondRaw = guess.second?.rawValue ?? ""
                belief.reason = guess.reason
                try? context.save()
            }
        }
        let bridge = BridgeRecord(bookId: bookId, cardId: cardId, selfCardId: beliefId,
                                  startedFrom: startedFrom, sessionId: session?.id ?? "")
        bridge.effect = effect
        bridge.feeling = feeling
        bridge.whereFelt = whereFelt.trimmingCharacters(in: .whitespacesAndNewlines)
        context.insert(bridge)
        log("bridge_made", "\(startedFrom) \(effect.rawValue) \(cardId) <-> \(beliefId) | felt: \(bridge.whereFelt)")
        say(bridge.whereFelt.isEmpty ? "Bridge built. You can come back to where you felt it." : "Bridge built. Thank you for telling me where you felt it.")
    }

    /// Belief first, then the page: the page that best matches the belief's words, opened beside the graph.
    func findPage(for belief: String) {
        if let hit = PageFinder.search(document, texts: [belief]) {
            currentPage = hit.page
            showPDF = true
            say("Page \(hit.page) may speak to that. Add a thought from it, then bridge it to your belief.")
        } else {
            say("I couldn't find a page that matches. Pick a thought you already have, or add one from the page you're reading.")
        }
    }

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
        reflectSnoozedUntil = nil            // a new session may offer Reflect again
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
            say("I don't have a thought about that yet. That's a gap in my brain. Want to make one?")
            return
        }
        selectedCardId = card.id
        playNova(from: card.id, in: g, intro: "You're asking about \(card.text). ")
    }

    /// Words every connection of a walk in order, one model call after another, while Zu-zu is already speaking:
    /// sentence 1 is spoken while sentence 2 is being written. Each falls back to plain wording if it fails a check.
    private func wordLinks(_ arrows: [GArrow], in g: GraphSnapshot) -> [Task<String, Never>] {
        var tasks: [Task<String, Never>] = []
        let useAI = Rulebook.allows(.wordWalk, in: step)
        for a in arrows {
            let fact = NovaWalker.fact(a, in: g)
            let previous = tasks.last
            tasks.append(Task { @MainActor in
                _ = await previous?.value
                if useAI, !Task.isCancelled, let s = await AITasks.shared.linkSentence(fact) { return s }
                return NovaWalker.templateLink(fact)
            })
        }
        return tasks
    }

    /// Joins the app's linking words to a sentence: "Also, " + "A lack of process…" → "Also, a lack of process…".
    private func joined(_ joiner: String, _ sentence: String) -> String {
        guard !joiner.isEmpty else { return sentence }
        let first = sentence.split(separator: " ").first.map(String.init) ?? ""
        let keepCase = first == "I" || (first.count > 1 && first.allSatisfy { $0.isUppercase || !$0.isLetter })
        return joiner + (keepCase ? sentence : sentence.prefix(1).lowercased() + sentence.dropFirst())
    }

    /// Kole: tapping Zu-zu's face starts Zu-zu speaking. "I understand so far…", then every connection in the
    /// direction it points (NovaWalker.understandingOrder), each thought and connection lighting up as it is said.
    /// Then where Zu-zu gets stuck, and the rulebook takes over (a dead end becomes the one question).
    func playUnderstanding(in g: GraphSnapshot) {
        guard mayStartTest(g) else { return }
        stopPlaying()
        let order = NovaWalker.understandingOrder(g)
        guard !order.isEmpty, let firstCard = g.card(order[0].from) else { return }
        beginTest()
        lastRun = .understanding
        meters = [:]
        progressIndex = 0
        progressTotal = order.count
        isPlaying = true
        log("nova_walked", "understanding: \(order.count) connections")
        let sentences = wordLinks(order, in: g)

        runTask = Task { [weak self] in
            guard let self else { return }
            var spoken: [GArrow] = []
            for (i, a) in order.enumerated() {
                if Task.isCancelled { sentences.forEach { $0.cancel() }; return }
                let sentence = await sentences[i].value
                if Task.isCancelled { return }
                let joiner = NovaWalker.joiner(for: a, previous: spoken.last, spokenSoFar: spoken, in: g)
                var line = joined(joiner, sentence)
                if i == 0 { line = joined("I understand so far: ", line) }
                spoken.append(a)
                // Two paths carrying different values meet here: say so once the last of them is spoken.
                if g.incoming(a.to).allSatisfy({ s in spoken.contains { $0.id == s.id } }),
                   let meeting = NovaWalker.valueMeeting(at: a.to, in: g) {
                    line += " " + meeting
                }
                self.activeCardId = a.from
                self.activeArrowId = a.id
                self.progressIndex = i + 1
                self.say(line)
                try? await Task.sleep(for: .seconds(0.6))
                self.activeCardId = a.to
                await self.pause(line)
            }
            if Task.isCancelled { return }
            let end = NovaWalker.closing(g)
            self.activeArrowId = nil
            self.say(end)
            await self.pause(end)
            if Task.isCancelled { return }
            self.isPlaying = false
            self.activeCardId = nil
            let outcome: WalkOutcome = NovaWalker.deadEnds(g).first.map { .deadEnd(cardId: $0.id) } ?? .answered
            await self.afterWalk(NovaWalk(start: firstCard, beats: [], outcome: outcome), in: g)
        }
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
        let sentences = wordLinks(walk.beats.map(\.arrow), in: g)

        runTask = Task { [weak self] in
            guard let self else { return }
            self.activeCardId = walk.start.id
            if walk.beats.isEmpty {
                let first = intro + NovaWalker.introLine(walk)
                self.say(first)
                await self.pause(first)
            }
            for (i, beat) in walk.beats.enumerated() {
                if Task.isCancelled { sentences.forEach { $0.cancel() }; return }
                let sentence = await sentences[i].value
                if Task.isCancelled { return }
                var line = i == 0 ? joined("I understand so far: ", sentence) : joined("In turn, ", sentence)
                if i == 0 { line = intro + line }
                self.activeArrowId = beat.arrow.id
                self.activeCardId = beat.to.id
                self.progressIndex += 1
                self.say(line)
                await self.pause(line)
            }
            if Task.isCancelled { return }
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
            let template = "You haven't told me what follows from \u{201C}\(name)\u{201D}. What comes next, and which page tells you so?"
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
            say("I couldn't find a page about those thoughts. Does anything you've read agree with what my graph predicted?")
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
        say("\(source) Let's go back to \(lens.title): \(promptItem.text) Then change a thought or a connection, and test me again.")
    }

    // MARK: Breaks and the one question

    /// Two weights, one gap: a big difference between evidence strength and feeling is a Socratic trigger.
    private func feelingGap(in g: GraphSnapshot) -> Break? {
        guard let a = g.arrows.first(where: { $0.feeling != nil && abs($0.intensity.value - $0.strength.weight) >= 0.4 }),
              let feeling = a.feeling else { return nil }
        let felt = a.intensity.value > a.strength.weight
        let template = felt
            ? "The connection from \u{201C}\(g.name(a.from))\u{201D} to \u{201C}\(g.name(a.to))\u{201D} feels \(a.intensity.label.lowercased()) \(feeling.label.lowercased()) to you, but you rated its evidence \(a.strength.label.lowercased()): what is the feeling responding to?"
            : "You rated the connection from \u{201C}\(g.name(a.from))\u{201D} to \u{201C}\(g.name(a.to))\u{201D} \(a.strength.label.lowercased()), yet it barely stirs any feeling: why might it matter less to you than the evidence says?"
        return Break(kind: .feelingGap, cardIds: [a.from, a.to], page: a.page, question: template)
    }

    private func situation(for breaks: [Break], in g: GraphSnapshot) -> String {
        guard let b = Rulebook.mostImportant(breaks) else { return "" }
        switch b.kind {
        case .deadEnd:
            return "\(Agent.name) followed the learner's connections and got stuck at the thought '\(g.name(b.cardIds.first ?? ""))', which has no connections out of it."
        case .feelingGap:
            return "One connection's evidence strength and its felt intensity are far apart."
        case .missingBridge:
            return "None of the learner's thoughts connect to what the learner values."
        case .bookDisagrees:
            return ""
        }
    }

    /// The rulebook picks ONE break; with none, back to building.
    private func settle(_ breaks: [Break], in g: GraphSnapshot, situation: String) async {
        guard let b = Rulebook.mostImportant(breaks) else {
            session?.cleanTests += 1
            go(.noBreak)
            say("No break this time. Add another thought, or press Play on a thought to see what happens if.")
            return
        }
        await raiseBreak(b, situation: situation, in: g)
    }

    private func raiseBreak(_ b: Break, situation: String, in g: GraphSnapshot) async {
        guard go(.breakFound(b.kind)) else { return }
        session?.breaksFound += 1
        var b = b
        b.lensId = Rulebook.lensId(for: b.kind)
        let lens = framework.steps.first { $0.id == b.lensId }
        if Rulebook.allows(.draftQuestion, in: step) {
            b.question = await AITasks.shared.draftQuestion(template: b.question, situation: situation, lens: lens,
                                                            mustMention: b.cardIds.prefix(2).map { g.name($0) })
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
        say("Thanks. Now fix my brain: add or change a thought or a connection. Then press Test again.")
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
        case .understanding?:
            playUnderstanding(in: g)
        default:
            currentBreak = nil
            go(.backToBuild)
            say("Pick a thought and test me again.")
        }
    }
}
