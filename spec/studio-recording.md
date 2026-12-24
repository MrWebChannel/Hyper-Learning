# Studio recording: Stand & Deliver takes (as built, v0.1.38)

Kole, 2026-12-17 (v7 mock-ups on Miro). Everything runs on the Mac (Mac Catalyst), no cloud.

## Decisions built
- **Camera (changed v0.1.41, Kole 2026-12-17):** the iPhone-only rule is dropped for now (an iPhone app waits for the LLC). Any camera works: an iPhone via Continuity Camera first (it only appeared for Kole over a USB cable), then a USB webcam, then the Mac's own camera, with a picker before the take. The live preview is mirrored like a selfie (the recording is not), there is a Wider/Closer zoom when the camera supports it, Center Stage when the camera offers it, and the frame follows the camera's orientation (RotationCoordinator). On Mac Catalyst a USB webcam reports itself as "built-in wide angle".
- **Standard wide video, 2 minutes, visible countdown** (16:9 since v0.1.48, when Kole made this a desktop app; earlier takes are vertical). Every frame is centre-cropped to 16:9 and written at 1280 x 720 (H.264 + AAC .mov) in `Application Support/Takes/`.
- **No retakes.** Each new take of a story takes the next unused **perspective**: as yourself, as the author, as someone who disagrees, as one of the people in it, as you ten years from now. After all five, the least-used one comes back with a note. The connection shown also rotates to one no earlier take of that book used (the story's own "if I..., then..." link first).
- **Prompts burned into the lower third**, in every copy. Cue words on a transparent banner; a touch expands the fuller prompt (the learner's own beat notes plus the graph relationship with pages). Every expand is logged. The same SwiftUI view draws the banner on screen and, via `ImageRenderer`, into each frame.
- **The graph relationship** being discussed sits above the banner ("Lack of process  raises  Emotional responses  · p. 4").
- **Take flow.** Random surprise opener (raise left / right / both hands and say your name), checked with Vision body pose; then Situation → Obstacle → Change → Outcome as cue words (the acronym is never shown); Zu-zu's curveball at a random moment (45–80 s) about one of the learner's weakest connections; a mid-take gesture (65–105 s): "Show with your hands how big that gap felt". Zu-zu speaks the opener, the curveball and the gesture.
- **Advance:** a sideways **hand swipe** (Vision; one hand above its elbow travels 22% of the picture's height within 0.6 s, 1.2 s cooldown). Fallbacks: the Next cue button, the space bar, and Switch Control (the button is an ordinary accessible control). **Silence never advances anything.** Swipes are ignored during the opener and the gesture prompt.
- **Pose points only.** Wrists, elbows, shoulders and neck, about 5 a second. No face points are ever kept.
- **Timing log.** Each prompt row: time shown, reaction (voice onset after a short quiet, or the gesture seen), expanded, gesture seen, how it was advanced. Plus every raw event.
- **Signed.** P-256 signature over the take's manifest (video SHA-256, log, pose points, perspective, connection, camera, duration). The key is a file in the app's folder for now; it moves to the Keychain / Secure Enclave once the app is signed by HCS Studio LLC. `take_recorded` and `take_transcribed` also go into the hash-chained event log.
- **Transcript** after the take, on device: SpeechAnalyzer / SpeechTranscriber (macOS 26), falling back to the on-device SFSpeechRecognizer. Never a server.
- **Review:** the video with its burn-in, the timing log, the transcript with "p. N" chips where a phrase matches a thought (shared content words), signature check, Share video. No retake button.

## Scripts (v0.1.53)
- A take can follow the learner's own script. The surprise opener always comes first and the random mid-take gesture still comes. Zu-zu's question comes where the script puts it, or at a random moment if the script leaves it out.
- A clip plays through the speakers during the take, so the microphone picks it up. A video clip's picture is on screen only, not in the recording. The clip's end, or its question, moves to the next cue; silence still never does.
- `TakeRecord.scriptId` says which script was used. It isn't in the signed manifest; the log's rows show what was asked.

## Files
`Model/TakeRecord.swift`, `Engine/TakePlan.swift`, `Engine/TakeDirector.swift`, `Engine/TakeCamera.swift`, `Engine/GestureWatcher.swift`, `Engine/TakeProcessing.swift`, `Views/TakeRecorderView.swift`, `Views/TakeReviewView.swift`. Camera Info.plist keys are in `Config/HyperLearning-Info.plist` (merged via `INFOPLIST_FILE` in `Config/Platforms.xcconfig`), so the project file is unchanged.

## Not yet
- "Over many takes, push similar ideas together" (consilience across takes) and the Office's Story lane.
- Course package upload; phone walk-and-talk recorder.
- Rotation handling if the iPhone is mounted upright (frames are centre-cropped whatever arrives).
