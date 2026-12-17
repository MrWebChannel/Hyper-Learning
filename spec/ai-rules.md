# Rules for the on-device AI (v0.1.25)

Vocabulary: each node is a **thought** (a belief), each arrow is a **connection** (it carries a push, a strength, values and a feeling). Code identifiers still say card/arrow.

The model never writes freely. Each job is a small choice plus a short typed answer (`@Generable`), with greedy sampling, and the app checks every answer before anyone sees or hears it. A failed check falls back to plain wording. Every example the model sees comes from an invented text (a hospital night shift), never from a learner's PDF.

## Lens question card (`AITasks.pageLine`, `AIRules.swift`)

1. Kole's question is never edited. It is also what Zu-zu reads aloud.
2. The page is an example, not a second subject: one "On this page" line, third person, starting "The author", never "you".
3. The model is told what the lens looks for (`FrameworkStep.looksFor`).
4. Only real sentences are quoted or offered (`PageFinder.isRealSentence`): 8+ words, a full stop, no title, name, course, heading or citation lines.
5. Step 1 picks one numbered sentence (or none). Step 2 fills labelled pieces from that sentence (`PageSlots`): who (only "the author" or "the team"), action, reason, result. The app builds the line from a frame for the lens (`buildPageLine`):
   - Feelings (Dervin): "{who} {action}, because {reason}." or "Because {reason}, {who} {action}."
   - Group (Weick): "{who} {action}, so {result}."
   - Evidence (Russell): "{who} {action}, and it showed {result}."
   - Steps (Klein): "{who} {action}."
   - Systems (Snowden): "{reason}, so {who} {action}."
6. Checks are per piece, not on the whole line (Kole, v0.1.29: give the phrasing some bandwidth). Each piece keeps a word of the sentence, adds at most 3 words of its own, uses no you/I/my/we, and is no question. The action opens with the sentence's own verb (or a plain lens verb such as felt, decided, tracked, went), so filler like "faced" can't creep in. No words from the invented examples.
   The joining word comes from the sentence when it has one ("rather than", "so that"…), so a reason reads "…to cut hours rather than lose a person".
7. When the pieces fail a check, the app shows its own third-person version of the sentence ("I felt trapped…" becomes "The author felt trapped…") as the On this page line, if the sentence had a first person to swap. Otherwise the quote stands alone.

## Zu-zu's walk (`AITasks.linkSentence`, `NovaWalker`)

1. The app picks the order. Workshop: follow connections from thoughts nothing points into; where paths meet, finish both first (`understandingOrder`). Library: thoughts first to last created, thoughts only.
2. Zu-zu opens with "I understand so far".
3. One sentence per connection, built by the app as "from + verb + to" (`LinkSlots`, `buildLink`). The model picks the kind of link (causes, teaches, justifies, makes possible, protects against, undermines), rewrites each belief as a phrase that fits ("the shift ran short" becomes "the shift running short"), and picks a verb from a fixed list: leads to, makes more likely, helps, makes possible (strengthens); cuts down, makes less likely, works against, protects against (weakens). The app adds the strength ("strongly", "much more likely"), the value and the feeling (`NovaWalker.valueAndFeeling`). When the second belief is a whole clause, the learner's own words are kept: "makes it much more likely that you felt trapped". "Helps" reads "helps lead to". Checks: the verb agrees with the push (the kind label is not checked); each phrase keeps at least half of its belief's words (rough stems, so worried = worry), adds at most 3 words, has no reasons, feelings or I/me/my. If it fails, the plain wording reads "Because the city planned to sell the lot, you were worried." for clause-shaped thoughts.
4. The learner's "I" becomes "you" in code before the model sees it (`NovaWalker.spoken`).
5. The app adds the joins ("Also,", "On the other side,", "In turn,"), the value meeting line when two paths with different values meet, and the closing line about where Zu-zu is stuck.

The AI self-test in the Library runs two invented pages (a café and a community garden) through every lens and six connections through these rules. It shows the rules score and how many page lines read well, counting the app's own fallback lines.
