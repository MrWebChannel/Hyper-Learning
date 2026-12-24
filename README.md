# Hyper-Learning

> "We perceive, encode, store, retrieve, but to learn is to link."

Hyper-Learning is a Socratic learning app for iPad. The learner reads a PDF and teaches **Zu-zu** (Sumerian for "to teach"; formerly called Nova), a teachable agent whose whole brain is the learner's own graph of cards and arrows built from that PDF. Zu-zu answers only by following the learner's arrows, so when Zu-zu gets something wrong, the graph is wrong, and fixing the graph is how the learner learns.

The app never quizzes facts or keeps answer-key graphs. Instead it asks one Socratic question at a time, on the "bridges" between what the book says and what the learner values, believes and is interested in.

## Status

First playable slice (v0.1): open a PDF beside your graph, answer Kole's Empathic Sense Making questions (by typing or holding the mic), build cards and arrows, have Zu-zu play the graph aloud and stop at gaps, press Play to run "what happens if", and compare with the PDF page. The design's source of truth is [`spec/domain-model.md`](spec/domain-model.md) (v0.2).

## Version

The splash screen and the Library show the version, e.g. **v0.1.22 (build 22)**. Every pull request bumps it (`MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `Config/Version.xcconfig`, not in the Xcode project file, so your signing team setting never clashes with Pull), so you can check you're running the latest build.

## Run it in the iPad Simulator

You need a Mac with **Xcode 26** (free on the Mac App Store). Steps:

1. **Install the iPad simulator, once.** Open Xcode. If it asks to install components, say yes. Then go to **Xcode → Settings… → Components** and make sure **iOS 26** (it covers iPadOS) shows as installed; if it shows **Get**, click it and wait.
2. **Get the code (first time only).** In Xcode choose **Integrate → Clone…** (or **Clone Git Repository…** on the welcome window), pick **mrwebchannel/hyper-learning** (or paste `https://github.com/mrwebchannel/hyper-learning.git`), click **Clone**, choose where to save it, and open **HyperLearning.xcodeproj** when it asks. After that, whenever a pull request is merged, choose **Integrate → Pull…** in Xcode to get the new code.
3. **Pick an iPad.** At the top of the Xcode window, in the middle, you'll see **HyperLearning ›** followed by a device name. Click the device name and choose an iPad under **iOS Simulators**, for example **iPad Air 11-inch (M3)** or **iPad Pro 13-inch (M4)**.
4. **Run.** Press **⌘R** (or the ▶ button at the top left). The first build takes a minute or two. The Simulator opens and the app launches.
5. **Turn it sideways.** In the Simulator press **⌘→** (Device → Rotate Right). The app is designed for landscape.
6. **Add the PDF.** In the Library, click **Add a course or PDF** and choose **Add the sample PDF (5-E paper)**, then **Play the graph** or **Open in the Workshop**: the 5-E paper is bundled. To add any other PDF: drag the PDF file from Finder onto the Simulator window, choose **On My iPad** in the Files sheet and tap **Save**. Then in the app tap **Add a course or PDF → Import a PDF…**, tap **Browse**, then **On My iPad**, and pick the file.

**If something goes wrong**
- *"Signing for HyperLearning requires a development team"*: click **HyperLearning** at the top of the left sidebar, then the **HyperLearning** target, then **Signing & Capabilities**, and choose your name (Personal Team) under **Team**. The simulator normally doesn't need this; a real iPad does.
- *No iPads in the device list*: repeat step 1.
- *Build errors*: copy the red error text from Xcode's left sidebar (the ⚠︎ tab) and send it to Claude.

**Questions and the PDF.** Every question shows a sentence quoted from the page you are reading, picked for that lens (no AI needed). Questions with a blank, like "How do you feel about (the situation)?", also get the blank filled with a phrase from the page by Apple's on-device model; a small status line says whether it was filled, and from which page. For the Simulator, the model needs Apple Intelligence turned on on the Mac (System Settings → Apple Intelligence & Siri).

**On-device AI.** Zu-zu uses Apple Foundation Models when Apple Intelligence is on (on the Mac for the Simulator, or on the iPad). When it is off, Zu-zu's panel says "On-device AI off: using templates" and everything still works with plain template wording. No data leaves the device.

## Try it in five minutes (with the 5-E paper)

1. Read page 4. Tap **Card** and make "Acknowledge stressors" (cite p. 4). Make "Trust" (p. 5), "Asking for help" (p. 6) and "Fear".
2. Select "Acknowledge stressors", tap **Draw an arrow from here**, then tap "Trust". In the panel on the right set **Raises, High**. Draw "Trust → Asking for help" (Raises, Medium) and "Fear → Trust" (Lowers, Medium).
3. Select "Acknowledge stressors" and tap **Zu-zu, play from here**. Zu-zu walks your arrows aloud and gets stuck at "Asking for help", because nothing comes out of it. Zu-zu asks you one question. Answer it, fix the graph (or tap **It ends there**), then **Test again**.
4. Select "Fear" and tap **Goes up**. Watch the meters drain and fill beat by beat. Zu-zu shows the page that best matches the outcome; say whether the book agrees. If it disagrees, Zu-zu asks one question and you repair an arrow.

## What's in the first slice

| Spec piece | Where |
|---|---|
| Library and PDF import (PDFKit), sample PDF | `Views/LibraryView.swift`, `PDF/PDFStore.swift` |
| Kole's Empathic Sense Making questions (five lenses, lens map, slots filled from the PDF page on device) | `Model/Framework.swift`, lens bar in `Views/WorkspaceView.swift`, `AI/AITasks.swift` |
| Courses: shelves, course page, course editor, knowledge domains | `Model/Course.swift`, `Views/LibraryView.swift`, `Views/CoursePage.swift`, `Engine/KnowledgeMap.swift` |
| The six steps and a section's tasks and mastery | `Model/LearningStep.swift`, `Views/SectionPage.swift` |
| The look shared by every room: typefaces, header, course switcher, buttons, chips, scale | `Views/MockupKit.swift`, `Views/Theme.swift`, `Resources/Fonts` |
| The Mirror's 16 mirrors, your looks in them, and mirrors you make | `Model/Mirrors.swift`, `Model/MirrorRecords.swift`, `Views/MirrorRoom.swift`, `Views/OpenMirror.swift` |
| Studio scripts, prompt catalogue and builder, clips | `Model/Scripts.swift`, `Engine/MediaStore.swift`, `Views/ScriptsTab.swift`, `Views/PromptsTab.swift`, `Views/MediaTab.swift` |
| Hold-to-talk voice answers (on-device speech) | `AI/VoiceInput.swift` |
| Cards and arrows: raises/lowers, low/med/high, page, Plutchik feeling; hunches dashed, page-backed solid | `Views/GraphCanvas.swift`, `Views/InspectorPanel.swift` |
| SwiftData kept flat (arrows store card ids) | `Model/Records.swift` |
| Zu-zu's walk (strongest arrow first, 4 beats, stops at dead ends and loops), on-device voice | `Engine/NovaWalker.swift`, `AI/NovaVoice.swift` (code names still say Nova; the display name is `Agent.name`) |
| Simulation: fuzzy cognitive map pulse, settles / swings / runs away, then page check | `Engine/Simulator.swift`, `PDF/PageFinder.swift` |
| Session rulebook: build → test Zu-zu → find the break → one question → repair → reflect | `Engine/Workspace.swift` |
| Bounded on-device AI (word the walk, draft ONE question, match a question to a card) with template fallback and output checks | `AI/AITasks.swift` |
| Hash-chained event log | `Engine/EventLog.swift` (toolbar → Event log) |

Not in this slice yet: the self graph and bridges, scenarios, crystal arrows (recalls), reviews, before-session confidence, YAML loading (the lenses are built in for now), video and sharing.

## Decisions so far

- **Platform:** iPad only, SwiftUI, iPadOS 26. Built and run in Xcode on a Mac.
- **AI:** on-device only (Apple Foundation Models). The AI only words Zu-zu's walk, drafts one question or finds a page; a fixed session rulebook stops it from lecturing.
- **Storage:** SwiftData (flat models) for the learner's live, private state (graphs, edits, self graph); YAML for authored, shareable content (frameworks and scenarios). GRDB is the fallback if SwiftData gets in the way.
- **PDFs:** the app keeps only a page index to find and show passages. It never stores a graph derived from the PDF.

## The six steps

Sense-Making, Scripting, Scenarios, Simulations, Scoping, Scaling. They run along the top of each course section and each PDF's page in the Library; click one to read what it means. A section's page lists the tasks in each step and the mastery you've handed in work for. The first two are counted from your own work (thoughts, connections, tests of Zu-zu, takes). The other four open in later builds.

## Courses

In the Library, choose **Add a course or PDF → New course…**: name it, list its knowledge domains and sections, and pick its PDFs. **Try the sample course** makes one around the bundled 5-E paper. Choose a course at the top right and the Library, Workshop, Studio and the Office dashboards show only that course. The Mirror stays whole, because it is about you, not a course. Deleting a course keeps its PDFs and your work.

## The Mirror

Sixteen mirrors for the same thoughts, from the Lotus to the Force field. Open one, drag thoughts in or write new ones, answer Zu-zu's question, then **Keep this look**. You can make your own mirror too. Your thoughts are never copied: one thought can sit in several mirrors.

## The Studio

**Stories** is where you write what happened. **Scripts** puts a story's take in order: prompts, clips, gestures and Zu-zu's question, with times (a take still stops at 2:00). **Prompts** has a catalogue and a builder; `___` is a blank, filled from your graph or your mirrors when a take starts. **Media** holds audio and video from a file (copied into the app) or a direct https link (streamed, not copied). A clip can stop at any second and ask a question.

## Run on your Mac (no developer account needed)

The iPad Simulator can't use Apple's on-device model, but a Mac with Apple Intelligence can. The app also builds as a Mac app (Mac Catalyst), signed to run locally:

1. In Xcode's device menu at the top (where it says iPad Pro…), choose **My Mac (Mac Catalyst)**.
2. Press ⌘R. The app opens in its own Mac window.
3. If macOS asks for microphone or speech access, allow it to use voice input.

## Run on a real iPad (free Apple ID)

On-device AI (Apple Foundation Models) needs a device with Apple Intelligence, such as an M1 iPad or later on iPadOS 26.

1. On the iPad: Settings → Apple Intelligence & Siri → turn it on and wait for the download to finish.
2. Plug the iPad into the Mac with a cable, unlock it, and tap **Trust**.
3. In Xcode: click the **HyperLearning** project (blue icon, top left) → target **HyperLearning** → **Signing & Capabilities** → keep "Automatically manage signing" on → **Team**: choose your Personal Team (or Add an Account… and sign in with your Apple ID).
4. If Xcode says the bundle identifier isn't available, add something to it, e.g. `com.mrwebchannel.HyperLearning.kole`.
5. On the iPad: Settings → Privacy & Security → **Developer Mode** → on, then restart the iPad when it asks.
6. In Xcode's device menu at the top, pick your iPad, then press ⌘R. The first time, Xcode may spend a few minutes preparing the iPad.
7. If the iPad says "Untrusted Developer": Settings → General → VPN & Device Management → your Apple ID → **Trust**, then ⌘R again.

With a free Apple ID the app stops opening after 7 days. Press ⌘R again to reinstall it.

## Zu-zu's voice

Pick it from the voice menu beside Zu-zu (it shows the voice's name). Everything runs on the Mac.

- **Kokoro · Heart**: a neural voice (Kokoro-82M, Apache-2.0, run through the FluidAudio Swift package, Apache-2.0). The first time you pick it, about 150 MB downloads once from Hugging Face; until then Zu-zu uses the Mac voice.
- **Your Personal Voice**: make one in System Settings → Accessibility → Personal Voice and turn on "Allow applications to request to use", then choose "Use my Personal Voice…" in the menu. If you just allowed it, quit and reopen the app.
- **Mac voices**: Premium and Enhanced English voices first. Download more in System Settings → Accessibility → Spoken Content → System Voice → Manage Voices.

The first build after this change fetches the FluidAudio package, which takes a minute.

## Buyer test

In the Library, choose **Tests → Buyer test**. It answers three questions before we build courses with a buyer: does the on-device AI hear the right point, how long does each answer take, and do two voices sound good enough? Marcus and his kitchens are made up.

1. **Zu-zu calls**: Zu-zu says only what is on its board. Load "Board with a gap" to see the call break.
2. **You call**: hold the mic (or type), fix any wrong words, then press Say it. Mark whether Marcus heard you right.
3. **Self-test**: plays both voices and scores 20 lines. Press Copy results and paste them into the chat.

The green wave is the caller and the blue wave is Marcus; each draws the sound you are hearing. A third voice, the **Guide** (amber), reads the instructions between lines, so they don't sound like part of the call. **Skip the instruction** cuts it short, and **Spoken instructions** turns it off. **Neural voices** (Kokoro) are on by default, and the first call waits while they download. The name beside each wave is the voice that was really used, so you can tell when a Mac voice stepped in.

When you call, **Hands-free** opens the microphone on your turn and sends your line after a quiet moment (2.5 seconds, or your choice). It waits twice as long when you stop on a word like "and" or "because". **Let me think** stops the clock, **Done** (Return) sends at once, and **Fix the words** lets you correct a mishearing. Turn Hands-free off to hold the mic and talk as before.
