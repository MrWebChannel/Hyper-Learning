import Foundation
import Observation

/// Runs the buyer test: Zu-zu's call, the learner's call, and the self-test. Nothing is saved; the results can be copied.
@MainActor
@Observable
final class BuyerTest {
    enum Mode: String, CaseIterable { case zuzu, you, check
        var title: String {
            switch self {
            case .zuzu: return "1. \(Agent.name) calls"
            case .you: return "2. You call"
            case .check: return "3. Self-test"
            }
        }
    }
    enum Who { case zuzu, you, buyer, app, guide }

    struct Turn: Identifiable {
        let id = UUID()
        let who: Who
        var text: String
        var note = ""
        /// The learner's verdict on what the buyer heard; nil until they give one.
        var heardRight: Bool?
        /// Only the buyer's answers to the learner can be judged.
        var canJudge = false
    }

    struct CheckLine: Identifiable {
        let id = UUID()
        let title: String
        let ok: Bool?
        let detail: String
    }

    private(set) var call = BuyerCall()
    private(set) var turns: [Turn] = []
    private(set) var checks: [CheckLine] = []
    private(set) var busy = false
    /// Who is talking, for the faces.
    private(set) var speaking: Who?
    var board: [String] = BuyerCall.goodBoard
    /// The AI rewords the buyer's line; off, he says the written one. Off since v0.1.49: in Kole's first call it took
    /// half a second a turn and gave the written line back every time.
    var reword = false
    /// The microphone opens by itself on the learner's turn, and a quiet moment sends the line.
    var handsFree = true
    let taker = TurnTaker()
    /// A third voice reads the instructions aloud, always between lines and never while the microphone is open.
    var guideOn = true {
        didSet { if !guideOn, speaking == .guide { skipGuide() } }
    }
    /// The last instruction read aloud, so the same one isn't repeated every turn.
    @ObservationIgnored private var lastPrompt = ""
    /// True while the neural voices load before a call.
    private(set) var gettingReady = false

    /// The two voices, and the sound being heard, for the waves.
    @ObservationIgnored let voices = CallVoices()
    @ObservationIgnored private var job: Task<Void, Never>?
    /// Bumped when a call is stopped or restarted, so an answer still on its way is dropped.
    @ObservationIgnored private var run = 0

    // MARK: Calls

    func reset() {
        stop()
        call = BuyerCall()
        turns = []
        lastPrompt = ""
    }

    func stop() {
        run += 1
        job?.cancel()
        job = nil
        voices.stop()
        taker.stop()
        speaking = nil
        gettingReady = false
        busy = false
    }

    /// Stops the talking only, so the microphone doesn't record it.
    func hush() { voices.stop() }

    /// Zu-zu goes down its board in order and says only what is on it.
    func startZuzu() {
        reset()
        let lines = board.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let mine = run
        busy = true
        job = Task {
            await getReady(mine)
            await guide("Listen to \(Agent.name) call \(BuyerCall.name). \(Agent.name) can only say what is on its board.", mine)
            await open(mine)
            for line in lines {
                guard mine == run, !call.ended else { break }
                await speak(line, as: .zuzu, mine)
                guard mine == run else { return }
                await answer(line, judge: false, mine)
            }
            guard mine == run else { return }
            if !call.agreed, !call.ended {
                await speak(call.stuckLine, as: .zuzu, tone: .weary, mine)
            }
            guard mine == run else { return }
            await result(call.agreed
                ? "\(BuyerCall.name) agreed. Take a line off the board and call again to see where it breaks."
                : "\(BuyerCall.name) did not agree. Change the board and call again.", mine)
            if mine == run { busy = false }
        }
    }

    func startYou() {
        reset()
        let mine = run
        busy = true
        job = Task {
            await getReady(mine)
            await guide("You are calling \(BuyerCall.name). He answers first. Then it's your turn.", mine)
            await open(mine)
            await readPrompt(mine)
            guard mine == run else { return }
            busy = false
            yourTurn()
        }
    }

    /// The learner's line, spoken or typed, after they've checked the words.
    func send(_ text: String, note: String = "") {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !busy, !call.ended, !turns.isEmpty else { return }
        taker.stop()
        turns.append(Turn(who: .you, text: line, note: note))
        let mine = run
        busy = true
        job = Task {
            await answer(line, judge: true, mine)
            guard mine == run else { return }
            if call.ended {
                await result(call.agreed ? "\(BuyerCall.name) agreed." : "The call ended without a yes.", mine)
            } else {
                await readPrompt(mine)
            }
            guard mine == run else { return }
            busy = false
            yourTurn()
        }
    }

