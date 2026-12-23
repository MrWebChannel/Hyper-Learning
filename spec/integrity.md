# Integrity: making faked learning cost more than real learning

Status: **design only, no code.** Proposed 2026-12-16 from Kole's discussion of a news story about an AI agent that completed a whole associate's degree for its user, and even helped him dodge the one-on-one instructor meetings that were meant to catch cheating.
Part of the spec: [domain-model.md](domain-model.md) is the source of truth for the types this section uses (graph, event log, Zu-zu, Mirror, Office, Studio).

Words: a **thought** is a node in the learner's graph and a **connection** is an arrow between two thoughts (Kole's vocabulary from 2026-12-15; older sections of the domain model still say "card" and "arrow").

## The problem in one line

Those courses graded what was handed in, and an agent can produce any hand-in. Hyper-Learning should grade **how understanding was built and whether it belongs to a person**, and make the hand-in something an agent can't make or alter.

## The honest limit

None of this makes cheating impossible. A person can still sit at the keyboard and type what an agent tells them. The goal is that faking costs more effort than learning, and that when someone fakes it, the instructor has a fast, specific way to find out. Every measure below either **raises the cost of faking** or **gives the instructor a sharper question to ask**. No single one is proof, and the app never accuses anyone: it shows evidence to the instructor, who decides.

## Seven measures

### 1. Sealed submission (Kole)

While learning, the graph stays fully editable: repairing it is how you learn. **Only the handed-in copy is locked.**

