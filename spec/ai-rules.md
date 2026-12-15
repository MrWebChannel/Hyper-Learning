# Rules for the on-device AI (v0.1.25)

Vocabulary: each node is a **thought** (a belief), each arrow is a **connection** (it carries a push, a strength, values and a feeling). Code identifiers still say card/arrow.

The model never writes freely. Each job is a small choice plus a short typed answer (`@Generable`), with greedy sampling, and the app checks every answer before anyone sees or hears it. A failed check falls back to plain wording. Every example the model sees comes from an invented text (a hospital night shift), never from a learner's PDF.

## Lens question card (`AITasks.pageLine`, `AIRules.swift`)

1. Kole's question is never edited. It is also what Zu-zu reads aloud.
2. The page is an example, not a second subject: one "On this page" line, third person, starting "The author", never "you".
3. The model is told what the lens looks for (`FrameworkStep.looksFor`).
4. Only real sentences are quoted or offered (`PageFinder.isRealSentence`): 8+ words, a full stop, no title, name, course, heading or citation lines.
5. Step 1 picks one numbered sentence (or none). Step 2 writes the line from that sentence. Checks: starts "The author", 25ish words max, no you/I/my/we, no question, reuses 2+ key words of the sentence, no words from the invented examples.
6. "The team…" is also accepted when the author's sentence was about their team (we/our). "The author faced…" and "The team faced…" are padding, except for the stages lens.
7. When a line fails a check, the app shows its own third-person version of the sentence ("I felt trapped…" becomes "The author felt trapped…") as the On this page line, if the sentence had a first person to swap. Otherwise the quote stands alone.

## Zu-zu's walk (`AITasks.linkSentence`, `NovaWalker`)

1. The app picks the order. Workshop: follow connections from thoughts nothing points into; where paths meet, finish both first (`understandingOrder`). Library: thoughts first to last created, thoughts only.
2. Zu-zu opens with "I understand so far".
3. One sentence per connection. The model first picks the kind of link (causes, teaches, justifies, makes possible, protects against, undermines), then writes only the push. Values and feelings are added by the app (`NovaWalker.valueAndFeeling`), never by the model. Checks: the kind agrees with the push, a weakening connection uses weakening words (and a strengthening one doesn't), both thoughts' words are there (rough stems, so moved = moving), no reasons or feelings, no I/me/my, no question, at most 30 words, at most 2 new words.
4. The learner's "I" becomes "you" in code before the model sees it (`NovaWalker.spoken`).
5. The app adds the joins ("Also,", "On the other side,", "In turn,"), the value meeting line when two paths with different values meet, and the closing line about where Zu-zu is stuck.

The AI self-test in the Library runs two invented pages (a café and a community garden) through every lens and six connections through these rules. It shows the rules score and how many page lines read well, counting the app's own fallback lines.
