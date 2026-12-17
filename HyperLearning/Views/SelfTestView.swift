import SwiftUI
import UIKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// AI self-test: runs a few tiny on-device prompts and shows exactly what came back,
/// including the full error, so we can tell why the model fails on a given Mac/simulator.
struct SelfTestView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var lines: [Line] = []
    @State private var running = false
    @State private var sawMissingModel = false

    struct Line: Identifiable {
        let id = UUID()
        let title: String
        let ok: Bool?
        let detail: String

        var icon: String {
            guard let ok else { return "info.circle" }
            return ok ? "checkmark.circle.fill" : "xmark.octagon.fill"
        }
        var color: Color {
            guard let ok else { return Theme.ink }
            return ok ? Theme.teal : Theme.coral
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Tap Run. Then tap Copy results and paste them into the chat.")
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.ink)
                    ForEach(lines) { line in
                        VStack(alignment: .leading, spacing: 6) {
                            Label(line.title, systemImage: line.icon)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(line.color)
                            Text(line.detail)
                                .font(.system(size: 14, design: .monospaced))
                                .foregroundStyle(Theme.ink)
                                .textSelection(.enabled)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
                    }
                    if running { ProgressView("Running…").padding(.top, 8) }
                }
                .padding(28)
            }
            .background(Theme.paper)
            .navigationTitle("AI self-test · \(AppVersion.label)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Copy results") { UIPasteboard.general.string = report }
                        .disabled(lines.isEmpty || running)
                    Button("Run") { Task { await run() } }
                        .disabled(running)
                        .bold()
                }
            }
        }
    }

    private var report: String {
        var parts: [String] = ["Hyper-Learning AI self-test, \(AppVersion.label)"]
        for line in lines {
            let mark: String
            if let ok = line.ok { mark = ok ? "PASS" : "FAIL" } else { mark = "-" }
            parts.append("[\(mark)] \(line.title)\n\(line.detail)")
        }
        return parts.joined(separator: "\n\n")
    }

    @MainActor
    private func run() async {
        running = true
        sawMissingModel = false
        lines = []
        #if targetEnvironment(simulator)
        let where_ = "Simulator"
        #else
        let where_ = ProcessInfo.processInfo.isMacCatalystApp ? "Mac (Catalyst)" : "Device"
        #endif
        lines.append(Line(title: "Where", ok: nil, detail: """
        \(where_), \(UIDevice.current.model), iPadOS \(UIDevice.current.systemVersion)
        Locale: \(Locale.current.identifier), preferred languages: \(Locale.preferredLanguages.prefix(3).joined(separator: ", "))
        """))

        #if canImport(FoundationModels)
        let availability = SystemLanguageModel.default.availability
        var isOn = false
        if case .available = availability { isOn = true }
        lines.append(Line(title: "Model availability", ok: isOn, detail: String(describing: availability)))

        await probe("1. Tiny prompt, default model",
                    model: SystemLanguageModel.default,
                    instructions: "Follow the request exactly.",
                    prompt: "Reply with the single word: ready")
        await probe("2. Tiny prompt, permissive guardrails",
                    model: SystemLanguageModel(guardrails: .permissiveContentTransformations),
                    instructions: "Follow the request exactly.",
                    prompt: "Reply with the single word: ready")
        await rulesCheck()
        if sawMissingModel {
            lines.append(Line(title: "What this means", ok: nil, detail: """
            This Simulator can't use Apple's on-device model. Apple Intelligence on the Mac is fine;
            the Simulator's iPadOS version doesn't match the model the Mac has.
            Try a newer simulator: Xcode → Settings → Components, install the newest iOS simulator,
            then pick an iPad with that version in the device menu and press ⌘R.
            """))
        }
        #else
        lines.append(Line(title: "Foundation Models", ok: false, detail: "Not in this SDK build."))
        #endif
        running = false
    }

    #if canImport(FoundationModels)
    @MainActor
    private func probe(_ title: String, model: SystemLanguageModel, instructions: String, prompt: String) async {
        let start = Date()
        do {
            let session = LanguageModelSession(model: model, instructions: instructions)
            let out = try await session.respond(to: prompt).content
            let secs = String(format: "%.1f", Date().timeIntervalSince(start))
            lines.append(Line(title: title, ok: true, detail: "(\(secs) s) \(out)"))
        } catch {
            if AITasks.missingModelFiles(error) { sawMissingModel = true }
            lines.append(Line(title: title, ok: false, detail: Self.describe(error)))
        }
    }

    /// The rules self-test (rules doc, "How the app enforces the rules"): fixed cases from an invented text
    /// (a café owner, not in any PDF and not in the model's examples), run through the real rules and checks.
    /// PASS means the model's answer got through every check; FAIL means the app would fall back to plain wording.
    @MainActor
    /// Two invented pages (never the test PDF) through every lens, and six connections.
    /// Two pages so the rules are scored overall, not tuned to one set of answers.
    private func rulesCheck() async {
        let pages: [(name: String, sentences: [String])] = [
            ("Café", [
                "The café had been open for three years when the landlord doubled the rent.",
                "I felt trapped, because every option meant letting someone on my team go.",
                "Our three baristas decided together to cut hours rather than lose a person.",
                "We tracked returning customers each week, and that number told us we were on the right path.",
                "First we listened to the regulars, then we changed the menu, and last we moved the opening hours.",
                "The whole street was struggling because a new office park drew people away."
            ]),
            ("Garden", [
                "The community garden grew on an empty lot behind the library for almost ten years.",
                "I was worried, because the city planned to sell the lot to a developer.",
                "Our gardeners agreed to open the gates every weekend so neighbours could see the beds.",
                "We counted visitors at the gate, and the rising numbers showed us the council was paying attention.",
                "First we held a picnic, then we wrote to the council, and finally we filled the public hearing.",
                "Rising land prices across the city put every open space under pressure."
            ])
        ]
        let steps = Framework.empathicSenseMaking.steps
        var passed = 0, total = 0, readable = 0, lensTotal = 0
        for page in pages {
            var picked: Set<String> = []          // each lens looks for its own example on the page
            for step in steps {
                guard let question = step.prompts.first?.text else { continue }
                total += 1
                lensTotal += 1
                let title = "\(page.name), lens #\(step.number) page line"
                let start = Date()
                let result = await AITasks.shared.pageLine(question: question, lens: step, sentences: page.sentences, avoid: picked)
                let secs = String(format: "%.1f", Date().timeIntervalSince(start))
                switch result {
                case .line(let line, let sentence):
                    picked.insert(sentence)
                    passed += 1
                    readable += 1
                    lines.append(Line(title: title, ok: true, detail: "(\(secs) s) \(line)\nfrom: \(sentence)"))
                case .quote(let sentence, let rejected, let why, let voiced):
                    picked.insert(sentence)
                    if voiced != nil { readable += 1 }
                    let shown = voiced.map { "app's line shown instead: \($0)" } ?? "quote shown instead: \(sentence)"
                    lines.append(Line(title: title, ok: false,
                                      detail: "(\(secs) s) rejected because it \(why):\n\(rejected)\n\(shown)"))
                case .quoteStands(let sentence):
                    picked.insert(sentence)
                    passed += 1
                    readable += 1
                    lines.append(Line(title: title, ok: true, detail: "(\(secs) s) no author or team in the sentence, so the quote stands on its own:\n\(sentence)"))
                case .nothingFits:
                    lines.append(Line(title: title, ok: false, detail: "(\(secs) s) the model said nothing fits"))
                case .failed(let why):
                    lines.append(Line(title: title, ok: false, detail: why))
                }
            }
        }
        let facts = [
            LinkFact(from: "the rent doubled", to: "you felt trapped", effect: .raises, strength: .high, feeling: .fear, value: nil),
            LinkFact(from: "the team decided together", to: "someone had to go", effect: .lowers, strength: .medium, feeling: nil,
                     value: FoundationTag(.benevolence, upholds: true)),
            LinkFact(from: "listening to the regulars", to: "a better menu", effect: .raises, strength: .low, feeling: .trust, value: nil),
            LinkFact(from: "the city planned to sell the lot", to: "you were worried", effect: .raises, strength: .high,
                     feeling: .anticipation, value: nil),
            LinkFact(from: "filling the public hearing", to: "the sale going ahead", effect: .lowers, strength: .medium, feeling: nil,
                     value: FoundationTag(.universalism, upholds: true)),
            LinkFact(from: "counting visitors", to: "the council paying attention", effect: .raises, strength: .low, feeling: .joy,
                     value: nil)
        ]
        for (i, f) in facts.enumerated() {
            total += 1
            let start = Date()
            let out = await AITasks.shared.linkSentenceDetail(f)
            let secs = String(format: "%.1f", Date().timeIntervalSince(start))
            if out.sentence != nil { passed += 1 }
            let detail = out.sentence.map { "(\(secs) s) \($0)" }
                ?? "(\(secs) s) rejected because it \(out.why):\n\(out.raw)\nplain wording instead: \(NovaWalker.templateLink(f))"
            lines.append(Line(title: "Connection \(i + 1) in Zu-zu's words", ok: out.sentence != nil, detail: detail))
        }
        lines.append(Line(title: "Rules score", ok: passed * 3 >= total * 2, detail: "\(passed) of \(total) answers passed every check."))
        lines.append(Line(title: "Readable page lines", ok: readable * 3 >= lensTotal * 2,
                          detail: "\(readable) of \(lensTotal) page lines read well (the model's line, or the app's own when it failed)."))
    }

    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        var parts: [String] = [
            "type: \(type(of: error))",
            "case: \(String(reflecting: error))",
            "domain/code: \(ns.domain) \(ns.code)"
        ]
        if let le = error as? LocalizedError {
            if let d = le.errorDescription { parts.append("description: \(d)") }
            if let r = le.failureReason { parts.append("reason: \(r)") }
            if let s = le.recoverySuggestion { parts.append("suggestion: \(s)") }
        }
        if !ns.userInfo.isEmpty { parts.append("userInfo: \(ns.userInfo)") }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            parts.append("underlying: \(underlying.domain) \(underlying.code) \(underlying.localizedDescription)")
        }
        return parts.joined(separator: "\n")
    }
    #endif
}
