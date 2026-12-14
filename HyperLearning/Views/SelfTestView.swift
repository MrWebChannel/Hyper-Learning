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
        await probe("3. Rewrite one lens question for a passage",
                    model: SystemLanguageModel.default,
                    instructions: """
                    You rewrite a reflection question so it refers to the passage given. \
                    Keep the question's intent and keep it about the reader's own feelings and experience. \
                    Reply with one question only.
                    """,
                    prompt: """
                    Question: How do you feel about the (situation): job, environment, project?

                    Passage: A manager holds an exit interview with an employee who is leaving after a hard year. \
                    The employee says the team stopped listening and that feedback only flowed one way.
                    """)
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
