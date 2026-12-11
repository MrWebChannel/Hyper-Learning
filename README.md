# Hyper-Learning

> "We perceive, encode, store, retrieve, but to learn is to link."

Hyper-Learning is a Socratic learning app for iPad. The learner reads a PDF and teaches **Nova**, a teachable agent whose whole brain is the learner's own graph of cards and arrows built from that PDF. Nova answers only by following the learner's arrows, so when Nova gets something wrong, the graph is wrong, and fixing the graph is how the learner learns.

The app never quizzes facts or keeps answer-key graphs. Instead it asks one Socratic question at a time, on the "bridges" between what the book says and what the learner values, believes and is interested in.

## Status

Design only. There is no app code yet. The single source of truth for the design is [`spec/domain-model.md`](spec/domain-model.md) (v0.2).

## Decisions so far

- **Platform:** iPad only, SwiftUI, iPadOS 26. Built and run in Xcode on a Mac.
- **AI:** on-device only (Apple Foundation Models). The AI only words Nova's walk, drafts one question or finds a page; a fixed session rulebook stops it from lecturing.
- **Storage:** SwiftData (flat models) for the learner's live, private state (graphs, edits, self graph); YAML for authored, shareable content (frameworks and scenarios). GRDB is the fallback if SwiftData gets in the way.
- **PDFs:** the app keeps only a page index to find and show passages. It never stores a graph derived from the PDF.

## The 6 S's

The learning path, and the app's main navigation: Sense-Making, Scripting, Scenarios, Simulations, Stand & Deliver, Scaling. The MVP starts with Sense-Making and the Nova teaching loop.