    /// Opens the microphone for the learner, when hands-free is on and there's a call to answer.
    func yourTurn() {
        guard handsFree, !busy, !call.ended, !turns.isEmpty else { return }
        taker.listen { [weak self] line, how in self?.send(line, note: how) }
    }

    func judge(_ id: UUID, right: Bool) {
        guard let i = turns.firstIndex(where: { $0.id == id }) else { return }
        turns[i].heardRight = right
    }

    private func getReady(_ mine: Int) async {
        gettingReady = true
        await voices.getReady(guideOn ? [.zuzu, .buyer, .guide] : [.zuzu, .buyer])
        if mine == run { gettingReady = false }
    }

    // MARK: The guide

    /// Cuts the instruction short. The call goes on from there.
    func skipGuide() {
        guard speaking == .guide else { return }
        voices.stop()
    }

    /// An instruction, shown in the list and read aloud.
    private func guide(_ text: String, _ mine: Int) async {
        guard mine == run, guideOn else { return }
        await speak(text, as: .guide, mine)
    }

    /// The prompt for the learner's next line. It's already on screen, so it's only read aloud, and only when it changes.
    private func readPrompt(_ mine: Int) async {
        guard mine == run, guideOn, call.prompt != lastPrompt else { return }
        lastPrompt = call.prompt
        speaking = .guide
        await voices.say(call.prompt, as: .guide)
        if mine == run { speaking = nil }
    }

    /// How the call ended: always shown, read aloud when the guide is on.
    private func result(_ text: String, _ mine: Int) async {
        guard mine == run else { return }
        turns.append(Turn(who: .app, text: text))
        guard guideOn else { return }
        speaking = .guide
        await voices.say(text, as: .guide)
        if mine == run { speaking = nil }
    }

    private func open(_ mine: Int) async {
        guard mine == run else { return }
        await speak(BuyerCall.opening, as: .buyer, mine)
    }

    private func speak(_ text: String, as who: Who, tone: BuyerTone = .plain, _ mine: Int) async {
        turns.append(Turn(who: who, text: text))
        speaking = who
        await voices.say(text, as: who == .buyer ? .buyer : who == .guide ? .guide : .zuzu, tone: tone)
        if mine == run { speaking = nil }
    }

    private func answer(_ said: String, judge: Bool, _ mine: Int) async {
        let t0 = Date()
        let match = await AITasks.shared.hearBuyerPoints(said)
        guard mine == run else { return }
        let hearTime = Date().timeIntervalSince(t0)
        let reply = call.hear(match)

        var line = reply.line
        var wordTime = 0.0
        var wordNote = ""
        if reword, reply.canReword {
            let t1 = Date()
            let out = await AITasks.shared.rewordBuyerLine(reply.line, after: said)
            guard mine == run else { return }
            wordTime = Date().timeIntervalSince(t1)
            if let say = out.say { line = say } else { wordNote = "Written line used, because the AI's wording failed: \(out.why)" }
        }

        var note = "Heard: \(Self.describe(match))\nHearing \(Self.secs(hearTime))"
        if wordTime > 0 { note += ", wording \(Self.secs(wordTime))" }
        turns.append(Turn(who: .buyer, text: line, note: note, canJudge: judge))
        let id = turns.last?.id
        speaking = .buyer
        let spoken = await voices.say(line, as: .buyer, tone: reply.tone)
        guard mine == run else { return }
        speaking = nil
        guard let i = turns.firstIndex(where: { $0.id == id }) else { return }
        turns[i].note += ", voice \(Self.secs(spoken.wait)). Reply began after \(Self.secs(hearTime + wordTime + spoken.wait))."
        if !spoken.voice.isEmpty { turns[i].note += "\nSpoken by: \(spoken.voice)" }
        if !wordNote.isEmpty { turns[i].note += "\n" + wordNote }
        if let p = spoken.problem, p != "stopped" { turns[i].note += ", because \(p)" }
    }

    static func describe(_ m: BuyerMatch) -> String {
        let names = m.points.compactMap { BuyerCall.point($0)?.about }
        let by = m.by == "AI" ? "" : " (matched by keywords, the AI is off or didn't answer)"
        if names.isEmpty { return "none of his points" + by }
        return (m.sure ? "" : "not sure, maybe ") + names.joined(separator: " + ") + by
    }

    static func secs(_ s: Double) -> String { String(format: "%.1f s", s) }

