# The Third Flip: an open standard for learning by teaching an agent

Status: **draft for discussion, no code.** Written 2026-12-18 from Kole's notes on the Third Flip and the three dimensions of mastery. **Updated 2026-12-23: a fourth dimension** (the learner works the real interaction with a counterpart, such as a buyer, guided by prompts; recorded and graded). See section 9.
Working name for the standard: **Open Protégé Learning (OPL)**. The name is a placeholder (Q-S1).

Companion: [course-package-standard.md](course-package-standard.md) covers what a course author sends in (reading, media, prompts, objectives, templates, counterparts, locked parts); this file covers what the learner produces.

Related spec: [domain-model.md](domain-model.md) (types and invariants), [two-graphs.md](two-graphs.md) (comprehension and meaning graphs), [studio-recording.md](studio-recording.md) (takes), and `integrity.md` (sealed submission, positionality, presence; open as PR 29, not yet on main).

Words: a **thought** is a node and a **connection** is an arrow between two thoughts (Kole's vocabulary). The **protégé** is any teachable agent; in Hyper-Learning it is Zu-zu. The **learner** is the human. The **reviewer** is the instructor or examiner who judges.

---

## 1. What this standard is for

The Third Flip says learning shows up in four places. Kole's definitions (2026-12-23), verbatim for 1 to 3:

1. **[Representational Mastery]**: The learner demonstrates conceptual understanding by constructing a coherent knowledge graph that accurately represents concepts, relationships, and underlying principles.
2. **[Instructional Mastery]**: The learner demonstrates the ability to transfer structured knowledge to an agentic protégé, whose subsequent examination assesses its capacity to interpret and appropriately apply that knowledge.
3. **[Interpretive Mastery]**: The learner demonstrates higher-order understanding by explaining, critiquing, and synthesizing the protégé's performance through verbal articulation, meaningful gesture, and demonstrated command of the subject matter.
4. **[Demonstrative Mastery]** (working name, Q-S13): after interpreting the protégé's performance, the learner takes the protégé's place and works the interaction themselves with a counterpart (in Kole's sales course, the buyer). Prompts direct the learner to show how the interaction or sales motion should go, with graphics they manipulate on screen. That performance is recorded and graded. Kole's note: "Learner presents the exemplar via video and prompts with graphics manipulated."

In plain terms: **build it, teach it to the protégé, explain what the protégé did, then do it yourself.** Level 3 looks back and is unrehearsed ("why did Zu-zu stall there?"); level 4 looks forward and is a live performance of how it should go. Level 4 also brings the Second Flip (learners creating resources for others) inside the Third: the best demonstrations become exemplars other learners can study.

Hyper-Learning is one app that does this. The goal of this standard is that **the graph, the examination, the recordings and the value checks are files any software can make and read**, so:

- another learning app can build a graph that Zu-zu can be examined on, and Hyper-Learning can hand its graph to someone else's protégé;
- any examiner agent can run the same examination against any graph, with **no answer key**, and get results another tool can check;
- an instructor's tool, an LMS, or a credential wallet can read the evidence without running Hyper-Learning;
- the human stays the thing being assessed. The protégé's performance is evidence about the human, never a grade for the agent.

What it is **not**: a test-item format (that's QTI), a content format, or a recipe for a particular app's screens. Kole's books, questionnaire wording, and HCS course material stay outside the standard; the standard only says how to point at them.

---

## 2. Design rules (normative)

The words MUST, SHOULD and MAY are used as in RFC 2119.

- **R1 No answer keys.** The standard defines no "expected graph", "reference graph" or "correct path". A graph is always a learner's own. Examinations judge a graph against **the text it cites** and **the learner's own values and explanations**, never against an expert map. (This is the main break from earlier teachable-agent systems, which scored the learner's map against an expert one.)
- **R2 The protégé knows only the graph.** A conforming protégé answers only by following the learner's connections, and every answer carries a trace of which thoughts and connections it used. Anything it says that is not in the trace is marked ungrounded.
- **R3 Evidence, not verdicts.** Software produces evidence and measurements. Only a human reviewer issues a judgment of mastery. No field in the standard is called "score" on the learner.
- **R4 Deterministic where it counts.** Anything that measures the graph (walks, simulations, consilience) has a reference algorithm, so two different implementations on the same graph give the same numbers. AI may word questions; it never computes a measurement.
- **R5 Learner first.** The learner can open and read every file a reviewer receives. Nothing is hidden from the person it describes.
- **R6 Privacy by construction.** No location, no face data, no raw keystrokes, no screen contents. Coarse timing only. The meaning graph (personal beliefs) is shared only if the learner chooses, and value checks can be shared without the beliefs' wording (section 10).
- **R7 Platform neutral.** Plain JSON (readable as JSON-LD), open media formats, standard signatures that work on Mac, Windows, Linux, iOS, Android and the web. No Apple-only or Microsoft-only parts.
- **R8 Human-made.** Every thought and connection traces to a learner action or to a proposal the learner accepted (domain model I-2, integrity I-13).

---

## 3. Where Hyper-Learning is today (gap map)

Honest status of the code on main (v0.1.45) against each mastery dimension. "Exists" means it is built and running; "Missing" means the standard needs it and the app does not have it.

### 3.1 Representational mastery (the graph)

| Needed | Exists today | Missing |
|---|---|---|
| Thoughts with text-backed evidence | `CardRecord`: text, lens, page (0 = none), position | The quote itself is not stored, only the page number. No stable reference to which document (only an app-local book id). |
| Connections with polarity, strength, evidence | `ArrowRecord`: raises/lowers, low/medium/high, page, Plutchik feeling + intensity, value tags | Strength is 3 levels in code; the standard needs a number with a label. "Crystal" is computed as "has a page", there is no stored fluid → crystal history. |
| Two graphs: comprehension and meaning | Workshop graph (`CardRecord`/`ArrowRecord`), Mirror graph (`SelfCardRecord`/`MirrorLinkRecord`), `BridgeRecord` with "where have you felt that?" | Nothing exports them. Mirror is one per learner, not tied to a course section. |
| Provenance per item | Designed (`Provenance`, `Source` in the domain model) | Not built: records don't say who made them or from which prompt/proposal. Only the event log does, as free text. |
| Build history | `EventRecord`: append-only, SHA-256 hash chain, `verify()` | Not signed. `detail` is free text, not structured. No export. Coarse timing is there (event times), paste events are not (PR 29). |
| Portable file | none | **Everything**: there is no export or import of any graph. |

### 3.2 Instructional mastery (the protégé examined)

| Needed | Exists today | Missing |
|---|---|---|
| A protégé whose only knowledge is the graph | `NovaWalker`: strongest connection first, up to 4 steps, ends answered / dead end / loop. On-device AI only words the walk; checks throw away words that aren't on the walk. | The walker is tied to the app. No trace file. No way to plug in another agent. |
| "What happens if?" | `Simulator`: fuzzy cognitive map pulse, tanh, memory 0.5, ends settles / swings / runs away / still moving | Not specified outside the code, so another app can't reproduce it. |
| Checking against the text | Page check after a test: learner says agrees / disagrees / not covered (`SessionRecord.checkPage`) | The verdict is not kept per connection over time; no record of which passage was shown. |
| Finding where the protégé fails | Breaks: dead end, book disagrees, feeling gap (`Rulebook`, `Workspace`); missing bridge designed | Breaks are not saved as exam results. Only counts survive (`tests`, `cleanTests`, `breaksFound`). |
| Transfer to new situations | Scenarios designed as YAML (v2) | Not built. |
| An examination someone else can run | none | **The whole examination protocol** (section 7): probe types, record format, reference algorithms, robustness probes. |

### 3.3 Interpretive mastery (the human explains)

| Needed | Exists today | Missing |
|---|---|---|
| Recorded explanation tied to graph points | `TakeRecord`: video SHA-256, the connection the take is about (`arrowId`), perspective, prompt timing log, transcript, P-256 signature | Takes explain a **story or connection**, not **what the protégé did**. No take is prompted by an examination result ("Zu-zu said X; why?"). |
| Gesture evidence | Pose points (wrists, elbows, shoulders, neck, ~5/s, no face), opener and mid-take gestures checked by Vision, swipe to advance | Gestures are logged as "seen / not seen". No shared meaning for a gesture (pointing, showing size, showing direction) and no link from a gesture moment to a thought. |
| Transcript tied to thoughts | Review screen shows "p. N" chips by shared words | Matches are not saved; no anchor file. |
| Positionality | `BridgeRecord.whereFelt` | Per-connection positionality notes, course statement, live recall: designed in PR 29, not built. |
| Values and consilience | `Consilience` (aligned / clash / hollow / unclaimed / quiet across values, arguments, stories), `SaidShown` (questionnaire vs tags), `MirrorPlay`, `ConsiliencePlay` | All are on-screen only. No report file, no shared vocabulary IDs for Schwartz/Haidt/RIASEC/Plutchik. |
| Human judgment | none | Reviewer rubric and a place to record the reviewer's judgment. |

### 3.4 Demonstrative mastery (the human does it)

| Needed | Exists today | Missing |
|---|---|---|
| A counterpart to work with (the buyer) | Scenarios designed as YAML (v2): Zu-zu and the learner dropped into a problem space from the book | Not built. No counterpart persona, no turn-taking, no way for the counterpart to respond. |
| Prompts that direct the performance | Studio cue banner, four story beats, random curveball and gesture prompts, timing log | Prompts come from a story, not from a scenario or from what the protégé got wrong. |
| Graphics the learner manipulates while performing | The graph canvas (drag thoughts, Play meters) exists in the Workshop | Not on screen during a take, and moves are not recorded alongside the video. |
| Recording and grading | Signed takes with transcript and pose points; no retakes | No link from a take to a scenario or counterpart; no grading record. |
| Exemplars for others (Second Flip) | Shareable "discs" designed in the course-editions proposal | Not built. |

### 3.5 Across all four

- **No export, no import, no package.** This is the single biggest gap.
- **Two signature schemes.** Takes use P-256 (ECDSA) with a key file in the app folder; the course-editions and integrity drafts propose Ed25519. The standard should pick one default (section 5.4: P-256, because the Mac's Secure Enclave, Windows TPMs and phone secure chips all hold P-256 keys and none hold Ed25519).
- **No identity for keys.** Keys are anonymous bytes; nothing says "this is the learner's device key".
- **No reviewer side.** No instructor key, no way to seal a package to an instructor, no place for a judgment.

---

## 4. The architecture in one picture

```
            LEARNER'S APP (producer)                     ANY EXAMINER (agent runtime)
  ┌────────────────────────────────────┐          ┌──────────────────────────────┐
  │ Learning Graph  (comprehension +   │  graph   │ Protégé: answers only by     │
  │   meaning + bridges)               │ ───────► │ walking the graph, with a    │
  │ Build Log (hash-chained events)    │          │ trace for every answer       │
  └────────────────────────────────────┘          │ Examiner: picks probes,      │
            ▲                │                    │ runs reference algorithms    │
            │ explain        │                    └──────────────┬───────────────┘
            │                ▼                                   │ Examination Record
  ┌────────────────────────────────────┐                         ▼
  │ Evidence Records (takes: video,    │ ◄── "Zu-zu did X. Why?"  prompts from the exam
  │   transcript, gestures, anchored   │
  │   to thoughts and probe results)   │
  │ Value Profile + Consilience Report │
  └────────────────┬───────────────────┘
                   │ all of the above, signed, encrypted to the reviewer
                   ▼
  ┌────────────────────────────────────┐          ┌──────────────────────────────┐
  │ Bundle (sealed submission)         │ ───────► │ REVIEWER'S TOOL              │
  └────────────────────────────────────┘          │ verifies, shows evidence,    │
                                                  │ human records a Judgment     │
                                                  │ → optional Mastery Credential│
                                                  └──────────────────────────────┘
```

Seven document types, each its own JSON file (dimension 4 reuses `EvidenceRecord` with `"kind": "demonstration"`, so it adds no new file type):

| Document | Dimension | One line |
|---|---|---|
| `LearningGraph` | 1 | The learner's thoughts, connections and bridges, with evidence anchors. |
| `BuildLog` | 1 (and integrity) | How the graph was built, as a hash-chained event list. |
| `ExaminationRecord` | 2 | What the protégé was asked, what it answered, the trace, and the measurements. |
| `EvidenceRecord` | 3 and 4 | A recording (or written answer) anchored to thoughts, connections and probe results; for dimension 4, the learner's own performance with a counterpart. |
| `ValueReport` | 1–3 (the consilience check) | Values the learner claimed, values their work shows, and where they align. |
| `Bundle` | all | The sealed package handed to a reviewer. |
| `Judgment` / `MasteryCredential` | all | The human reviewer's decision, optionally issued as an Open Badge. |

Roles a piece of software can take (a single app may take several): **Producer** (makes graphs, logs, evidence), **Examiner** (runs a protégé and the examination protocol), **Reviewer** (opens bundles, records judgments), **Verifier** (checks signatures and reference results without seeing content).

---

## 5. Common rules for every file

### 5.1 Format

- JSON (RFC 8259), UTF-8. Every document has `"@context"`, `"type"`, `"id"`, `"specVersion"`.
- The `@context` makes the file valid JSON-LD for those who want linked data, but **a consumer MUST be able to treat it as plain JSON**. No JSON-LD processing is required to conform.
- IDs are `urn:uuid:` values. Inside a document, thoughts and connections may use short local ids (`t1`, `c4`) that are unique within that document.
- Times are RFC 3339 in UTC. Durations are seconds as numbers.
- JSON Schemas (2020-12) for every type will live in `standard/schemas/` once Kole says go (Q-S9).

### 5.2 Pointing at the source text without copying it

A graph cites a source; it never contains the source.

```json
"sources": [{
  "id": "s1",
  "title": "Night Shift Handovers",
  "sha256": "9f2c…",
  "identifiers": { "doi": "10.0000/example", "isbn": null },
  "pages": 13
}]
```

An **evidence anchor** points into a source: `{ "source": "s1", "page": 4, "quote": "≤200 characters", "quoteSha256": "…" }`. The short quote is allowed for review (fair-use length, same 200-character limit as the domain model); a producer MAY drop the quote and keep only the hash when the text is private. Locators other than page (EPUB CFI, video time, web URL fragment) are allowed through `"locator"`, so the standard isn't PDF-only.

### 5.3 Vocabularies

Feelings, values and interests are referred to by IRI from small, versioned vocabularies (SKOS concept schemes) published with the standard:

| Vocabulary | Concepts | Notes |
|---|---|---|
| `opl:plutchik` | 8 primaries × 3 intensities | Matches `Plutchik` + `Intensity` in the app. |
| `opl:schwartz10` | 10 basic values, with their place on the circle | Q-8 (10 vs 19 values) stays open; a `schwartz19` scheme can be added with a mapping. |
| `opl:haidt` | care, fairness, loyalty, authority, sanctity, liberty | The "+1", **consilience**, is not a tag. It is a computed dimension of the `ValueReport` (as in the Office today). |
| `opl:riasec` | realistic, investigative, artistic, social, enterprising, conventional | |
| `opl:lens` | Dervin, Weick, Russell, Klein, Snowden (Empathic Sense Making) | Framework-specific; other apps register their own lens schemes. |

Any app MAY add vocabularies under its own IRI. Questionnaire **item wording is never part of the standard**: a `ValueReport` names the instrument and gives scores, not the items (licensing and Kole's own wording).

### 5.4 Hashing and signatures

- Hashes: SHA-256 over the **JCS** canonical form (RFC 8785) of the JSON, so the same content always hashes the same on any platform.
- Signatures: **W3C Data Integrity proofs**, the same mechanism Verifiable Credentials 2.0 uses. Default cryptosuite **`ecdsa-jcs-2019` with P-256**; `eddsa-jcs-2022` (Ed25519) MAY be accepted.
  - Why P-256 by default: the Mac's Secure Enclave, Windows TPM 2.0, Android StrongBox and iPhone Secure Enclave all keep P-256 keys inside the chip. Ed25519 keys can't live there, so they would sit in a file that can be copied. The Studio already signs takes with P-256, so this matches what's built.
- Keys are named with **`did:key`**: the public key itself is the identifier, so no server or registry is needed. A course or institution MAY use `did:web` for its own key.
- Media (video, audio) are referenced by SHA-256 and size; the bytes travel beside the JSON in the bundle.

### 5.5 Proof of a person

A document that matters for assessment MAY carry a `presence` list of **WebAuthn (passkey) assertions** made at session start and at sealing (integrity measure 5). Passkeys work on every major platform.

---

## 6. Dimension 1: the `LearningGraph`

```json
{
  "@context": ["https://opl.example/ns/v0", {"@vocab": "https://opl.example/ns/v0#"}],
  "type": "LearningGraph",
  "id": "urn:uuid:5b1d…",
  "specVersion": "0.1",
  "learner": "did:key:zDnae…",
  "producer": { "name": "Hyper-Learning", "version": "0.1.45" },
  "course": { "id": "urn:uuid:…", "section": "3" },
  "sources": [ { "id": "s1", "title": "Night Shift Handovers", "sha256": "9f2c…", "pages": 13 } ],
  "graphs": [
    {
      "id": "g-comp", "kind": "comprehension", "source": "s1",
      "thoughts": [
        { "id": "t1", "text": "Handovers are rushed at 7 a.m.", "lens": "opl:lens/weick",
          "evidence": [ { "source": "s1", "page": 4, "quote": "…", "quoteSha256": "…" } ],
          "made": { "by": "learner", "via": "typed", "at": "2026-12-18T15:02:11Z" },
          "endsHere": false },
        { "id": "t2", "text": "Details about patients get lost", "evidence": [], "made": { "by": "learner", "via": "spoken" } }
      ],
      "connections": [
        { "id": "c1", "from": "t1", "to": "t2", "polarity": "raises",
          "strength": { "value": 0.9, "label": "high" },
          "evidence": [ { "source": "s1", "page": 4 } ],
          "state": "crystal",
          "feeling": { "concept": "opl:plutchik/fear", "intensity": "basic" },
          "values": [ { "concept": "opl:schwartz10/security", "direction": "serves" } ],
          "positionality": { "ref": "urn:uuid:…" },
          "made": { "by": "learner", "via": "typed" } }
      ]
    },
    {
      "id": "g-mean", "kind": "meaning", "shared": "redacted",
      "thoughts": [ { "id": "m1", "text": null, "textSha256": "…", "core": true } ],
      "connections": []
    }
  ],
  "bridges": [
    { "id": "b1", "comprehension": "t2", "meaning": "m1", "polarity": "lowers",
      "feeling": { "concept": "opl:plutchik/sadness" }, "whereFelt": { "ref": "urn:uuid:…" } }
  ],
  "buildLog": { "id": "urn:uuid:…", "head": "sha256:…" },
  "proof": { "type": "DataIntegrityProof", "cryptosuite": "ecdsa-jcs-2019", "verificationMethod": "did:key:zDnae…#…", "proofValue": "z…" }
}
```

Rules:

- `kind` is `comprehension` (what the text says, every thought SHOULD carry evidence) or `meaning` (what it means to me, beliefs, no evidence required). Apps that have only one graph use `comprehension`.
- `strength.value` is 0–1. Hyper-Learning's low / medium / high map to 0.3 / 0.6 / 0.9 (domain model guess 1). Other apps may use any value.
- `state`: `hunch` (no evidence), `fluid` (evidence, not yet tested), `crystal` (evidence and held up under examination or spaced recall). The history of state changes lives in the build log.
- `made.by` is `learner`, or `proposal-accepted` with the proposal's id. There is no value for "agent wrote it unasked" (R8).
- A meaning graph MAY be `"shared": "full" | "redacted" | "omitted"`. Redacted keeps the structure, values and feelings but replaces the text with a hash, so consilience can still be checked (section 10).
- One live connection per ordered pair, no self-loops (domain model I-5).

### The `BuildLog`

JSON Lines, one event per line, hash-chained exactly as `EventLog` does today, but structured:

```json
{"seq":41,"at":"2026-12-18T15:02:11Z","type":"connection.added","object":"c1","detail":{"polarity":"raises","strength":0.9,"page":4},"prev":"sha256:…","hash":"sha256:…"}
{"seq":42,"at":"2026-12-18T15:02:40Z","type":"paste.recorded","object":"t3","detail":{"chars":38,"countIn30min":2},"prev":"…","hash":"…"}
```

Event types are the domain model's list, renamed with dots (`thought.added`, `connection.changed`, `connection.crystallized`, `bridge.added`, `proposal.decided`, `exam.probe`, `take.recorded`, `paste.recorded`, `presence.verified`, …), each with an xAPI verb mapping (section 12). The chain head is signed when the log is exported. Coarse timing only (R6).

---

## 7. Dimension 2: the protégé examination protocol

This is the heart of the standard: **how any agent can be examined on any graph without an answer key.**

### 7.1 The protégé contract

A conforming protégé:

1. receives a `LearningGraph` (comprehension graph, and the meaning graph and bridges if shared) and **nothing else about the subject**;
2. answers every probe with a **trace**: the ordered list of thoughts and connections it used;
3. may use a language model to word its answer, but the words are checked against the trace: any idea not in the trace is flagged `ungrounded` and the answer is marked so (Hyper-Learning already does this for Zu-zu's walk);
4. never sees the source text. Only the **examiner** looks up passages, and only to show them to a human.

Two protégé kinds are allowed:

- **Reference protégé**: the deterministic algorithms in 7.3. Every conforming examiner MUST include it, so results can be reproduced anywhere.
- **Agentic protégé**: any agent (an LLM with tools, a symbolic reasoner, Zu-zu). It MUST return traces and MAY be compared with the reference protégé on the same probes. Disagreements between them are themselves interesting evidence ("the agent said more than the graph supports").

### 7.2 Probe types

Each probe is a question the examiner asks the protégé. None has a stored right answer; each is judged by the graph's own structure, by the cited text, or by a human.

| Probe | Question to the protégé | Judged by | Already in the app? |
|---|---|---|---|
| **P1 Walk** | "Start at *t1*. What follows?" | Structure: answered / dead end / loop | Yes (`NovaWalker`) |
| **P2 What if** | "What happens if *t1* goes up?" | Structure: settles / swings / runs away / still moving | Yes (`Simulator`) |
| **P3 Why** | "Why would *t1* affect *t5*?" | Structure: is there a path, how many, do they agree in sign? | No |
| **P4 Page check** | (examiner, not protégé) shows the passages cited by the trace | A human (learner or reviewer): agrees / disagrees / not covered | Yes, not saved per connection |
| **P5 Load-bearing** | Re-run P2 with one connection removed at a time | Structure: which connections the conclusion depends on | No |
| **P6 Scenario** | A situation from a scenario file; the learner names the entry thoughts; the protégé acts | A human, after the learner judges the protégé's move | Designed (v2), not built |
| **P7 Values** | Run P2 across bridges into the meaning graph | Consilience: does the belief move the way the bridge says? | Yes (`ConsiliencePlay`), on screen only |
| **P8 Challenge** | Another agent asks an open question about the graph | Grounding: answered from the trace, or "my graph doesn't say" | No |

P8 is where other software plugs in: anyone's examiner agent can probe anyone's graph, as long as the protégé's answers come back with traces. "My graph doesn't say" is a good answer, not a failure: it tells the learner exactly what is missing.

Probe sets MAY be authored in a course file (prompts only, I-7), chosen at random by the examiner, or picked by the learner for self-testing. A probe set never contains expected answers.

### 7.3 Reference algorithms (so results can be reproduced)

Written here so another implementation gives the same numbers. These are today's Hyper-Learning rules, made explicit.

- **Walk (P1).** From the start thought, take the outgoing connection with the highest `strength.value` whose target hasn't been visited (ties: lower `id` first). Stop at 4 steps, at a thought with no outgoing connection (`deadEnd`, unless `endsHere`), or when every outgoing target was visited (`loop`).
- **What if (P2).** Every thought has a meter in −1…1, all 0 except the pushed thought (+1 or −1, held). Each beat, for every other thought: `meter = tanh(0.5 × meter + Σ incoming (source meter × strength × sign))`. Stop after 10 beats, or when no meter changes by more than 0.01 (`settles`), or when any meter stays above 0.95 in size for 3 beats (`runsAway`). After 10 beats, a thought whose change flips direction 3+ times means `swings`, otherwise `stillMoving`.
- **Why (P3).** All simple paths from A to B up to 6 steps; report count and whether their signs (product of polarities) agree.
- **Load-bearing (P5).** A connection is load-bearing for a P2 result if removing it changes the ending, or changes the sign of any target meter above 0.2 in size.

Parameters (0.5, 0.01, 0.95, 4, 10, 6) are part of the probe's declared algorithm version (`opl:alg/fcm-v1`), so a future tuning is a new version, never a silent change.

### 7.4 What gets measured (no answer key)

An `ExaminationRecord` reports a **profile**, not a grade:

| Measure | Meaning | From |
|---|---|---|
| **Reach** | Share of probes the protégé could answer without a dead end | P1, P3, P8 |
| **Stability** | Share of what-if runs that settle rather than swing or run away | P2 |
| **Groundedness** | Share of traced connections that cite the text, and the page-check agreement rate | P4 |
| **Robustness** | How many conclusions rest on a single connection | P5 |
| **Transfer** | Scenario moves the learner judged sensible, with their reasons | P6 |
| **Value alignment** | Bridges whose belief moved as the bridge said | P7 |
| **Honesty of the agent** | Share of agentic answers with no ungrounded content | all, agentic protégé only |

A weak number is never "wrong". It is where the learner goes next, and where the reviewer asks a question.

### 7.5 The `ExaminationRecord`

```json
{
  "type": "ExaminationRecord", "id": "urn:uuid:…", "specVersion": "0.1",
  "graph": { "id": "urn:uuid:5b1d…", "sha256": "…" },
  "examiner": { "name": "Hyper-Learning", "version": "0.1.45", "key": "did:key:…" },
  "protege": { "kind": "agentic", "name": "Zu-zu", "wording": "on-device language model", "reference": "opl:alg/fcm-v1" },
  "requestedBy": "learner",
  "seed": 81723,
  "probes": [
    { "id": "p1", "type": "whatIf", "start": "t1", "push": "raises", "algorithm": "opl:alg/fcm-v1",
      "trace": ["t1", "c1", "t2", "c2", "t4"],
      "result": { "ending": "settles", "beat": 5, "movers": ["t2", "t4"] },
      "spoken": { "text": "If handovers get rushed, details get lost, and…", "ungrounded": [] } },
    { "id": "p2", "type": "pageCheck", "for": "p1", "anchors": [ { "source": "s1", "page": 4 } ],
      "judgedBy": "learner", "verdict": "disagrees" }
  ],
  "breaks": [ { "kind": "bookDisagrees", "connections": ["c2"], "probe": "p2" } ],
  "profile": { "reach": 0.8, "stability": 1.0, "groundedness": 0.5, "robustness": 2, "valueAlignment": null },
  "interpretationPrompts": [
    { "id": "ip1", "probe": "p2", "kind": "explain", "text": "Zu-zu said rushed handovers end in lost details, but page 4 disagrees. Why did Zu-zu think so?" }
  ],
  "proof": { … }
}
```

`interpretationPrompts` is the hand-off to dimension 3: every examination produces a few prompts the learner must answer in their own voice. This is the missing link in the app today (takes are about stories, not about what Zu-zu did).

---

## 8. Dimension 3: interpretive evidence

### 8.1 Three kinds of interpretation

Kole's definition gives three verbs; each interpretation prompt carries one:

- **explain**: why did the protégé do what it did? (points at a probe and its trace)
- **critique**: where is the protégé wrong, or right for the wrong reason? (points at a break or a load-bearing connection)
- **synthesize**: what does this add up to, and what would you teach it next? (points at the profile, the value report, or several probes)

### 8.2 The `EvidenceRecord`

One recording (video, audio) or written answer, anchored in time to the graph and the examination.

```json
{
  "type": "EvidenceRecord", "id": "urn:uuid:…", "specVersion": "0.1",
  "answers": ["ip1"],
  "graph": { "id": "urn:uuid:5b1d…" },
  "media": { "file": "take-0007.mov", "mediaType": "video/quicktime", "sha256": "…", "bytes": 18273645,
             "duration": 118.4, "width": 720, "height": 1280, "locationStripped": true },
  "transcript": { "file": "take-0007.vtt", "sha256": "…", "madeOn": "device" },
  "prompts": [
    { "t": 0.0, "role": "opener", "cue": "Raise your left hand and say your name", "reaction": 1.2, "gesture": { "seen": true } },
    { "t": 14.2, "role": "explain", "cue": "Why did Zu-zu think so?", "prompt": "ip1", "reaction": 2.1, "advancedBy": "swipe" }
  ],
  "anchors": [
    { "start": 21.0, "end": 34.5, "refers": ["c2"], "how": "spoken", "by": "learner" },
    { "start": 30.1, "end": 32.0, "refers": ["c2"], "how": "gesture", "gesture": "magnitude", "detail": "hands 0.42 apart", "by": "learner" }
  ],
  "pose": { "file": "take-0007.pose.json", "sha256": "…", "joints": ["leftWrist","rightWrist","leftElbow","rightElbow","leftShoulder","rightShoulder","neck"], "rate": 5, "face": false },
  "perspective": "author",
  "recorder": { "name": "Hyper-Learning Studio", "camera": "C920" },
  "devicesAgreed": true,
  "proof": { … }
}
```

Rules:

- **Anchors** tie a moment to thoughts, connections or probes. `by` says who made the anchor: `learner` (tapped a thought while talking, or confirmed one), `recorder` (prompt timing), or `suggested` (word matching or AI). Suggested anchors are shown to the reviewer as suggestions only (R3).
- **Gestures** use a small shared set, borrowed from gesture research (McNeill's types) so other recorders can label them the same way: `deictic` (pointing at something or somewhere), `magnitude` (showing how big or strong), `direction` (showing up/down, toward/away, a cause flowing), `iconic` (showing the shape of a thing or action), `beat` (rhythm with speech), plus `prompted` for set gestures like the opener. Today the app only records prompted gestures as seen / not seen; labelling free gestures is future work and may stay human-labelled (Q-S6).
- **Pose** keeps only named body joints at a low rate. `face` MUST be `false`; face landmarks are not allowed in a conforming file.
- **Location** never appears. `devicesAgreed` is a yes/no from the phone–computer handshake (integrity measure 6). Media MUST have location metadata removed.
- A written answer is allowed (`"media": null`, `"text": "…"`), so text-only apps can conform at a lower level and learners who can't record have a path (Q-S7).
- The recording's own provenance MAY additionally carry a **C2PA** content credential, so ordinary video tools can show it came straight from the recorder.

### 8.3 Positionality, recall, and the reviewer's view

- Positionality notes and the course statement (PR 29) are `EvidenceRecord`s with `"answers"` pointing at a connection or bridge rather than a prompt. Defending a note aloud later is another record pointing at the same note.
- Live recall (graph hidden) is an `EvidenceRecord` with `"graphHidden": true` and a time limit.
- The reviewer's tool shows, per learner and section: the graph, the examination profile, each interpretation prompt with its answer, anchors, and the value report. It never shows a "cheating" label (integrity I-15).

---

## 9. Dimension 4: the learner does it (demonstration with a counterpart)

Kole, 2026-12-23: "After they have interpreted the bot performance, the learner then tries to interact with the buyer. The prompts would direct that learner to show how the interaction or sales motion should go. That is recorded, that is graded."

The standard says **counterpart** for the other party, because other subjects need other roles: a buyer in sales, a patient in nursing, an angry VP in industrial psychology, a jury in law. A course names its counterpart in the scenario file.

### 9.1 The sequence

1. **Same situation as the exam.** The demonstration runs on the scenario (or probe set) the protégé was just examined on, so the learner has seen the protégé try it and has explained what went wrong (dimension 3).
2. **The learner takes the protégé's place.** The counterpart opens; the learner responds live.
3. **Prompts direct the motion.** Each prompt names the next move the learner must show ("handle the price objection", "find out what the buyer is afraid of", "show how your value proposition answers that"). Prompts come from the scenario file (authored, prompts only, I-7) and from the protégé's weak spots in the `ExaminationRecord` (the breaks and load-bearing connections), so the learner has to show exactly where the protégé failed.
4. **Graphics the learner moves.** The learner's own graph (or a course template drawn from it) is on screen. While talking, the learner drags thoughts, lights up a connection, or presses Play to show the effect. Every manipulation is recorded on a timeline beside the video.
5. **One surprise.** As in the Studio today, an unannounced prompt or gesture keeps it live and hard to script.
6. **Recorded, signed, graded by a person.** The take is an `EvidenceRecord` with `"kind": "demonstration"`, sealed in the bundle, and the reviewer grades it as the fourth dimension of the `Judgment`.

### 9.2 Who plays the counterpart

The standard allows three, recorded in `counterpart.playedBy`:

- **`agent`**: an AI agent plays the counterpart from the scenario's persona (role, goals, objections, what they care about). The persona is prompts only: it never holds the "right" sales motion, so it can't grade (R1, R3). Its every turn is logged with the persona it was drawn from.
- **`person`**: a classmate or the instructor plays the counterpart live or in a recorded role-play.
- **`scripted`**: fixed counterpart lines from the scenario file, for courses that want every learner to face the same moments.

Which one Hyper-Learning uses first is Q-S14.

### 9.3 What the record adds

```json
{
  "type": "EvidenceRecord", "kind": "demonstration", "id": "urn:uuid:…",
  "follows": { "examination": "urn:uuid:…", "interpretation": "urn:uuid:…" },
  "scenario": { "id": "urn:uuid:…", "title": "The price objection", "sha256": "…" },
  "counterpart": { "role": "buyer", "playedBy": "agent", "persona": "opl:persona/…", "turns": "turns.json" },
  "prompts": [
    { "t": 31.0, "id": "dp2", "cue": "Handle the price objection", "from": "scenario" },
    { "t": 64.5, "id": "dp3", "cue": "Show where Zu-zu went wrong, and do it right", "from": "examination", "refers": ["c2"] }
  ],
  "canvas": { "file": "take-0012.canvas.json", "sha256": "…",
              "events": ["moved t3", "highlighted c2", "played t1 raises"] },
  "media": { "…": "as in 8.2" }, "transcript": { "…": "…" }, "pose": { "…": "…" },
  "proof": { "…": "…" }
}
```

The canvas track is a list of timed events (`moved`, `highlighted`, `played`, `added`), each naming a thought or connection, so a reviewer can scrub the video and see the graph move with it, and another app can replay it.

### 9.4 Keeping 3 and 4 distinct

| | Dimension 3: interpretive | Dimension 4: demonstrative |
|---|---|---|
| Faces | Backward: what the protégé did | Forward: how it should go |
| Prompt | "Why did Zu-zu stall there?" | "Show the buyer how it should go" |
| Audience | The reviewer | A counterpart (agent, person or script) |
| Graph | Referred to | Manipulated live on screen |
| Evidence | Explanation, critique, synthesis | The performance itself |

### 9.5 Exemplars (the Second Flip inside the Third)

With the learner's consent, a strong demonstration can be published as an **exemplar** other learners study before their own attempt. It is shared as a signed disc (the course-editions format) with the counterpart's lines and the canvas track, but never as a model answer the next learner is graded against: R1 still holds. Whether exemplars are part of the standard or a Hyper-Learning feature is Q-S16.

---

## 10. Value checks: the `ValueReport`

The consilience check (Kole's +1) asks: **do the learner's values, arguments and stories belong to the same person?** The report carries three strands per value, exactly as the Office does now.

```json
{
  "type": "ValueReport", "id": "urn:uuid:…", "specVersion": "0.1",
  "learner": "did:key:…",
  "frameworks": ["opl:schwartz10", "opl:haidt", "opl:riasec"],
  "claimed": [
    { "instrument": { "name": "Values-FM", "version": "2026-12", "publisher": "HCS Studio", "validated": false },
      "scores": { "opl:schwartz10/benevolence": 1.4, "opl:schwartz10/power": -0.9 }, "at": "…" }
  ],
  "rows": [
    { "concept": "opl:schwartz10/security",
      "values": 3.0, "arguments": 1.5, "stories": -1.0,
      "verdict": "clash",
      "evidence": { "values": ["m1"], "arguments": ["c1"], "stories": ["urn:uuid:story…"] } }
  ],
  "consilience": { "algorithm": "opl:alg/consilience-v1", "aligned": 4, "clash": 1, "hollow": 2, "unclaimed": 1, "quiet": 8 },
  "saidVsShown": [ { "concept": "opl:schwartz10/benevolence", "said": 1.4, "shown": 0.2, "gap": "saidNotShown" } ],
  "proof": { … }
}
```

Rules:

- **Reference algorithm `consilience-v1`** (today's `Consilience`): each tag is +1 (serves) or −1 (works against), weighted: kept Mirror belief 1 (3 if in My core), Workshop connection by its strength, story 1. Verdict per value: all zero → `quiet`; no values strand → `unclaimed`; values but no arguments or stories → `hollow`; any strand with the opposite sign → `clash`; otherwise `aligned`. Plain counting, no AI.
- **Haidt 6+1**: the six foundations are tags; the +1 is the `consilience` summary itself, not a seventh tag.
- **Self-report instruments** are named, versioned and marked validated or not. Their items are never included. A consumer MUST NOT treat `claimed` as more true than what the learner's work shows: the gap is the point.
- **Privacy**: the report can be shared with `evidence` ids only (pointing into a redacted meaning graph), so the reviewer sees *that* a value clashes and *where* in the comprehension graph, without reading the learner's private beliefs (Q-S4).
- Other value frameworks (the 19-value Schwartz model, other moral frameworks) plug in as new vocabularies with the same algorithm.

---

## 11. Packaging, sealing and credentials

### 11.1 The `Bundle` (sealed submission)

The `.hlsub` from the integrity draft becomes a profile of a general format, `.opl`:

- a ZIP (store or deflate) holding `manifest.json`, the JSON documents, media, transcripts (WebVTT) and pose tracks;
- `manifest.json` lists every file with its SHA-256 and the course section, and carries the learner's Data Integrity proof plus any passkey `presence` assertions;
- for assessment, the whole ZIP is **encrypted to the reviewer's public key with HPKE (RFC 9180)**, so only the reviewer (and the learner, who keeps the unencrypted copy to read, R5) can open it. Q-I5 (HPKE vs age) is answered here as HPKE because it is an IETF standard with libraries on every platform and is what MLS and other standards use;
- the learner can read but not edit a sealed bundle; any change breaks the proof (integrity I-12).

### 11.2 `Judgment` and `MasteryCredential`

- A `Judgment` is the reviewer's decision on the four dimensions, each with a short written rationale and pointers to the evidence they relied on. It is signed by the reviewer, not the app.
- A reviewer or institution MAY then issue an **Open Badges 3.0 / Verifiable Credential 2.0** `MasteryCredential` whose `evidence` links to the bundle's manifest hash and lists the four dimensions. The credential states what a human judged; it never embeds the graph or the meaning graph.

### 11.3 Triangulation (why four dimensions)

No single dimension counts as mastery. The reviewer reads them together:

| Graph (1) | Protégé (2) | What interpretation (3) has to show |
|---|---|---|
| Strong | Strong | That the learner knows *why* it works, not just that it does. |
| Strong | Weak | That the learner can diagnose the protégé (maybe it's the probe, maybe a load-bearing gap). Good critique here is strong evidence of mastery. |
| Weak | Strong | That the success isn't luck: a thin graph that happens to answer the probes. Explanation exposes it either way. |
| Weak | Weak | What the learner would teach next. A clear synthesis is the start of mastery, not the end. |

**Dimension 4 closes the loop.** Explaining what the protégé got wrong (3) is not the same as being able to do it right. The demonstration shows whether the learner can turn the repaired graph into action with a real counterpart. A learner strong on 3 but weak on 4 understands the failure but can't yet perform; strong on 4 but weak on 3 may perform from habit without knowing why.

The integrity measures (build log, positionality, presence, live recall, surprise gestures) are what make dimensions 3 and 4 expensive to outsource to an agent: the explanation and the performance have to match a graph, a build history and a self that all belong to the same person.

---

## 12. How it fits existing standards

| Standard | How OPL uses it |
|---|---|
| **xAPI 2.0** (IEEE 9274.1.1-2023) | Optional event stream. Every `BuildLog` event and probe has a mapped xAPI statement (an OPL xAPI Profile), so an LRS can receive activity without understanding OPL. xAPI carries *that something happened*; OPL files carry the graph and evidence themselves. |
| **1EdTech Caliper** | Alternative to xAPI for institutions on Caliper: same mapping, Caliper events. |
| **1EdTech LTI 1.3 / Advantage** | How an LMS launches Hyper-Learning (or any OPL app) for a course section; Assignment and Grade Services returns the **human** Judgment's grade, never an automatic one; Deep Linking lets an instructor attach a probe set. |
| **Open Badges 3.0 / CLR 2.0** | The `MasteryCredential`, with evidence pointing at the bundle. |
| **W3C Verifiable Credentials 2.0 + Data Integrity** | The proof format for every OPL document and the credential model; `did:key` for device keys. |
| **JSON-LD 1.1** | Optional linked-data reading of every document via `@context`. |
| **W3C PROV-O** | `made`, `buildLog` and anchors map onto PROV (Entity, Activity, Agent, wasAttributedTo), so research tools can query provenance. |
| **SKOS** | Format of the feelings, values, interests and lens vocabularies. |
| **1EdTech CASE** | A course MAY tag thoughts or probe sets with competency framework items (link only, never an expected answer). |
| **QTI** | Deliberately **not** used: QTI items carry correct responses, which R1 forbids. |
| **WebVTT, C2PA** | Transcripts; optional content credentials for recordings. |
| **WebAuthn / FIDO2** | Presence assertions. |
| **RFC 8785 (JCS), RFC 9180 (HPKE)** | Canonical hashing; encryption to the reviewer. |

---

## 13. Conformance levels

A product claims a conformance level (C1 to C4, named so they aren't confused with the four mastery dimensions) for a role. Each level includes the ones below.

| Level | Name | A producer must | An examiner/reviewer must |
|---|---|---|---|
| **C1** | Graph | Export and import `LearningGraph` and `BuildLog`; hash chain; R1, R8 | Read and display them; verify hashes |
| **C2** | Protégé | Accept examination of its graphs | Run the reference protégé (P1, P2, P3, P5) with identical results on the published test graphs; emit `ExaminationRecord` with traces; flag ungrounded agent output |
| **C3** | Interpretive and demonstrative | Produce `EvidenceRecord`s anchored to probes and graph points, including demonstrations with a counterpart and a canvas track; `ValueReport` with `consilience-v1` | Show anchors and value reports; never present suggestions as findings |
| **C4** | Sealed | Sign with a hardware-held P-256 key; seal `Bundle` with HPKE; passkey presence | Verify proofs and presence; record a signed `Judgment`; optionally issue a credential |

**Test suite.** The standard ships invented test graphs (a hospital night shift, a café, a community garden, like the AI self-test) with the reference outputs every C2 examiner must reproduce. These are software test vectors, not answer keys for learners: they check that two programs compute the same walk, not that a learner built the "right" graph.

**Hyper-Learning today:** below C1 (no export). The roadmap in section 15 gets it to C2 with mostly existing code.

---

## 14. Privacy rules (normative summary)

- No location in any file. Only `devicesAgreed: true/false`. Location stripped from media.
- No face landmarks, face templates or face embeddings. Body joints only.
- No raw keystrokes or screen captures. Coarse event timing only.
- The meaning graph is shared only at the learner's choice (`full`, `redacted`, `omitted`).
- The learner can read everything the reviewer receives.
- No answer-key graph anywhere, in any document, course file or probe set.
- Self-report instrument items stay out; only instrument names and scores.
- Course content (Kole's books, HCS media) is referenced by hash and identifier, never embedded.

---

## 15. Path from today's app (proposal; no code until Kole says go)

Each step is one PR when it's time, roughly in this order:

1. **Export C1** (read-only): write `LearningGraph` + `BuildLog` from existing records. Needs: store quotes on cards, structure event `detail` as JSON, record proposal provenance.
2. **Examination records**: save what `NovaWalker`, `Simulator`, the page check and breaks already compute as `ExaminationRecord`s; add P3 (why) and P5 (load-bearing), which are small graph functions.
3. **Interpretation prompts**: after each test, Zu-zu offers "explain / critique / synthesize" prompts; the Studio can record a take answering one, and its anchors are saved.
4. **Value report export** from `Consilience` and `SaidShown`, with redaction.
5. **One signing scheme**: move take signing to Data Integrity proofs with the P-256 key in the Secure Enclave (needs the HCS Studio LLC developer account, like the rest of integrity).
6. **Demonstrations**: scenarios with a counterpart, prompts drawn from the exam's weak spots, the graph on screen during the take with a canvas track (needs scenarios, v2).
7. **Bundle + reviewer key**, after PR 29's open questions are settled.
8. **Publish the standard separately** (schemas, vocabularies, test graphs) in its own repo under the LLC, with an open licence (Q-S9).

---

## 16. Open questions for Kole

- **Q-S1 Name.** "Open Protégé Learning (OPL)" is a placeholder. Would you rather name it after the Third Flip, or keep the app's name out of it so others adopt it more easily?
- **Q-S2 Who owns it.** Start as an HCS Studio spec with an open licence, then offer it to a standards body (1EdTech or a W3C Community Group) once a second app implements it? Or aim for a group from the start?
- **Q-S3 The protégé's limits.** Should an agentic protégé be allowed any general knowledge for language (grammar, common words), with only *ideas* restricted to the graph, as Zu-zu works today? Or must it be strictly graph-only?
- **Q-S4 What the instructor sees of the Mirror.** Proposed default: meaning graph `redacted` (structure, values and feelings visible, belief text hidden), and the learner can choose `full`. Is that right for your courses, or should instructors always see beliefs?
- **Q-S5 Examination profile vs grade.** Section 7.4 reports a profile and never a single number. For your own grading, do you want the standard to define an optional rubric that maps the profile plus interpretation to a grade, or leave grading entirely to each instructor?
- **Q-S6 Gesture meanings.** Is the McNeill-style set (pointing, size, direction, shape, rhythm) the right vocabulary for your interpretive dimension, or do you have your own gesture categories in mind? Should free gestures be labelled by the reviewer only, or may the recorder suggest labels?
- **Q-S7 Text-only path.** Should a written explanation count for dimension 3 (for accessibility or text-only apps), or must interpretive evidence include voice and gesture?
- **Q-S8 Scenarios in the standard.** Should scenario files (P6) be part of v0.1, since transfer is the clearest test of instructional mastery, or wait until Hyper-Learning builds scenarios?
- **Q-S9 Where it lives.** A `standard/` folder in this repo for now, or a separate public repo from the start? Licence proposal: CC BY 4.0 for the text, Apache-2.0 for schemas and test graphs.
- **Q-S10 Signatures.** OK to make P-256 (hardware-held) the default and drop Ed25519 from the integrity and course-edition drafts, so there's one scheme everywhere?
- **Q-S11 Third-party examiners on your learners.** When another company's examiner agent probes a Hyper-Learning graph (P8), should the learner have to approve each examiner, or can a course approve examiners for everyone in it?
- **Q-S12 Paper alignment.** Do the three dimensions here match your paper's definitions closely enough? In particular, your 2026-12-23 wording keeps "accurately represents" in dimension 1. In the standard, "accurate" can only mean accurate to the cited text (page evidence), never to an expert map, or R1 breaks. Is that the meaning you intend?
- **Q-S13 Name for level 4.** "Demonstrative Mastery" is a working name. Alternatives: Enactive, Performative, Applied. Which fits your paper?
- **Q-S14 Who plays the buyer first?** An AI agent from a scenario persona (works alone, any time), a classmate or you in a role-play, or fixed scripted lines? Recommended: agent first, with scripted lines as the fallback, because it needs no scheduling.
- **Q-S15 Counterpart word.** The standard says "counterpart" (buyer in sales, patient in nursing, VP in industrial psychology). OK, or do you prefer another general term?
- **Q-S16 Exemplars.** Should a learner's best demonstration become a shareable exemplar (with consent), and is that part of the open standard or a Hyper-Learning feature?
- **Q-S17 Graphics.** In your note, "graphics manipulated" means the learner's own graph on screen, or course templates (for example, a sales-motion diagram) the learner fills in and moves? Drafted to allow both.
