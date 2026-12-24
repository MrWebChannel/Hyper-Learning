import SwiftUI
import SwiftData

@main
struct HyperLearningApp: App {
    let container: ModelContainer = HyperLearningApp.makeContainer()
    @State private var showSplash = true

    init() { AppFonts.register() }

    var body: some Scene {
        WindowGroup {
            ZStack {
                AppShell()
                if showSplash {
                    SplashView { withAnimation(.easeInOut(duration: 0.4)) { showSplash = false } }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
        }
        .modelContainer(container)
    }

    /// Opens the store. If an older test build left a store this version can't open,
    /// it starts a fresh store instead of crashing, and keeps the old one beside it (never deletes a learner's work).
    static func makeContainer() -> ModelContainer {
        let schema = Schema([BookRecord.self, CardRecord.self, ArrowRecord.self, EventRecord.self, SessionRecord.self, SelfCardRecord.self, StoryRecord.self, MirrorLinkRecord.self, BridgeRecord.self, QuestionnaireRunRecord.self, TakeRecord.self, CourseRecord.self, MirrorLookRecord.self, MirrorPlacementRecord.self, MyMirrorRecord.self, ScriptRecord.self, PromptRecord.self, MediaRecord.self, BoardRecord.self, ArrangementRecord.self, ClientRecord.self, ParcelRecord.self])
        let config = ModelConfiguration("HyperLearning", schema: schema)
        if let c = try? ModelContainer(for: schema, configurations: [config]) { return c }
        let base = config.url
        let stamp = Int(Date().timeIntervalSince1970)
        for suffix in ["", "-shm", "-wal"] {
            try? FileManager.default.moveItem(at: URL(fileURLWithPath: base.path + suffix),
                                              to: URL(fileURLWithPath: base.path + ".old-\(stamp)" + suffix))
        }
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not open the SwiftData store: \(error)")
        }
    }
}