    // MARK: Self-test

    func startCheck() {
        reset()
        checks = []
        let mine = run
        busy = true
        job = Task {
            await check(mine)
            if mine == run { busy = false }
        }
    }

    private func check(_ mine: Int) async {
        checks.append(CheckLine(title: "On-device AI", ok: AITasks.shared.isAvailable, detail: AITasks.shared.statusText))

        // The voices first, while you're listening.
        await getReady(mine)
        guard mine == run else { return }
        for (who, line) in [(CallVoices.Speaker.zuzu, "Hello Marcus, this is \(Agent.name)."),
                            (CallVoices.Speaker.buyer, "Hello. I've got about five minutes."),
                            (CallVoices.Speaker.guide, "I'm your guide. I read the instructions.")] where who != .guide || guideOn {
            let spoken = await voices.say(line, as: who)
            guard mine == run else { return }
            checks.append(CheckLine(title: who == .zuzu ? "\(Agent.name)'s voice" : who == .buyer ? "\(BuyerCall.name)'s voice" : "Guide's voice",
                                    ok: spoken.problem == nil,
                                    detail: "\(spoken.voice), first sound after \(Self.secs(spoken.wait))" + (spoken.problem.map { "\n\($0)" } ?? "")))
        }

        var counts: [BuyerTestCase.Outcome: Int] = [:]
        var times: [Double] = []
        var byAI = 0
        for c in BuyerTestCase.all {
            let t = Date()
            let match = await AITasks.shared.hearBuyerPoints(c.said)
            guard mine == run else { return }
            let took = Date().timeIntervalSince(t)
            times.append(took)
            if match.by == "AI" { byAI += 1 }
            let outcome = c.outcome(match)
            counts[outcome, default: 0] += 1
            let want = c.expect.isEmpty ? "none" : c.expect.sorted().joined(separator: " + ")
            let got = match.points.isEmpty ? "none" : match.points.joined(separator: " + ") + (match.sure ? "" : " (not sure)")
            checks.append(CheckLine(title: "\(outcome.rawValue): \(c.said)", ok: outcome == .right ? true : outcome == .wrong ? false : nil,
                                    detail: "should hear \(want), heard \(got), \(Self.secs(took)), by \(match.by)"))
        }

        var worded = 0
        let sample = BuyerCall.points.filter { $0.kind != .pressure }
        for p in sample {
            let t = Date()
            let out = await AITasks.shared.rewordBuyerLine(p.line, after: "I understand. Tell me more about \(p.about).")
            guard mine == run else { return }
            let took = Self.secs(Date().timeIntervalSince(t))
            if out.say != nil { worded += 1 }
            checks.append(CheckLine(title: "Wording: \(p.line)", ok: out.say == nil ? nil : true,
                                    detail: out.say.map { "\($0)\n\(took)" } ?? "written line kept, \(out.why)\n\(took)"))
        }

        let total = BuyerTestCase.all.count
        let average = times.reduce(0, +) / Double(max(1, times.count))
        checks.insert(CheckLine(title: "Result", ok: (counts[.right] ?? 0) * 5 >= total * 4 && (counts[.wrong] ?? 0) <= 1, detail: """
        Right: \(counts[.right] ?? 0) of \(total)
        Heard one of two points: \(counts[.partly] ?? 0)
        Asked again instead of guessing: \(counts[.asked] ?? 0)
        Wrong point: \(counts[.wrong] ?? 0)
        Matched by the AI: \(byAI) of \(total)
        Hearing took \(Self.secs(average)) on average, \(Self.secs(times.max() ?? 0)) at worst
        AI wordings that passed: \(worded) of \(sample.count)
        """), at: 0)
    }

    // MARK: Results to paste into the chat

    var report: String {
        var parts = ["Hyper-Learning buyer test, \(AppVersion.label)"]
        for c in checks { parts.append("[\(c.ok.map { $0 ? "PASS" : "FAIL" } ?? "-")] \(c.title)\n\(c.detail)") }
        for t in turns {
            let who: String
            switch t.who {
            case .zuzu: who = Agent.name
            case .you: who = "You"
            case .buyer: who = BuyerCall.name
            case .app: who = "Result"
            case .guide: who = "Guide"
            }
            var part = "\(who): \(t.text)"
            if !t.note.isEmpty { part += "\n\(t.note)" }
            if let r = t.heardRight { part += "\nYou said he heard it \(r ? "right" : "wrong")." }
            parts.append(part)
        }
        return parts.joined(separator: "\n\n")
    }
}
