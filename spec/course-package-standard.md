# Course packages: an open format for what a course author sends

Status: **draft for discussion, no code.** Written 2026-12-23 from Kole's notes.
Working name: **Course Package** (file extension `.hlpkg`, placeholder, Q-P1).

Companion to [third-flip-standard.md](third-flip-standard.md). That standard covers **what a learner produces** (graph, protégé examination, recordings, value report, sealed hand-in). This one covers **what an author sends in**: the reading, the media, the prompts, the objectives, the templates to move around, and the characters to talk to.

```
  AUTHOR (instructor, publisher, coach)              LEARNER'S APP (any conforming app)            REVIEWER
  ┌──────────────────────────────┐   package    ┌──────────────────────────────────┐   bundle   ┌──────────┐
  │ Course Package (.hlpkg)      │ ───────────► │ reads, builds, teaches the       │ ─────────► │ grades   │
  │ PDF or link, media links,    │              │ protégé, explains, performs      │            │ or       │
  │ prompts, objectives,         │ ◄─────────── │ (third-flip-standard.md files)   │            │ coaches  │
  │ templates, counterparts      │  keys for    └──────────────────────────────────┘            └──────────┘
  └──────────────────────────────┘  locked parts
```

Kole, 2026-12-23: "the arch of this app is open source so others can create courses with their own Hyper-Learning App. I want a standard to send 'course packages' which could include a pdf, urls to media, prompts, key learning objectives, media to manipulate."

---

## 1. Three uses, one format

Kole wants the app to work three ways. The package format is the same for all three; a `use` field changes the defaults.

| | **College course** (`use: course`) | **Author content** (`use: edition`) | **Coaching or mentoring** (`use: coaching`) |
|---|---|---|---|
| Who sends it | An instructor teaching from assigned PDFs | A publisher or author (for Kole: HCS Studio titles) | A coach or mentor to one client or a small group |
| Reading | The assigned PDF, often one the learner already has | The author's own book, usually with locked parts | Short pieces pushed over time |
| Goal | Protégé effect, real Socratic questioning, and making AI cheating cost more than learning | The author's method, with their voice, scenes and takes | Keep the client focused in one place and show growth in knowledge and self-discovery |
| Assessment | Graded per section; sealed hand-in to the instructor | Optional; certificate or none | No grades. Private by default; the client chooses what the coach sees |
| Timing | Sections by week | Self-paced | Drops on a schedule, plus new work the coach adds along the way |
| Integrity settings | On (paste limit, live recall, surprise gestures, sealed submission) | Author's choice | Off by default |

**The Office's three dashboards stay in every use** (Schwartz values, Haidt 6+1 with consilience, RIASEC; Kole, 2026-12-23). A package cannot remove them. It can point the learner at one (for example, a leadership course highlighting values), and a coaching package shows them over time as the client's growth view.

---

## 2. Design rules (normative)

- **P1 Prompts, not answers.** A package carries questions, prompts, templates, scenes and the author's own commentary. It never carries a "correct" graph, a correct board arrangement, or a correct reply for the learner (domain model I-7, third-flip R1).
- **P2 Characters are not answer keys.** A counterpart (a buyer, a patient, a boss) may have its own hidden graph so it can react. That graph is the character's mind, never compared with the learner's graph and never used to score it.
- **P3 Open to any author.** Anyone can write a package with a text editor. No HCS account, server or approval is needed to make, sign or share one.
- **P4 The learner's work never travels in a package.** Packages flow author → learner. Learner work flows learner → reviewer, in the third-flip `Bundle`.
- **P5 Media by reference.** Video and audio are linked by URL with a hash, so packages stay small and authors keep control of their media. Small images and templates may be inside.
- **P6 Objectives are stated, not auto-scored.** Objectives say what to look for. A person judges whether they were met (third-flip R3).
- **P7 Accessible by default.** Every video and audio item MUST have captions or a transcript. Templates MUST have a non-drag way to place objects (keyboard, switch control).
- **P8 Platform neutral.** YAML or JSON, ZIP, PDF attachments, standard signatures and encryption. Nothing Apple-only or Windows-only.

---

## 3. What a package looks like

