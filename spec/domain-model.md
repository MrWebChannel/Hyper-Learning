# Hyper-Learning — Domain Model v0.3 (proposal)

v0.1 (2026-12-10): first draft from the design notes, the v1–v4 mock-ups and the Avalon Airport spec style (copy kept in `spec/domain-model-v0.1.md`).
v0.2 (2026-12-11): plain-language definitions up front; Kole's answers on AI, storage, Scenarios and Scaling; Frameworks added; nodes and edges renamed **cards** and **arrows**; the stored "book reference" graph removed (there are never answer-key graphs); simulation and scenario experiences spelled out.
v0.3 (2026-12-11, **PROPOSED, not decided**): section-specific lens questions written once per PDF section by Claude Haiku through one small Supabase Edge Function, cached on the iPad, offline after that. See "PROPOSED: section questions from Claude Haiku" and Q-18. Everything else in v0.2 stands.

**Decided 2026-12-14 (Q-18):** Kole chose the on-device rewrite. Apple Foundation Models rewrites each of the 17 questions for the page being read, with the same checks (one question, about "you", never a quiz about the text) and a per-page cache. It runs on the Mac (Mac Catalyst) today, because the iPad Simulator can't reach the model. The Haiku Edge Function is not being built.

**Changed 2026-12-14 (Kole's testing, v0.1.17):** full rewrites read the author's "I" as the learner ("your exit interview") and drifted off the lens. Now Kole's question is never reworded: for the questions with a blank, the on-device model only picks a short third-person phrase from the page ("an exit interview with two bosses"), the app drops it into Kole's template, and any I/me/we phrase is refused ("my" becomes "the author's"). Questions without a blank show as written.

**Integrity proposed 2026-12-16 (design only):** sealed submissions, a signed build log, no automation way in, passkey presence, positionality on connections, live recall and instructor context. See [integrity.md](integrity.md); its open questions are Q-I1 to Q-I12.

**Platform decided 2026-12-14:** Mac only for now (run as Mac Catalyst), all AI on device, aimed at M3 and newer Macs for power, storage and responsiveness. A mobile (iPad/iPhone) version comes later and will be quite different. This supersedes "iPad only".
Status: **design only. No code yet.** This file is the single source of truth, as in Avalon.
Diagrams: Miro board, sections "Interaction Map" and "Domain Model" below the v4 FCM screens.

Markers: **[MVP]** first build · **[v2]** / **[later]** modelled now, built later · **(guess)** my assumption, not yet confirmed · **Q-n** open question (list at the end).

## Motto

"We perceive, encode, store, retrieve, but to learn is to link."

## What the words mean (read this first)

**Knowledge graph.** Cards and arrows the learner makes. A **card** is a short idea in the learner's own words ("VP's anger", "team trust"). An **arrow** says one card **raises** or **lowers** another, with a strength (low, medium, high), the PDF page that backs it, and an optional Plutchik feeling. About 10–30 cards per chapter. **The learner always builds their own graph. There are never answer-key graphs.**

**Zu-zu** (Sumerian for "to teach"; renamed from Nova on 2026-12-11, name kept in one constant, `Agent.name`). A character whose whole brain is that graph. Zu-zu answers only by following arrows. The AI only puts Zu-zu's walk into words and voice. So when Zu-zu is wrong, the graph is wrong, and fixing the graph is how the learner learns.

**State machine.** The session rulebook: build, test Zu-zu, find the break, ask ONE question, the learner repairs, reflect. The app moves from step to step by fixed rules, never because the AI decided to. Its main job is **stopping the AI from lecturing**: in each step the AI may do one small, named thing (word Zu-zu's walk, draft one question, find a page), and nothing else.

**Simulation ("What happens if?").** The learner picks a card and presses Play. A pulse travels along the arrows, and each card fills or drains like a meter, one beat at a time, while Zu-zu narrates ("the VP's anger rises, so team trust drains, so…"). Then the PDF is compared: the app shows the page that speaks to the outcome ("p.42 says calm assertion earns respect"). The learner sees where the graph's prediction was wrong, Zu-zu asks one question, the learner adds or fixes an arrow, and runs it again. **Why it teaches:** prediction error (the graph said one thing, the book says another) plus a causal model the learner can see and fix.

**Scenario ("What would you do?").** A story problem set in the PDF's domain. Example, a book on industrial psychology: "You're in an office and the VP is yelling at you. Ask Zu-zu what to do." Zu-zu acts using only the graph, which tests whether the learner's understanding transfers to a new situation and what values it carries. A scenario can lead straight into a simulation of what happens next.

**Framework.** A set of prompts for making sense of a text in light of your own situation. Kole's Empathic Sense Making (five lenses: Dervin, Weick, Russell, Klein, Snowden/Ackoff) is the first, built-in framework. Frameworks help the learner build a graph; scenarios test it. Both can be shared, and neither carries answers.

**Bridge.** An arrow from a card in a book graph to a card in the learner's **self graph** (their values, moral foundations and interests). Socratic questions live on bridges, so understanding a book always means examining what you value.

## Principles

1. **The learner owns the graph.** Nothing enters a graph, the self graph or the Personal Meaning Model unless the learner made it or accepted it.
2. **AI proposes, the learner authorizes.** The AI runs only bounded tasks. Every result that would change the learner's data is a `Proposal` until the learner accepts, edits or rejects it.
3. **App logic decides; the AI never drives.** Every step is a transition in the state machine. The AI fills one slot inside a step; it never picks the next step.
4. **No answer keys.** The app never builds or stores a "correct" graph from the PDF. When a page is needed, the app searches the PDF for passages on the cards in question and shows the page; the learner judges what it means.
5. **Every inference keeps provenance.** Each card, arrow, question, break and proposal points back to a PDF page, a learner utterance, a Zu-zu walk, or an engine rule.
6. **Nothing is overwritten.** Every change is an `Event` in a hash-chained, append-only log, as in Avalon.
7. **On the device.** MVP AI runs only on the phone (Apple Foundation Models). The learner's graphs, self graph, recordings and telemetry never leave the device unless the learner shares something on purpose (Scaling, later). *PROPOSED exception (Q-18): the text of each PDF section is sent once to write that section's lens questions. Answers, graphs and the self graph still never leave.*
8. **Sense-making, not facts.** No fact-based multiple choice. Every book graph is joined to the self graph by bridges.
9. **One action per screen, audio and visuals first.**

## Hierarchy

Library → **Book** (a PDF, shown as a record or book cover) → **Graph** (that book's cards and arrows; shown as an island rising from the turntable) → **Card** and **Arrow** → **Bridge** (arrow to a self card) → **Question**.

Alongside: one **SelfGraph** per learner; **Frameworks** (how to make sense) and **Scenarios** (how to test) as shareable content; one **Journey** per book through the six S's.

## Rooms and the six S's

| Room | Holds | Serves |
|---|---|---|
| Library **[MVP]** | Book covers, turntable, PDF import | Sense-Making |
| Graphs **[MVP]** | One graph at a time, or linked graphs; Zu-zu; Play (simulation) | Sense-Making, Simulations, Scenarios |
| Self matrix **[MVP: values] [v2: full]** | Values, foundations, interests, beliefs, Plutchik tags | Sense-Making (bridges) |
| Media room **[later]** | Canned intro and how-to videos, scripts, teleprompter, learner takes, shared videos and comments | Scripting, Stand & Deliver, Scaling |

| S | The learner… | Main objects | Scope |
|---|---|---|---|
| 1. Sense-Making | Imports a PDF, works through a framework's prompts (the five lenses first), builds the graph, bridges it to the self, tests Zu-zu | Book, Framework, Graph, Bridge, ZuzuWalk, Break | **[MVP]** |
| 2. Scripting | Turns a path through the graph into a paragraph, essay or bullets, then into a script with prompts | Path, Script, Prompt | [v2] |
| 3. Scenarios | "What would you do?": puts Zu-zu in a story problem and judges how it acts | Scenario, ScenarioRun | [v2] (Q-14: MVP?) |
| 4. Simulations | "What happens if?": presses Play on a card, watches the pulse, compares with the PDF, repairs | SimulationRun | **[MVP]** |
| 5. Stand & Deliver | Records video answers to the script's prompts on a teleprompter | Take | [v2] |
| 6. Scaling | Shares and comments on videos; shares frameworks and scenarios others can use to build and test their own graphs | SharedItem, Comment | [later] |

## Storage: SwiftData and YAML, each for its own job

Decided 2026-12-11: both, for different parts of the app.

| Data | Where | Why |
|---|---|---|
| The learner's live, private state: books, graphs (cards, arrows, bridges), self graph, events, review schedules, sessions, runs | **SwiftData** | Private, changes constantly, queried by the app, never leaves the device by default |
| Authored, shareable content: frameworks, scenarios, and later shared script prompt sequences | **YAML files** | Readable, diffable, signed and shared like Avalon's hub files; easy to author outside the app |
| The PDF itself and its page text index | Files in the app container | Large and read-only |

**Is SwiftData robust enough for these graphs?** Yes, at this size, if it is used flat. A graph is about 10–30 cards per chapter, so a few hundred cards and arrows per book and a few thousand across a library. That is small for SQLite, which SwiftData sits on. The rules that keep it robust:
- **Flat records.** `Card` and `Arrow` are separate records; an arrow stores `fromCardId` and `toCardId` as plain ids, not SwiftData relationships. That avoids SwiftData's weak spots (cascades and deep relationship graphs) and makes export simple.
- **Walk in memory.** When a session opens, the app loads one book's cards and arrows into plain Swift structs. Zu-zu's walks and the simulation run there, in microseconds, and never touch the store mid-run.
- **Writes are events.** Each change appends an `Event` and updates the record in the same save.
- **Fallback:** if SwiftData's migrations or performance fight us, the same flat tables move to GRDB (SQLite) without changing the model.

## Package layout (guess, mirrors AvalonKit)

`HyperKit` Swift package, iOS 26+ (for Apple Foundation Models (guess on the version)); app target `HyperLearning`.

| Module | Holds |
|---|---|
| `Model` | Every type in this file as plain structs; sample data; no I/O |
| `Store` | SwiftData records (flat), load and save, the event log |
| `Content` | YAML frameworks and scenarios (Yams), signing and import |
| `Engine` | The session rulebook, Zu-zu's walker, the break finder, the simulation runner, the gap detector, the crystallizer, review scheduling, calibration |
| `AITasks` | The bounded on-device AI calls; each returns words or a `Proposal`, never a state change |
| `PDF` | PDFKit import, page text, passage search |

## Core types

Swift-flavored pseudocode. Model types are plain `Codable, Identifiable, Hashable` structs; ids are strings (`book.rivers`, `card.rivers.algae`, `arrow.rivers.0042`).

### Provenance

```swift
enum Source {
    case page(PageAnchor)                  // a PDF passage
    case utterance(UtteranceRef)           // something the learner said or typed
    case novaWalk(id: String, beat: Int)   // found while Zu-zu walked the graph
    case rule(engine: String, rule: String)
    case aiTask(AITaskKind, proposalId: String)   // proposed by AI, then accepted
    case learner                           // made by hand
}

struct PageAnchor { var bookId: String; var page: Int; var quote: String }   // quote under 200 characters
struct UtteranceRef { var id: String; var mode: InputMode /* voice, text */; var transcript: String; var at: Date }

struct Provenance {
    var sources: [Source]                  // never empty (I-1)
    var createdBy: Actor                   // learner, nova, engine, ai
    var authorizedBy: Actor?               // always .learner when createdBy is .ai
    var at: Date
}
```

### Library and PDF

```swift
struct Book {                                                 // [MVP]
    var id: String; var title: String; var author: String?
    var fileName: String; var pageCount: Int
    var cover: CoverStyle                  // record sleeve or book cover
    var chapters: [Chapter]                // from the PDF outline, or one chapter for the whole book
    var state: BookState
    var emotionTags: [EmotionTag]          // per book or global is Q-4
}
struct Chapter { var id: String; var title: String; var pages: ClosedRange<Int> }

/// Searchable page text. Not a graph, not an answer key: it only finds passages.   [MVP]
struct PageIndex {
    var bookId: String
    var passages: [Passage]                // paragraph-sized chunks with their page
    func search(cards: [Card]) -> [Passage]   // passages that mention these ideas (on-device embeddings or keywords) (guess)
}
struct Passage { var id: String; var page: Int; var text: String }
```

### Frameworks (how to make sense) — YAML, shareable

```swift
struct Framework {                                            // [MVP: the five lenses, built in] [later: shared]
    var id: String                         // "fw.empathic-sense-making"
    var title: String
    var author: String                     // "built-in", or the learner who shared it
    var version: Int
    var steps: [FrameworkStep]             // the prompts, in order
    var signature: String?                 // like Avalon hub files
}
struct FrameworkStep {
    var id: String
    var title: String                      // "Probe the situation (Dervin)"
    var prompts: [String]                  // open prompts that help the learner write cards and arrows
    var test: ConsistencyTest?             // which consistency test the step leans on
}
enum ConsistencyTest { case claimToClaim, claimToAction, claimToIdentity, standardToStandard, systemToSystem }
```

The built-in framework is Kole's **Empathic Sense Making** (2026-12-11, from Kole's slide, saved as `spec/empathic-sense-making.png`). Its questions are about **the learner's own situation and feelings**, read in light of the PDF: not text comprehension. Five lenses, in this order, with Kole's questions verbatim (typos fixed only):

| # | Lens | Thinker | Lens map | Questions |
|---|---|---|---|---|
| 1 | Probe Situation | Brenda Dervin | Internal · Individual: *Situation* | How do you feel about the (situation): job, environment, project? · Is there feedback you use to understand what is going on? (What's working and what's not working.) · Are there any gaps / missing pieces in your approach that might affect how you feel about the working or progress in this situation? · What is your motivation for doing the work? |
| 2 | Map Activity with Players | Karl Weick | Internal · Collective: *Activity (social)* | How would you describe or label the group you are in? · How do you/team decide what to focus on? · How do you/team decide what to ignore? · What are the steps of collaboration? |
| 3 | Clarify Data Points | Daniel Russell | External · Collective: *Data - Meaning* | Are there any representations or examples of successful work or task completion? · Are there any signposts / systems / behaviors (encodons) that lead you in the right direction - wrong direction? · How do you/team know and understand progress? |
| 4 | Brain Tool | Gary Klein | External · Individual: *Mental model* | *If you were to break down your typical day, or on this related project:* What stages or frames do you go through? · Can you name / label these stages? · If you were to reframe it, what would you call it, similar to anything else? |
| 5 | Understand the System | David Snowden, Russ Ackoff | Centre: *Understanding about* | Can you describe some cause and effects in your current situation? · Can you (synthesize) what are the bigger systems outside your work/project focus? · What are the possible cause and effects outside poking in? |

The **lens map** is a 2×2: Internal ↔ External across, Individual (bottom) ↔ Collective (top), Snowden in the centre. The app shows it beside the questions, and tapping a name picks that lens.

**Questions pull from the PDF (slots).** Some questions have a slot, written in the template as `{}`: "How do you feel about the (situation)" becomes "How do you feel about {}?". While the learner reads, the on-device model fills the slot with a short phrase from the current page in the text's own words (the situation, the group or players, a signpost, an activity with stages, an outside system). For the 5-E paper that might be "being caught between two bosses with competing goals". Rules: Kole's wording around the slot stays; the app shows the page the phrase came from; the phrase must be grounded (most of its words appear on the page) or it is dropped; if the model is off or unsure, the verbatim question is shown. A slot is only a phrase pulled from the text, never an answer (I-7). AI task: `fillSlot`.

**Voice.** The learner can answer by voice: a hold-to-talk mic on card, note, answer, reflection and Ask Zu-zu fields uses Apple's on-device speech recognizer (never a server, I-9), and the transcript stays editable before Add.

### PROPOSED: section questions from Claude Haiku (v0.3, Kole deciding, Q-18)

**Why.** Apple's on-device model does not run reliably in the iPad Simulator, and real-device testing waits on Kole's LLC developer account. Even when it runs, the on-device model can only fill a short slot. This proposal lets the app ask Kole's 17 questions in words that fit the section the learner is reading, without any live AI while they work.

**The loop (once per section, when a book is added):**

1. **Split.** On import the app splits the PDF into sections: the PDF outline's chapters, else runs of about 8 pages that break at headings (guess, Q-19).
2. **Send once.** For each section the app sends the section's text, its page numbers and the framework id and version to one Supabase Edge Function, `tailor-questions`. Nothing else is sent: no answers, cards, arrows, self graph, voice or learner name.
3. **Rewrite.** The function holds the Anthropic API key (the app never does) and calls Claude Haiku with Kole's 17 questions as verbatim templates. Haiku rewrites each question so it is specific to that section while keeping the lens's intent and keeping the question about **the learner's own experience** ("you", "your work"), never about testing what the text says. For each question it returns the rewritten text and a short quote from the section that it drew on, with the page.
4. **Check.** The app checks every result before keeping it (rules below). A result that fails is replaced by Kole's verbatim question.
5. **Cache.** The app stores the 17 questions per section in SwiftData. From then on the book works offline: no further network call for that section, ever, unless the framework or prompt version changes.

**Checks the app runs on each rewritten question (deterministic, app-side):**
- It is one sentence ending in a question mark, under 30 words.
- It speaks to the learner ("you" or "your" appears) and asks about their experience, situation, group, signposts, stages or systems, matching its lens.
- It contains no claim or answer: no "the author argues", no "according to the text", no options to pick from (I-7).
- Its quote really appears on the cited page of the section (grounding check, as for slots).
- If any check fails, or the call fails, times out or is offline: the verbatim question is shown, and the app may still fill the slot on the device where Apple Intelligence is available.

**Where each question shown can come from** (the app shows which, in small print):

| Source | When | Network |
|---|---|---|
| `verbatim` | Always available; the fallback | none |
| `slotFilled` | Apple Intelligence on: the on-device model fills `{}` from the current page | none |
| `tailored` (PROPOSED) | The section's Haiku rewrite passed the checks | once per section, at import |

**The Edge Function (sketch):** one function, `tailor-questions`; called with an anonymous Supabase session (guess, Q-20); refuses more than N sections per device per day and caps section length (about 6,000 words (guess)); keeps no copy of the text and logs only counts and timings; returns JSON only. Changing the model, the prompt or the 17 templates bumps `promptVersion`, which makes the app re-ask on next open.

**Apple on-device stays the future path.** When devices are available and Apple's model is good enough at this rewrite, the same task can move on-device behind the same checks and cache, and the function can be switched off.

```swift
/// PROPOSED. A part of a book that gets its own tailored questions.
struct Section {
    var id: String; var bookId: String
    var title: String?                     // the chapter title, when the PDF has an outline
    var pages: ClosedRange<Int>
    var tailoring: TailoringState          // notRequested, pending, done, failed(reason), offlineFallback
}

/// PROPOSED. Kole's 17 questions rewritten for one section. Cached in SwiftData; never edited.
struct TailoredQuestionSet {
    var sectionId: String
    var frameworkId: String; var frameworkVersion: Int
    var promptVersion: Int                 // bumps when the model, prompt or templates change
    var model: String                      // e.g. "claude-haiku-5-5", as returned by the function
    var questions: [TailoredQuestion]      // 17, in Kole's order
    var createdAt: Date
}

struct TailoredQuestion {
    var templateId: String                 // which of Kole's 17 (e.g. "dervin.1")
    var lensId: String                     // dervin, weick, russell, klein, snowden
    var text: String                       // the rewritten question
    var quote: PageAnchor                  // what in the section it drew on
    var passedChecks: Bool                 // false: the verbatim question is shown instead
}

enum QuestionSource { case verbatim, slotFilled, tailored }
```

Event types added: `section_tailoring_requested`, `section_tailored`, `section_tailoring_failed`. Each records the section, the counts and the `promptVersion`, never the text.

```yaml
# frameworks/empathic-sense-making.yaml (sketch)
id: fw.empathic-sense-making
title: Empathic Sense Making
author: Kole
version: 1
steps:
  - id: dervin
    number: 1
    title: Probe Situation
    thinker: Brenda Dervin
    map: { across: internal, up: individual, label: Situation }
    prompts:
      - text: "How do you feel about the (situation): job, environment, project?"
        template: "How do you feel about {}?"
        slot: situation
      - text: "What is your motivation for doing the work?"
```

### Graph: cards and arrows

```swift
struct Graph {                                                // [MVP] one per book
    var id: String; var bookId: String
    var version: Int                       // bumps on every accepted change
}

struct Card {                                                 // [MVP] stored flat
    var id: String; var graphId: String
    var chapterId: String?                 // about 10-30 cards per chapter
    var text: String                       // 1-6 words, the learner's own
    var note: String?                      // the learner's self-explanation
    var frameworkStepId: String?           // which prompt it came from
    var provenance: Provenance
}

struct Arrow {                                                // [MVP] stored flat
    var id: String; var graphId: String
    var fromCardId: String; var toCardId: String              // plain ids, not relationships
    var effect: Effect                     // raises or lowers
    var strength: Strength                 // low, medium, high
    var page: PageAnchor?                  // the page that backs it
    var feeling: EmotionTag?               // optional Plutchik feeling
    var state: ArrowState                  // fluid, crystal, retired
    var crystal: CrystalEvidence
    var provenance: Provenance
}
enum Effect { case raises, lowers }
enum Strength { case low, medium, high }   // 0.3, 0.6, 0.9 in the simulation (guess)

struct EmotionTag { var emotion: Plutchik; var intensity: Intensity }
enum Plutchik { case joy, trust, fear, surprise, sadness, disgust, anger, anticipation }
enum Intensity { case mild, basic, intense }   // the wheel's three rings: 0.33, 0.66, 1.0 (guess)
```

v0.1 also had "is a", "part of" and "example of" links. v0.2 keeps only raises and lowers, so every arrow means something Zu-zu and the simulation can use (Q-15 if the others are missed).

**Two weights, one gap.** Each arrow carries how strong the evidence says it is (strength) and how strongly it is felt (the Plutchik intensity). A big difference between the two is a Socratic trigger: "This feels huge to you, but how strong is the evidence?" (Gap detector.)

**Fluid and crystal.** A new arrow is **fluid**: a hunch, drawn dashed and glowing, used only when the learner plays in fluid mode. An arrow becomes **crystal** (solid double line, used in both modes) once it has a backing page, two successful spaced recalls and has survived a Zu-zu test the learner kept (board rule).

```swift
enum ArrowState { case fluid, crystal, retired }
struct CrystalEvidence {
    var page: PageAnchor?; var recalls: [Date]; var survivedZu-zu: Bool
    var isEarned: Bool { page != nil && recalls.count >= 2 && survivedZu-zu }
}
```

### Self graph and bridges

```swift
struct SelfCard {                                             // [MVP: values] [v2: the rest]
    var id: String
    var kind: SelfKind
    var text: String
    var importance: Double                 // 0...1, learner-set
    var feelings: [EmotionTag]
    var provenance: Provenance
}
enum SelfKind {
    case value(SchwartzValue)              // [MVP]
    case foundation(MoralFoundation)       // [v2] care, fairness, loyalty, authority, sanctity, liberty
    case interest(RIASEC)                  // [v2]
    case belief, identity, standard, episode, tension   // [v2] Personal Meaning Graph kinds
}

/// Joins a book card to a self card. Questions live here.
struct Bridge {                                               // [MVP]
    var id: String; var cardId: String; var selfCardId: String
    var stance: Stance                     // aligns, conflicts, complicates, unsure
    var feeling: EmotionTag?
    var state: ArrowState
    var provenance: Provenance
}

/// The current self-model above the self graph. Only the learner changes it.   [v2]
struct PersonalMeaningModel {
    var identityNarratives: [String]; var governingValues: [String]; var operatingBeliefs: [String]
    var decisionRules: [String]; var recurringTensions: [String]; var unresolvedQuestions: [String]
}
```

### Zu-zu

```swift
/// Zu-zu's brain is the graph. These are the only rules it has.  [MVP]
struct Zuzu { var graphIds: [String]; var voice: VoiceSettings }

/// One time Zu-zu answers something by walking arrows.
struct ZuzuWalk {
    var id: String
    var ask: UtteranceRef                  // the learner's question, or a scenario's prompt
    var startCardId: String                // the card the ask maps to (learner confirms if unsure)
    var beats: [Beat]                      // the arrows Zu-zu followed, in order
    var spoken: String                     // the AI's wording of the beats; adds no ideas (I-3)
    var outcome: WalkOutcome               // answered, hitBreak, noStartCard
}
struct Beat { var arrowId: String; var from: String; var to: String; var effect: Effect }
```

How Zu-zu answers: the ask is matched to a card (the AI may suggest which; the learner taps to confirm). The engine follows arrows out of that card, strongest first, up to 4 beats (guess). The AI turns the beats into one or two spoken sentences and may not add any idea that is not a card on the walk.

### Breaks (where the graph fails)

```swift
/// Where Zu-zu or a simulation got stuck or contradicted the book.  [MVP]
struct Break {
    var id: String
    var kind: BreakKind
    var cardIds: [String]                  // the cards involved
    var page: PageAnchor?                  // a page that speaks to it, found by PageIndex.search
    var question: String                   // ONE question, from a template or drafted by the AI
    var resolution: BreakResolution        // open, repaired, dismissed(reason)
}
enum BreakKind {
    case deadEnd          // the walk stopped: no arrow out of a card that should lead somewhere
    case bookDisagrees    // the learner judged that the page contradicts the walk or run
    case feelingGap       // strength and feeling far apart on one arrow
    case bridgeMissing    // the walk crossed a value-laden card with no bridge (guess)
}
```

Who decides the book disagrees: **the learner**, after reading the page the app found. The app never asserts what the book "really says".

### Simulation ("What happens if?") **[MVP]**

```swift
struct SimulationRun {
    var id: String; var graphIds: [String]
    var startCardId: String                // the card the learner pressed Play on
    var push: Effect                       // raise it or lower it
    var mode: SimMode                      // fluid (all arrows) or crystal (crystal arrows only)
    var prediction: [String: Effect]?      // optional: what the learner expects to rise or drain, before Play
    var beats: [[String: Double]]          // every card's meter at each beat; up to 10 beats
    var narration: [String]                // Zu-zu's line per beat (AI wording of the numbers)
    var ending: SimEnding                  // settles, swings, runsAway
    var pageCheck: PageCheck?              // the page shown after the run and the learner's verdict
}
enum SimEnding { case settles(beat: Int), swings(period: Int), runsAway(cardIds: [String]) }
struct PageCheck { var page: PageAnchor; var verdict: Verdict /* agrees, disagrees, notCovered */ }
```

**What the learner experiences:** pick a card ("VP yells"), choose raise, optionally guess which cards will rise or drain, press Play. Beat by beat a pulse runs along the arrows and each card's meter fills or drains; Zu-zu narrates each beat. The run ends one of three ways, shown in words: it **settles** (things calm down), it **swings** (back and forth, a loop), or it **runs away** (something maxes out). The app then shows the page that best matches the outcome cards; the learner says whether the book agrees. A disagreement becomes a Break, Zu-zu asks one question, the learner fixes an arrow and plays again.

**Under the hood:** a fuzzy cognitive map. Each beat, every card's meter becomes `squash(own + Σ incoming meter × arrow weight)`, where an arrow's weight is its strength value, negative for "lowers"; the start card stays pushed. Settles = nothing moved more than 0.01; swings = a pattern repeats; runs away = a card stays pinned at full or empty for 3 beats (guess). Feelings do not change the run; they feed the gap detector (Q-11).

### Scenario ("What would you do?") — YAML, shareable **[v2]**

```swift
struct Scenario {
    var id: String                         // "sc.yelling-vp"
    var title: String
    var domain: String                     // "industrial psychology"
    var story: String                      // 2-4 sentences, spoken
    var ask: String                        // "Ask Zu-zu what to do."
    var forFrameworks: [String]            // frameworks whose graphs it is meant to test (optional)
    var author: String; var version: Int; var signature: String?
    // No answers, no expected graph, no correct move (I-7).
}

struct ScenarioRun {
    var id: String; var scenarioId: String; var graphIds: [String]
    var walk: String                       // ZuzuWalk id: what Zu-zu would do, using only the graph
    var learnerJudgment: Judgment          // wouldDo, wouldNot, unsure
    var valuesTouched: [String]            // bridges or self cards the walk crossed
    var reflection: UtteranceRef?          // "why would or wouldn't you?"
    var followOnRunId: String?             // "what happens next?": a SimulationRun from Zu-zu's move
}
```

**What the learner experiences:** Zu-zu hears the story and answers from the graph ("I'd stay calm and ask what outcome the VP needs, because calm raises respect"). If Zu-zu has no card for the situation, it says so: that is a dead end and a sign the graph doesn't transfer yet. The learner says whether they would do it and why (the values check), then can press "What happens next?" to run a simulation from Zu-zu's move.

```yaml
# scenarios/yelling-vp.yaml (sketch)
id: sc.yelling-vp
title: The yelling VP
domain: industrial psychology
story: "You're presenting results. The VP cuts you off and starts yelling that the numbers are wrong."
ask: "Ask Zu-zu what to do."
forFrameworks: [fw.empathic-sense-making]
```

### Scripting and Stand & Deliver **[v2]**

```swift
struct Path { var id: String; var cardIds: [String]; var arrowIds: [String] }
struct Script {
    var id: String; var pathId: String
    var format: ScriptFormat               // paragraph, essay, bullets
    var body: String                       // AI draft is a Proposal; learner edits are canonical
    var authorship: Authorship             // given (follow a provided script) or own
    var prompts: [Prompt]
}
struct Prompt { var id: String; var order: Int; var text: String }
struct Take { var id: String; var promptId: String; var fileName: String; var duration: TimeInterval; var keep: Bool }   // learner video only
```

Shared script prompt sequences travel as YAML, like frameworks (later).

### Scaling **[later]**

```swift
struct SharedItem {
    var id: String
    var kind: SharedKind                   // video (a Take), framework, scenario, promptSequence
    var owner: String; var visibility: Visibility
    var comments: [Comment]
}
struct Comment { var id: String; var author: String; var text: String; var at: Date }
```

Sharing needs a server. The likely shape is one small Supabase project used as a plain transport, like Avalon's Jet-Stream (guess). Frameworks and scenarios are signed YAML; videos are linked, not copied. Whether a "mixtape" pairs frameworks with scenarios is Q-16.

### Review, calibration, sessions

```swift
struct ReviewItem { var id: String; var arrowId: String; var dueAt: Date; var interval: TimeInterval; var history: [ReviewResult] }   // re-teach Zu-zu one arrow just before it's forgotten
struct Calibration { var sessionId: String; var before: Int /* 1-5 */; var after: Int?; var walksWithoutBreak: Double }
struct Session { var id: String; var bookId: String; var frameworkId: String; var step: SessionStep; var startedAt: Date }
struct Journey { var bookId: String; var stages: [SixS: StageProgress] }
```

### Proposals (what the AI is allowed to produce)

```swift
struct Proposal {                                             // [MVP]
    var id: String; var task: AITaskKind
    var change: ProposedChange             // addCard, addArrow, addBridge, reword, script
    var rationale: String                  // one line
    var sources: [Source]
    var state: ProposalState               // pending, accepted, edited, rejected, expired
}

enum AITaskKind {
    case suggestCards        // from a passage the learner is reading: candidate cards to accept or not
    case matchAskToCard      // which card a spoken question is about
    case wordWalk            // turn beats into Zu-zu's spoken sentences (no new ideas)
    case draftQuestion       // ONE open question for a break
    case findPage            // rank passages for a set of cards
    case fillSlot            // a short phrase from the current page for a lens question's slot
    case tailorQuestions     // PROPOSED: Kole's 17 questions rewritten per section by Claude Haiku via the Edge Function, once, at import
    case draftScript         // [v2]
}
```

### Event log

As in Avalon: immutable, hash-chained, `verify()` returns the first broken event. Stored in SwiftData. Event types: `book_imported`, `card_added`, `card_edited`, `arrow_added`, `arrow_changed`, `arrow_crystallized`, `arrow_retired`, `bridge_added`, `self_card_added`, `feeling_tagged`, `proposal_made`, `proposal_decided`, `nova_walked`, `break_found`, `break_repaired`, `simulation_run`, `page_checked`, `question_asked`, `question_answered`, `review_done`, `confidence_recorded`, `session_started`, `session_ended`, `framework_imported`, `scenario_run` [v2], `take_recorded` [v2], `item_shared` [later].

## The session rulebook (state machine) **[MVP]**

```
build → testZu-zu → findBreak → ask → repair → testZu-zu … → reflect → (new session) build
                       ├── page disagrees → back to build, at the lens prompt the learner was on
                       └── no break → build
Reflect button (build, repair, page check) → reflect;  60 s idle → "Ready to reflect?" pop-up, once
```

Built in v0.1.15 as `Engine/Rulebook.swift`: `Rulebook.next(step, on: trigger)` is the only place a step can change, and `Rulebook.allows(job, in: step)` is the only gate for an AI call. Decided by Kole on 2026-12-14: the break order, "page disagrees" stepping back instead of asking, the Reflect button plus the 60 s idle offer, asking at once (Q-10), and resuming where the learner left off.

| Step | The learner | The app | The AI may only | Next |
|---|---|---|---|---|
| `build` | Works through a framework prompt; reads; makes cards and arrows; sets strength, page, feeling; adds a bridge. Gives a 1–5 confidence first. | Shows one prompt at a time; shows AI card suggestions as Proposals | `suggestCards` from the passage on screen | "Ready to test" with ≥ 3 cards and ≥ 2 arrows → `testZu-zu` |
| `testZu-zu` | Asks Zu-zu a question, presses Play on a card, or (v2) gives Zu-zu a scenario | Walks or runs the graph; shows the beats | `matchAskToCard`, `wordWalk` | Always → `findBreak` |
| `findBreak` | Reads the page the app found; says agrees, disagrees or not covered | Looks for a dead end, a feeling gap, a missing bridge [after the self matrix]; keyword page search, no AI today | `findPage` | "Disagrees" → back to `build` at the lens prompt the learner was on, page open, no question; another break → `ask`; none → `build` |
| `ask` | Answers ONE question by voice, or says "I don't know yet" | Picks the single most important break (dead end, then disagreement, then feeling gap, then missing bridge: decided) and the lens that fits it | `draftQuestion` through that lens (one sentence, must end in a question mark, no facts from outside the graph and page) | Answered → `repair`; "I don't know yet" → `reflect` (kept as an open question); "It ends there" (dead end) → `build` |
| `repair` | Adds, removes or changes an arrow or card, or takes a page hint | Hint = the page, never the missing arrow | nothing | Saved → `testZu-zu`; skipped → `reflect` |
| `reflect` | Pauses 10 s; optional voice reflection on own life; confidence again | Shows before vs after confidence, tests and tests without a break; schedules reviews [later] | nothing | Done → the session ends; a new one starts at `build` |

**Lens per break** (the question is asked through Kole's lens; the AI only words it): dead end → #2 Map Activity with Players (Weick); feeling gap → #1 Probe Situation (Dervin); missing bridge → #4 Brain Tool (Klein); page disagrees → no question, step back. Lens questions on the paper side get their page hook only in `build`; in other steps they show as written.

Rules the machine enforces:
- The AI is never asked for explanations, summaries or corrections, so it cannot lecture. Its output is checked: a `wordWalk` that names an idea that is not a card on the walk is thrown away and replaced by a plain template ("A raises B, so C drops").
- Only one question is on screen at a time.
- No step advances on an AI result alone; a Proposal waits until the learner decides.
- Leaving mid-session saves the step, the lens prompt, the open question and any page check (`SessionRecord`); the next visit resumes there (decided). A run that was cut off resumes at `build`.
- The session ends only when the learner finishes Reflect. After 60 s with no input in `build` or `repair`, once Zu-zu has been tested, the app offers Reflect once (decided).
- Testing is refused during `ask` ("answer my one question first") and `reflect`.

## Other lifecycles

- **Book:** `imported → indexed → (PROPOSED: tailoring → tailored) → building → tested`. Tailoring runs in the background; the learner can start building at once with verbatim questions, and a section switches to its tailored questions when they arrive. `tested`: Zu-zu has been tested at least once with no open breaks. Indexing fails on a scanned PDF → `building` without page search (Q-12).
- **Arrow:** `fluid → crystal` when earned; `crystal → fluid` after a failed recall or a break on it; any → `retired` when the learner removes it (kept in the log).
- **Proposal:** `pending → accepted | edited | rejected | expired` (expires when the session ends undecided (guess)).
- **Break:** `open → repaired | dismissed` (dismiss asks why: "the book is wrong here" or "not relevant").
- **Simulation:** `set up → playing → settles | swings | runsAway → pageChecked`.
- **Scenario run [v2]:** `story → novaActs → learnerJudges → (whatHappensNext) → reflected`.

## Invariants

- **I-1 Provenance:** every Card, Arrow, Bridge, SelfCard, Break and Proposal has at least one source.
- **I-2 Authority:** anything the AI proposed is in the learner's data only if `authorizedBy == .learner`.
- **I-3 Zu-zu's brain:** every beat of a walk or run is a live arrow of the played graphs; Zu-zu's spoken words add no idea that is not a card on the walk.
- **I-4 No answer keys:** the app stores no graph derived from the PDF; PDF text is used only to find and show pages.
- **I-5 Arrows:** no arrow from a card to itself; at most one live arrow per ordered pair of cards; both cards exist.
- **I-6 Values present:** a book can't reach `tested` without at least one bridge.
- **I-7 No answers in content:** frameworks and scenarios hold prompts and stories only; no correct graph, move or choice.
- **I-8 Append-only:** events are never edited or deleted; `verify()` returns nil.
- **I-9 On the device:** nothing leaves the phone in the MVP; later, only what the learner explicitly shares. *PROPOSED exception (Q-18): each PDF section's text, once, to the `tailor-questions` function. Never answers, cards, arrows, the self graph or voice.*
- **I-11 Kole's questions win (PROPOSED):** a tailored question keeps its template's lens and asks about the learner's own experience; when it fails a check, the verbatim question is shown. Kole's 17 templates are the only source of question intent.
- **I-10 One question at a time.**
- **I-12 to I-15:** integrity invariants (sealed is final, no automated writes, positionality is the learner's, evidence not verdicts). See [integrity.md](integrity.md).

## MVP slice

One book; the Empathic Sense Making framework (Kole's five lenses, with PDF slots); voice answers; cards and arrows with strength, page and feeling; fluid and crystal; a values-only self matrix with bridges; Zu-zu walks and speaks; Play (simulation) with the page check; breaks and one question; before and after confidence; fixed-interval reviews; the event log. On-device AI only. Not in the MVP: scenarios (Q-14), linked graphs, the full self graph, scripts, takes, Media room, sharing.

## Guesses to confirm

1. Strength 0.3 / 0.6 / 0.9; feeling rings 0.33 / 0.66 / 1.0; a gap of 0.4 or more is a break.
2. Zu-zu walks up to 4 beats, strongest arrow first; a simulation plays up to 10 beats.
3. Break order: dead end, disagreement, feeling gap, missing bridge (decided 2026-12-14).
4. Page search uses on-device embeddings, with keywords as the fallback.
5. Undecided proposals expire at session end. (An interrupted session resumes where it stopped: decided 2026-12-14.)
6. Sharing (later) runs on one small Supabase project as a plain transport.

## Decided (2026-12-11)

- **AI:** on-device only for the MVP (Apple Foundation Models). Later, at most one capped, low-token Supabase function as an optional cloud path. No AWS. *(The Haiku question loop above would be that one function, used for the MVP. PROPOSED, Q-18.)*
- **Storage:** SwiftData (flat) for the learner's private, live state; YAML for authored, shareable frameworks and scenarios; GRDB as the fallback.
- **Scenarios** put Zu-zu and the learner in a problem space from the book's domain; they test graphs built with frameworks.
- **Frameworks** are prompt sets for making sense; the five lenses are the first.
- **Scaling** is sharing and commenting on videos, and sharing frameworks and scenarios.

## Open questions

- **Q-4** Emotion tags per book or global?
- **Q-5** Do learners see lens and test labels?
- **Q-6** Real 3D graph or flat?
- **Q-7** How do bridges and self arrows become crystal, with no page to cite?
- **Q-8** Schwartz 10 values or the refined 19?
- **Q-9** What is the "Geyser style matrix brand"?
- **Q-10 (decided 2026-12-14)** Zu-zu asks the drafted question straight away; no approval step.
- **Q-11** Should feelings ever change a simulation (a "felt" mode)?
- **Q-12** If a PDF is scanned and has no text, does the app still work, without page search?
- **Q-13** Does Zu-zu also host the v2 Sensemaking flow, or is there a separate guide?
- **Q-14** Should one scenario be in the MVP, since it's the clearest transfer test?
- **Q-15** Are "is a", "part of" and "example of" links missed, now that arrows only raise or lower?
- **Q-16** Is there a "mixtape": a shared set pairing frameworks with scenarios?
- **Q-17** One graph per book with cards grouped by chapter (my guess), or one graph per chapter?
- **Q-18 (PROPOSED, Kole deciding)** Use the Claude Haiku question loop in the MVP: each PDF section's text sent once to one Supabase Edge Function, questions cached on the iPad, offline after? It unblocks testing in the Simulator now, at the cost of book text leaving the device once.
- **Q-19** How big is a section when the PDF has no outline: about 8 pages, or break only at headings?
- **Q-20** How does the app call the function safely without accounts: an anonymous Supabase session, Apple App Attest once the developer account exists, or both?
- **Q-I1 to Q-I12** Integrity (paste limit, how often Zu-zu asks, recall, encryption, accessibility, FERPA, instructor keys, gestures, phone companion, location agreement): see [integrity.md](integrity.md#open-questions-for-kole).