- At submit, the app builds one package per course section (`.hlsub`, proposed in the course-editions work): the graph, the self-graph bridges it uses, the build log (measure 2), the positionality answers (measure 4), video links and transcripts (measure 6).
- The package is **signed** with a key that lives on that computer (the Mac's Secure Enclave now, the Windows TPM later) and **encrypted** to the instructor's public key. Only the instructor's copy of the app can open it.
- If one byte changes, the signature breaks and the instructor's app says so. There is no "open, edit, re-save" path for learners: the app has no editor for a sealed package, and the learner can't decrypt their own hand-in.
- The seal proves the package wasn't changed after it left the app. It does not prove who did the thinking; measures 2 to 7 do that work.

### 2. Signed build log (process evidence)

The domain model already keeps every change as an append-only, hash-chained event. For integrity, that log becomes the main evidence:

- Every thought and connection added, changed or retired, with the time, the lens prompt it answered and the PDF page it cites.
- Human building looks messy: pauses, reading time on the page, dead ends, repairs after Zu-zu finds a break, connections that go from fluid to crystal over days. An agent pasting a finished graph looks like a burst: many thoughts in seconds, no repairs, no page time.
- The log is chained and signed with the same device key, so it can't be rewritten to look slower.
- **Privacy:** the log keeps coarse timing (when, how long on a page, how long a pause), never raw keystrokes or screen contents.

### 3. No automation way in (Kole)

- **Typed or spoken only.** Thoughts and connections are made by hand in the app. There is no graph import, no "paste a graph" and no bulk create.
- **No MCP, no API, no scripting.** The app ships no MCP server, no Shortcuts or AppleScript actions, no URL scheme that writes data, and no plug-ins. (Content in, such as frameworks and course files, is read-only and signed by the author; it never carries a learner's graph.)
- **Paste is flagged, counted, then blocked (decided by Kole 2026-12-16).** Every paste into a thought, a connection or a positionality answer is recorded in the build log as a `paste` event with its length, counted, and shown to the instructor. The limit is **3 pastes within any 30 minutes**; a fourth is refused with a short note ("type this one in your own words") until the oldest of the three is more than 30 minutes old. Quoting the PDF has its own path (the page anchor), so honest quoting never counts as pasting.
- **The app's own AI never writes the learner's beliefs.** It proposes; the learner decides (Principle 2). Proposals accepted are marked as such in the log.

### 4. Positionality on connections (Kole, the strongest measure)

Kole asks graduate and doctoral students for positionality statements because a person can easily explain their own "noise" (where a feeling comes from, why something matters to them) and an AI rarely does that well. Emotional narratives make sense to the person who has them; logic that is forced reads as rehearsed or not genuine.

**Per course: a positionality statement in the Mirror.** At the start of a course, the learner writes a short statement: who they are in relation to this subject, what they bring to it, what they're afraid of or hoping for. It is a self thought in the Mirror, and it can be revised (each version kept in the log).

**Per connection: Zu-zu asks for help (decided by Kole 2026-12-16).** Connections already carry an optional Plutchik feeling. The question isn't a quiz on a timer: it comes up as Zu-zu, the teachable agent, asks the learner to help it build its graph. Zu-zu only knows what the learner taught it, so it can't understand a feeling until the learner explains where it comes from:

> "Help me with this one. You tagged *VP's anger lowers team trust* as **fear**. I don't know fear yet. Where have you felt that?"

- The answer is short (a sentence or two, typed or spoken) and stored on the connection as a `PositionalityNote`.
- **Every new thought gets a follow-up (Kole 2026-12-16).** Each time the learner creates a thought, Zu-zu asks whether it has an emotional connection to another thought ("Does *team trust* make you feel something about any of your other thoughts?"). If the learner draws one and tags its feeling, Zu-zu asks where they've felt it. The learner can answer "not yet" and carry on; that is logged too.
- This follow-up is a teaching move, not a test step, so it sits inside `build` and doesn't count against the rulebook's one-question limit for breaks (see Q-I2).
- It is about the learner, never about the text, so it fits the session rulebook's one-question rule and Kole's "questions about your own situation" lens prompts.
- **Later, defended aloud.** In a live recall (measure 5) or a Studio take (measure 6), the learner is asked to explain one of these notes again, with the graph hidden.

**What the instructor looks for** (shown in the Office, judged by the instructor, never scored by AI):

- Specific, uneven, personal detail (a place, a person, a moment) versus generic, tidy, symmetrical wording.
- Notes that agree with the learner's positionality statement and their Mirror values, versus a self that drifts from section to section. That is the **consilience** check again: do the arguments (graph), the values (Mirror) and the stories (Studio) belong to the same person? A made-up self tends to fall apart over a term, and the misalignment is already the Socratic trigger.
- The spoken defence matching the written note in substance, not word for word. A note repeated word-perfectly reads as rehearsed.

### 5. Human presence (Kole)

- **Passkey or Touch ID** (Windows Hello later) at the start of each session and again at submit. The signature on the package is tied to that device and that person's passkey.
- It proves a person was at the computer when the session started and when it was sealed. It cannot prove that person did the thinking, so it works alongside the build log and positionality, never instead of them.
- Passkeys are a cross-platform standard (WebAuthn/FIDO2), so the same rule works on Mac now and Windows later.

### 6. Live recall and Studio videos tied to the learner's own graph

- **Live recall.** At some sessions (guess: one in three, never two in a row), Zu-zu picks one of the learner's own connections at random, hides the graph and asks them to explain or repair it aloud within a short time (guess: 60 seconds). Runs entirely on the device and is logged.
- **Walk and talk (Kole 2026-12-16).** Studio takes are recorded while moving: outdoors where it's safe, otherwise walking around an indoor space. Talking while walking is natural for a person and awkward to stage for a script read off a screen, and it gives the take a real place and pace.
- **Gestures at set prompts (if possible).** At certain prompts ("show me how big that effect feels", "point to where you were standing"), the recording captures arm movements and gestures. Proposed: on-device body-pose tracking (Apple Vision now, a cross-platform pose model later) stores only joint positions over time next to the video, never a face template. Feasibility is Q-I10.
- **A surprise gesture at the start (Kole 2026-12-16).** Every recording opens with a random gesture request shown with no warning the moment recording starts ("raise your left hand", "touch your right ear", "point behind you"). It's drawn from a list at random and logged with the take, so a take can't be prepared in advance or reused, and the instructor can see the person on camera responding live.
- **A phone companion that only records.** Walking takes mean a phone, not the desktop. So the smartphone app is a small recorder, not the full suite: it shows the prompt and the connection it's about, records the take and gesture track, signs them with the phone's own key and hands them to the desktop app, which links them to the connection and puts them in the sealed package. No graph editing on the phone. How the phone pairs with the desktop is Q-I11.
- **Location agreement, kept private (Kole 2026-12-16).** At the start of a recording session the phone and the Mac compare their locations and must agree (roughly the same place, around the same time). The comparison happens between the two devices only. The package records "devices agreed: yes or no" and nothing else: **no location ever goes to the instructor**, and location is stripped from the video files.
- **Honest limit on location.** Agreement is a supporting signal, not proof. GPS can be spoofed, and someone else could be holding the phone in the same room. It is stronger combined with two more checks (proposed): the phone and Mac must also be within Bluetooth range of each other, and the passkey or Face/Touch ID is confirmed on both devices at the start. Together they say "the learner's own two devices were together with the learner present", which is what the handshake is really for. None of it proves who did the thinking; that remains the job of positionality and live recall.
- **Studio videos tied to connections.** Studio prompts ask about a specific connection the learner built ("Why did you say *X* lowers *Y*? When have you seen that?"), not about the chapter. A generic AI script won't match a graph it hasn't seen.
- **Transcripts checked against the graph.** The on-device transcript of each take is compared with the thoughts and connections it was asked about, giving a coverage report for the instructor (from the course-editions assessment proposal).

### 7. The instructor stays in the loop, with context

The meetings in the news story were easy to dodge because they had no context. The Office gives the instructor a one-screen brief per learner and section, so a five-minute live chat goes straight to the weak spot:

- The build timeline (bursts, pauses, repairs, paste events).
- Where consilience broke: connections whose feelings or positionality notes don't fit the Mirror.
- Two or three suggested questions, each pointing at one of the learner's own connections or notes.
- Live recall results and transcript coverage.

The app suggests where to look. The instructor makes every judgment.

## Formats (platform-neutral)

Mac now, Windows later, so nothing in a file is Apple-only:

| Piece | Format |
|---|---|
| Package | `.hlsub`: a zip of JSON files plus media references |
| Signature | Ed25519 over the package manifest; the device key's public half travels in the package |
| Encryption | Standard public-key encryption to the instructor's key (HPKE, RFC 9180, or age; Q-I5) |
| Build log | The existing hash-chained event log, exported as JSON Lines |
| Transcripts | WebVTT (timed text) |
| Gesture track | JSON of body-pose joint positions with timestamps, beside the video |
| Phone recording | Video plus a signed manifest (Ed25519, the phone's key, listed by the desktop when paired), with the opening gesture prompt and the devices-agreed flag; no location |
| Human presence | WebAuthn/FIDO2 passkey assertion recorded at session start and submit |

## New types (sketch)

```swift
struct PositionalityStatement {          // one per learner per course, in the Mirror
    var id: String; var courseId: String
    var text: String; var version: Int; var at: Date
}

struct PositionalityNote {               // on a connection, answered when Zu-zu asks
    var connectionId: String
    var feeling: EmotionTag              // the feeling the learner tagged
    var answer: UtteranceRef             // typed or spoken
    var defendedAloud: [UtteranceRef]    // later recalls of the same note
}

struct RecallCheck {                     // live recall, graph hidden
    var connectionId: String; var askedAt: Date
    var answer: UtteranceRef?; var secondsTaken: Double; var graphHidden: Bool
}

struct Submission {                      // the sealed hand-in
    var id: String; var courseId: String; var sectionId: String
    var manifestHash: String; var signature: Data; var devicePublicKey: Data
    var presence: [PresenceAssertion]    // passkey at session starts and at submit
    var sealedAt: Date
}
```

New events: `positionality_written`, `positionality_note_added`, `recall_asked`, `recall_answered`, `paste_recorded`, `presence_verified`, `submission_sealed`.

## New invariants

- **I-12 Sealed is final:** a sealed submission is never edited; any change makes `verify()` fail.
- **I-13 No automated writes:** every thought and connection traces to a typed or spoken learner action in the log, or to a Proposal the learner accepted.
- **I-14 Positionality is the learner's:** the app's AI never drafts, suggests or rewords a positionality statement or note.
- **I-15 Evidence, not verdicts:** the app shows integrity evidence to the instructor; it never labels a learner as cheating.

## Open questions for Kole

- **Q-I1 (decided 2026-12-16)** Paste: 3 within 30 minutes, then blocked. Open detail: should very short pastes (a word or two) count?
- **Q-I2 (decided 2026-12-16)** Zu-zu follows up on every new thought, asking for an emotional connection to another thought. Open detail: with many thoughts made quickly, should Zu-zu batch its follow-ups ("three new thoughts, any feelings between them?") rather than interrupt each time?
- **Q-I3** Should the per-course positionality statement be required before a learner can submit?
- **Q-I4** Live recall: how often, how long a time limit, and does a missed recall turn a crystal connection back to fluid (as a failed spaced recall does today)?
- **Q-I5** Encryption standard for the package: HPKE (RFC 9180) or age? Both work on Mac and Windows.
- **Q-I6** Accessibility: some learners rely on dictation, screen readers or switch control, which look like "automation" at the system level. Proposed: those stay fully supported, and integrity leans on positionality and live recall rather than input detection. Agree?
- **Q-I7** Which integrity measures apply to non-course PDFs (any book), or only to HCS course editions with an instructor?
- **Q-I8** For university use: does the build log's timing count as education records (FERPA), and should learners see exactly what the instructor sees? (Proposed: yes, full transparency.)
- **Q-I9** Instructor key: one key per instructor, or per course section, and how is it delivered to learners (inside the signed course file is proposed)?
- **Q-I10** Gestures: which prompts ask for them, and is a body-pose track enough, or do you want the gesture shown to the instructor as a marked moment in the video?
- **Q-I11** Phone companion: pair with the desktop by QR code on the same Wi-Fi (proposed, no server), or upload through the HCS video store? (Location: decided, the devices compare privately and it's never shared or kept in videos.)
- **Q-I12** Location agreement: add Bluetooth proximity and a passkey on both devices (proposed)? How close counts as "agree", and what happens when a learner records outdoors away from the Mac (proposed: agreement checked when the session starts at the Mac, and the phone must be back in range to hand the take over)?