Two containers, same contents:

1. **PDF with an embedded package** (for books): the YAML files ride inside the PDF as standard file attachments (PDF "embedded files"). One file to send; any PDF reader still opens the book.
2. **ZIP** (`.hlpkg`, for everything else, and when the reading is a link or a PDF the author can't redistribute):

```
my-course.hlpkg
├── package.yaml          # manifest: who, what, version, licence, objectives, access, signatures
├── course.yaml           # sections and activities (the course map)
├── counterparts/         # characters the learner or protégé faces (one YAML each)
├── templates/            # media to manipulate: a background graphic + objects + regions
│   ├── forces-rings.yaml
│   └── forces-rings.svg
├── media.yaml            # every video, audio, image and web link, with hashes and captions
├── sources/              # PDFs the author may redistribute (optional)
├── locked/               # encrypted parts (section 9), opened only with a key
└── signatures/           # author's proof over the manifest
```

Inside a PDF, the same files are attached with the same names.

### 3.1 A tree the app reads branch by branch

Kole, 2026-12-23: the YAML in a book is a tree that pulls what it needs. So the package is a tree, not one big file:

```
package.yaml                      root: manifest, objectives, the list of branches
└── course.yaml                   trunk: sections, each pointing at its branch
    ├── sections/intro.yaml       open branch
    ├── sections/part-1.yaml      open branch
    ├── locked/part-2.yaml.enc    locked branch (encrypted, section 9)
    │   ├── counterparts/…        leaves the branch needs
    │   └── templates/…
    └── media.yaml                media leaves, fetched only when an activity opens them
```

- Each branch is referenced by path and SHA-256 (`{ref: sections/part-1.yaml, sha256: …}`), so the app loads only the branch the learner opens, and can check it wasn't changed.
- A branch can sit inside the package, inside the PDF as an attachment, or at a URL (for drops added later).
- A locked branch is one encrypted file. Until it's unlocked the app knows only its title, what it unlocks (`features:`) and how to unlock it, so the course map can show it greyed out with an offer.
- Features a branch turns on (for example `counterpart`, `templates`, `author_take`) are listed on the branch, so unlocking a branch is also how a book unlocks app features. The features are ordinary open source app code; what's locked is the author's content that uses them, not the code (section 9).

---

## 4. The manifest (`package.yaml`)

```yaml
format: course-package/0.1
id: urn:uuid:7f1c…                       # stable across versions
version: 1.2.0                           # semantic versioning (section 11)
use: course                              # course | edition | coaching
title: Night Shift Handovers
summary: How handovers fail at shift change, and how to run one that doesn't.
languages: [en]
authors:
  - name: A. Instructor
    key: did:key:zDnae…                  # who signs this package
publisher: null
licence:
  package: CC-BY-4.0                     # SPDX id for the structure and prompts
  content: All rights reserved           # the author's own text and media
requires:
  learner-standard: ">=0.1"              # third-flip-standard.md
  features: [graph, protege, studio, counterpart, templates]
pathway: opl:pathway/six-s               # the learning steps parts are tagged with (section 6.1)
office:
  highlight: schwartz                    # optional; all three dashboards are always present
integrity:                               # college defaults; see integrity.md
  paste_limit: {count: 3, minutes: 30}
  live_recall: true
  surprise_gesture: true
  submit_to: did:key:zDnaInstructor…     # reviewer's public key for sealed hand-ins
objectives: [...]                        # section 5
sources:
  - id: s1
    title: Handover Practices (course reader)
    sha256: 9f2c…                        # the app checks the learner's copy against this
    included: false                      # the learner brings or downloads their own copy
    get: https://library.example.edu/…   # optional link
access: [...]                            # section 9
proof: { type: DataIntegrityProof, cryptosuite: ecdsa-jcs-2019, verificationMethod: "did:key:zDnae…#…", proofValue: "z…" }
```

**College PDFs and copyright.** An instructor often can't redistribute the assigned reading. The package can name it by hash (`included: false`) and the learner opens their own copy; the app checks the hash so prompts and page anchors line up. Pages are cited by number and short quote, as the learner standard already does.

---

## 5. Key learning objectives

Neither of the two sample courses written so far has objectives in its YAML, so this is new.

```yaml
objectives:
  - id: obj-small-step
    statement: Propose a small, low-risk first step that acts on the obstacle the other person named.
    level: demonstrative               # representational | instructional | interpretive | demonstrative
    look_for:                          # what a reviewer looks for; never an expected answer
      - The step is bounded (a pilot, an audit, one site)
      - It acts on the obstacle already named, not a new one
    align:                             # optional links to outside frameworks
      - {framework: case, id: "urn:case:…"}   # 1EdTech CASE competency item
      - {framework: bloom, id: apply}
```

Rules:

- Each activity lists which objectives it `serves`, so the course map can show the learner why each step matters.
- Rubric rows point at objectives. The reviewer's `Judgment` (learner standard, section 11.2) records evidence per objective, not an automatic score.
- The Office can show, per objective, how much evidence the learner has gathered (thoughts, connections, takes that address it). That is a count, never a grade.
- **Coaching:** objectives are written as goals, and the client can add their own (`added_by: client`). Growth means more evidence against the client's own goals over time, plus the three dashboards.

---

## 6. Sections and activities (`course.yaml`)

The structure follows the 0.1 course format already tested on paper against two of Kole's courses (kept private), with objectives, media and templates added.

```yaml
sections:
  - id: handover-1
    title: Why handovers fail
    opens: {week: 1}                   # course: by week; coaching: opens_after_days
    serves: [obj-name-obstacle, obj-small-step]
    step: sense-making                 # default step for activities below; each may override
    activities:
      - {id: read,    type: read,   source: s1, pages: "12-19"}
      - {id: intro,   type: watch,  media: m-intro}
      - {id: graph,   type: graph,  level: representational, asks: ["What makes a handover go wrong?"], connections: [raises, lowers]}
      - {id: board,   type: board,  level: representational, template: forces-rings}
      - {id: zuzu,    type: face,   step: scripting, level: instructional, player: zu-zu, counterpart: charge-nurse, uses: [board, graph]}
      - {id: explain, type: record, step: scripting, level: interpretive, seconds: 120,
         prompts: [{say: "Where did Zu-zu's handover break, and which piece caused it?"}, {say: "Move one piece and say why.", move: board}]}
      - {id: perform, type: face,   step: scoping, level: demonstrative, player: learner, counterpart: charge-nurse, uses: [board], record: true}
      - {id: take,    type: author_take, show: after_commit, media: m-author-take, access: locked}
    submit: {full: [graph, board, zuzu, explain, perform]}
    rubric:
      - {objective: obj-small-step, level: demonstrative}
```

Activity types:

| Type | What the learner does | Mastery level |
|---|---|---|
| `read` | Reads pages or headings of a source | 1 |
| `watch` | Watches or listens to a media item (captioned) | none |
| `graph` | Builds thoughts and connections, prompted by the author's questions (or the default lenses) | 1 |
| `board` | Arranges a template: slots, grid or free objects on a graphic (section 7) | 1 |
| `face` | Zu-zu (`player: zu-zu`) or the learner (`player: learner`) faces a counterpart | 2 or 4 |
| `record` | Records a take answering prompts, with moves and gestures | 3 (or 4) |
| `reflect` | Reflect step: bridges to the Mirror, "where have you felt that?" | values |
| `author_take` | The author's own commentary, shown only after the learner commits | none |
| `check_in` | A short repeated entry (daily feeling, journal), private by default | coaching |
| `link` | Opens a web page read-only (a case, an article) | none |

Unknown types MUST be skipped with a note, so a package written for a newer app still opens in an older one.

---

### 6.1 Learning steps (Kole's six steps)

Kole's training system has six steps, and every part of a course belongs to one of them (Kole, 2026-12-23):

| Step | Kole's definition |
|---|---|
| 1. Sense-Making | Helping define the problem space, supporting and restraining forces |
| 2. Scripting | Reviewing interaction snippets, watching or reading aloud and analyzing |
| 3. Scenarios | Solving challenging situations, characters, and disruptions |
| 4. Simulations | Practicing roles and responsibilities to imagine reactions & solutions |
| 5. Scoping | Owning the parameters and production of a solution |
| 6. Scaling | Sharing the product and process of immersion with others |

- A package names its pathway in the manifest (`pathway: opl:pathway/six-s`). Sections and activities carry `step:` with one of `sense-making`, `scripting`, `scenarios`, `simulations`, `scoping`, `scaling`. A section's step is the default for its activities; an activity may override it.
- The app uses the steps for navigation (the six-step path) and the Office can show progress per step. Steps and mastery levels are separate tags: a step says **where in the journey** a part sits, a level says **what kind of mastery** it shows. Kole's "studying" is Scripting: "Studying is watching and listening to Zu-Zu respond to the knowledge graph you built for them" (2026-12-23). The learner hears their own thinking played back, so any gap they hear is a gap in their graph.
- The six steps are published as a SKOS vocabulary like the others (section 5.3 of the learner standard), so other apps can show them too.
- Whether the six steps are **required** for every package, or the **default** that other authors may replace with their own pathway, is Q-P12. Drafted as the default: a package without `pathway` gets the six steps, and an author may name another published pathway.

How the steps line up with the mastery levels (agreed by Kole, 2026-12-23):

| Step | What the learner does | Mastery level | Typical activity types |
|---|---|---|---|
| 1. Sense-Making | Builds the graph: the problem space, supporting and restraining forces | Representational | `read`, `graph`, `board` (forces templates) |
| 2. Scripting | Watches and listens to Zu-zu respond from that graph, analyses it, repairs the graph | Instructional and Interpretive | `face` with `player: zu-zu`, `record` (explain what Zu-zu did), `watch` |
| 3. Scenarios | Solves a harder situation with new characters and disruptions | (all, on new ground) | `face` with new counterparts and disruptions, `board` |
| 4. Simulations | Practises the roles themselves, ungraded | practice | `face` with `player: learner`, not submitted |
| 5. Scoping | Owns the solution and runs the recorded, graded call | Demonstrative | `face` with `player: learner, record: true`, in `submit` |
| 6. Scaling | Shares the product and process with others | (Second Flip) | exemplar or disc, comments on others' work |

## 7. Media to manipulate (templates)

Kole teaches with PowerPoint templates today: a graphic with objects the learner moves over it, then explains on video. Kole's two examples (2026-12-23) are spherical: nested ovals and rings, some off-centre and overlapping, with labels to place and short fill-in lines beside the graphic. Moving things makes learners think spatially and is hard to hand to an image generator. A template is that slide, made portable.

**The learner must always say how and why.** Kole, 2026-12-23: "Learners will need to describe how and why they arranged the media objects as they did." So an arrangement on its own is never complete: every template activity is followed by an explanation (a Studio take, or written where the course allows), and the explanation is anchored to the objects it mentions.

```yaml
# templates/forces-rings.yaml  (invented example)
id: forces-rings
title: Forces on the handover
background: {file: forces-rings.svg, alt: "Nested ovals, one off-centre ring overlapping the outer oval"}
size: {width: 1600, height: 1000}
regions:                                  # named zones; they may nest, sit off-centre and overlap
  - {id: core,  shape: ellipse, center: [800, 500], r: [180, 90],  means: "Strongest pull on what happens"}
  - {id: team,  shape: ring,    center: [760, 380], r: [[110, 70], [220, 160]]}   # inner and outer ellipse radii
  - {id: org,   shape: ellipse, center: [800, 560], r: [520, 200]}
  - {id: far,   shape: ellipse, center: [800, 500], r: [760, 480]}
reading: closer_to_center_is_stronger     # how a reviewer and Zu-zu read position
objects:
  - {id: o1, label: null, learner_names: true, shape: chip, start: tray}       # the learner writes the label
  - {id: o2, label: "Staffing level", shape: chip, start: tray}               # a fixed label to place
fields:                                   # fill-in lines beside the graphic, as on a slide
  - {id: f1, label: "Choose the moment", type: text}
  - {id: f2, label: "What you would do first", type: text}
choose_one:                               # "pick one event" before arranging
  prompt: Pick one situation to arrange.
  options: ["A sudden deadline", "Passed over for promotion", "A teammate not pulling their weight"]
record_moves: true                        # every move goes into the canvas track
explain:                                  # required: how and why
  prompts:
    - "Walk me through how you arranged these, starting from the centre."
    - "Why is this one closer in than that one?"
  where: studio                           # studio | written | either
```

- Shapes: `circle`, `ellipse`, `ring` (between two ellipses), `rect` and `polygon`. Regions may nest, sit off-centre and overlap; an object sitting in several regions is recorded in all of them.
- The background is SVG or PNG; objects and fields are drawn by the app so it knows where each one is and what was written.
- Every move is logged with time, object and regions, in the same canvas-track form as the learner standard's demonstration record (third-flip section 9.3). The explanation's anchors point at object ids, so a reviewer can see which piece the learner was talking about.
- **One graphic, a separate arrangement per room.** Kole: the templates live in the Studio and are reachable from the Workshop, Mirror and Office. The graphic is shared, but each room keeps its own arrangement, so a private Mirror arrangement never mixes with class work: a Workshop arrangement sits next to the graph, a Mirror arrangement is about the learner's own values and stays private unless shared, the Office shows them for review, and the Studio is where the learner explains one on camera. An object may also be linked to a thought in the learner's graph (`links_to: thought id`), so an arrangement and the graph can be checked against each other. (This follows the current room designs; Kole may still change it.)
- A worksheet is a template whose objects don't move (fill-in fields or a scored grid).
- **Authoring from PowerPoint** (proposed, Q-P8): export the slide as SVG, then mark which shapes are movable objects, which are regions and which are fill-in fields.

## 8. Media (`media.yaml`)

```yaml
media:
  - id: m-intro
    kind: intro                          # intro | how_to | author_take | counterpart_voice | example | other
    type: video/mp4
    url: https://media.example.edu/handover-intro.mp4
    sha256: 4ab9…                        # the app refuses a file that doesn't match
    bytes: 48211200
    duration: 312
    captions: [{lang: en, url: https://media.example.edu/handover-intro.en.vtt, sha256: …}]
    transcript: {url: …, sha256: …}
    licence: All rights reserved
    access: open                         # open | locked (section 9)
    offline: allowed                     # allowed | stream_only
```

- Any HTTPS host works: a college's media server, YouTube-style links (read-only, no hash possible, marked `sha256: null`), or the author's private storage.
- Locked media is fetched through a short-lived signed URL that the author's key server hands out (section 9), so the package can carry the item's id and hash without a usable link.
- Real people's voices need their written release. No AI voice copies of a real person without consent (carried over from the course-editions proposal).

---

## 9. Locked content in an open source app

The app is open source, so anyone can change it. **Any check written in the app's code ("is this learner allowed to see section 3?") can be deleted by whoever builds their own copy.** So the protection has to live in the content and on the author's server, not in the app.

### 9.1 What actually protects it

1. **Encryption.** Locked parts (`locked/…`) are encrypted in the package with AES-256-GCM, one content key per part. A changed app without the key has only scrambled bytes. Nothing to switch off.
2. **Keys come from the author's server, per buyer.** After purchase, the author's key server (for HCS, one small Supabase Edge Function; any author can run their own) sends the content keys **encrypted to that learner's device key** (HPKE, RFC 9180). A key sent to one learner's Mac is useless on another machine.
3. **Locked media is never in the package.** It streams or downloads through short-lived signed URLs that the author's server issues to a licensed device. The server decides, not the app.
4. **Signatures protect the author's words.** Every package is signed by its author. Anyone can check that the prompts, objectives and scenes are exactly what the author wrote. A forked app can't quietly change them and still present them as the author's.

```yaml
access:
  - part: locked/part-2.yaml.enc
    cipher: AES-256-GCM
    key_id: k-part2
    unlock: {service: https://store.example.com/unlock, protocol: course-package-unlock/0.1, offer: full-course}
  - part: media:m-author-take
    unlock: {service: https://store.example.com/unlock, protocol: course-package-unlock/0.1, offer: full-course}
```

### 9.1a The unlock service is replaceable

Checking a purchase is the author's business, not the format's. The package names an **unlock service** by URL and the small protocol it speaks; any store or commerce system can sit behind it (an author's own shop, a college bookstore, a coaching practice's billing, or HCS's own system). The app never needs to know which.

The protocol is deliberately small (draft):

1. **Ask.** The app sends: the package `id` and `version`, the `offer` and `key_id`s it wants, the learner's **device public key** (did:key), and a **proof of purchase** whose format the service defines (a receipt code, a licence key, a signed-in session, an LMS enrolment). The format doesn't look inside the proof.
2. **Answer.** The service either refuses (with a reason and, optionally, where to buy), or returns the content keys **encrypted to that device key** (HPKE), plus optional signed media URLs and an expiry.
3. **Revoke or renew.** Keys for future drops can be withheld; keys already delivered for past content can't be taken back (section 9.2).

An author with no store at all can skip the service and hand out keys directly (for example a class code that decrypts a college package). The format only fixes the ask and the answer, so swapping commerce systems never means re-making the package.

### 9.2 The honest limits

- **A paying learner can still copy what they've unlocked.** Once text is on screen or audio is playing, it can be recorded. That's true of every protection scheme, including the commercial ones. Encryption stops people who haven't paid; it can't stop someone who has paid from leaking.
- **What reduces leaking:** a per-buyer mark (the buyer's name shown in the author's video, or tiny per-buyer wording differences in locked text) so a leak can be traced; licence terms; keys that can be withheld for future drops; and putting the real value in things that can't be copied, such as the author's grading, live feedback, cohort discussion and new drops.
- **Grading needs its own trust.** A changed app could also fake a learner's hand-in. That's handled on the reviewer side by the learner standard (hardware-held keys, the signed build log, live elements in recordings). An instructor may also choose to accept hand-ins only from app builds signed by publishers they trust (Q-P6).

**Recommendation:** put the free parts in the clear, sell keys rather than apps, and make the valuable parts the ones that need a person or a server.

---

## 10. Coaching and mentoring

A coach needs to push work, keep the client in one place, and see growth without turning coaching into grading.

- **Drops.** A coaching package is a base package plus small **update packages** (same `id`, higher `version`, `patch_of: 1.2.0`) that add sections or activities. The client's work is keyed to activity ids, so new drops never break what's done.
- **Schedules.** `opens_after_days`, `repeat: {every_days: 1, times: 7}` (both already in the 0.1 samples), and reminders.
- **Sharing levels, set by the client per activity:** `private` (default), `summary` (the coach sees that it was done and the dashboard trend), or `full`. A `check_in` is private unless the client shares it.
- **Growth view.** The three Office dashboards over time, the graph's growth (thoughts, connections, crystallised connections), and evidence against the client's own goals. No scores.
- **The client owns the data.** Ending the coaching relationship stops future drops; it never deletes or exports the client's own work without them.

---

## 11. Versions and updates

- Semantic versions. A patch fixes wording; a minor version adds activities; a major version may restructure, and the app keeps the learner's work under the old version until they choose to move.
- Activity ids are permanent within a package `id`. A removed activity is marked `retired: true`, not deleted, so old work still makes sense.
- The app shows the learner what changed in an update before applying it.

---

## 12. How it fits existing standards

| Standard | Relation |
|---|---|
| **1EdTech Common Cartridge / Thin CC** | The closest thing that exists: packaged course content for an LMS. Not used directly because its assessments are QTI items with correct answers (P1). Proposed: an export to Thin Common Cartridge whose items are LTI links back into the app, so an LMS can import the course outline. |
| **cmi5 / SCORM** | cmi5 packages a course for launch from an LMS with xAPI reporting. Proposed: an optional cmi5 wrapper, so an LMS that speaks cmi5 can launch a package. SCORM is not targeted. |
| **LTI 1.3** | How a college LMS launches the app for a section and receives the human grade (shared with the learner standard). |
| **1EdTech CASE** | Optional `align` links from objectives to competency frameworks. |
| **W3C ODRL** | Rights expression language. The `access` and `licence` blocks can be written as ODRL policies for anyone who needs machine-readable terms. |
| **SPDX** | Licence identifiers. |
| **PDF embedded files (ISO 32000)** | The book container. |
| **WebVTT** | Captions and transcripts. |
| **W3C Data Integrity, did:key, HPKE** | Signatures and key delivery, the same as the learner standard. |
| **EPUB 3** | Not a container here, but a source can be an EPUB with CFI locators instead of page numbers. |

---

## 13. Gap map

### Against the two paper samples (format 0.1)

| Needed | In the samples | Missing |
|---|---|---|
| Manifest: id, version, use, licence, authors, signature | `format`, `course: {id, title, author}` | Version, use, licence, keys, signature, languages |
| Key learning objectives | Rubric rows with `look_for` | **Objectives**, and links from activities and rubric rows to them |
| Media URLs | One local recording path for a counterpart's opening line | **A media list** with URLs, hashes, captions, licence, access |
| Media to manipulate | Slot boards and scored grids, `movable: true/false` | **A graphic with objects, overlapping elliptical regions and fill-in fields**; what position means; move recording; the required how-and-why explanation |
| Prompts | Graph asks, board slots, record prompts, counterpart beats | Fine as is |
| Counterparts | Clues, hidden graph, beats with listen-for points and reactions | A voice block (recorded or synthetic, with consent) and `played_by` (agent, person, scripted) |
| Locked parts | `show: locked` flags | **Real encryption and key delivery** (section 9); a flag alone is a request any app can ignore |
| Coaching | `opens_after_days`, `repeat`, `own_case: allowed` | Drops (update packages), sharing levels, client goals |
| College | `submit`, rubric | Source by hash for PDFs the instructor can't redistribute, integrity settings, reviewer key, LTI |

### Against the app (v0.1.47 on main)

- The app reads **no** package or YAML yet. Lenses are built in (`Framework.swift`).
- The buyer test (PR 46) plays one buyer from a graph and rules written in code (`BuyerCall.swift`). A counterpart file is what would replace that hard-coded buyer.
- Templates, objectives, media lists, locked parts and coaching drops don't exist yet.

---

## 14. Open questions for Kole

- **Q-P1 Name and extension.** "Course Package" and `.hlpkg` are placeholders. Since the format is open and not only for Hyper-Learning, would you like a neutral name?
- **Q-P2 Default container.** PDF with the package attached for books, and ZIP for everything else (proposed)? Or always ZIP, with the PDF inside?
- **Q-P3 Key servers for other authors.** Each author runs their own (open), or HCS offers a hosted key server other authors can use (possible revenue)? Or both?
- **Q-P4 Per-buyer marks.** OK to put a visible buyer name in locked author video, or tiny per-buyer wording differences in locked text, so leaks can be traced?
- **Q-P5 Coaching privacy default.** Client work is `private` by default, with the client choosing `summary` or `full` per activity (proposed). Right for your coaching?
- **Q-P6 Trusted builds for grading.** Should an instructor be able to accept hand-ins only from app builds signed by publishers they trust (for example HCS Studio), or must any conforming app be accepted?
- **Q-P7 Client goals.** In coaching, can clients add their own objectives alongside the coach's (proposed yes)?
- **Q-P8 Template authoring.** Would you build templates by exporting your PowerPoint slides as SVG and marking movable pieces in a small editor, or would you rather send the slides and have the app import them?
- **Q-P9 LMS.** Which LMS do your colleges use (Canvas, Moodle, Blackboard, D2L)? That decides whether LTI alone is enough or a Common Cartridge or cmi5 export is worth doing early.
- **Q-P10 Office highlight.** All three dashboards are always there. Should a package be allowed to highlight one, or should they always look equal?
- **Q-P11 Public examples.** The worked examples here are invented (a hospital handover course) so none of your private course material is in the public repo. OK to keep it that way until a course is released?
- **Q-P12 Six steps: required or default?** Every Hyper-Learning course uses your six steps. For other authors using the open format, should the six steps be required, or the default they may replace with their own pathway (drafted as the default)?
- **Q-P13 Unlock service.** The draft leaves purchase checking to a replaceable unlock service with a small ask-and-answer protocol, so your own commerce system can sit behind it for HCS books while other authors use theirs. What does your system need to receive and send back, so the protocol fits it without changes?
