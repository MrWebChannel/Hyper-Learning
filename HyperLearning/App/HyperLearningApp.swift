import SwiftUI
import SwiftData

@main
struct HyperLearningApp: App {
    let container: ModelContainer = HyperLearningApp.makeContainer()
    @State private var showSplash = true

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
    /// it starts a fresh store instead of crashing (fine while there is no real learner data yet).
    static func makeContainer() -> ModelContainer {
        let schema = Schema([BookRecord.self, CardRecord.self, ArrowRecord.self, EventRecord.self, SessionRecord.self, SelfCardRecord.self, StoryRecord.self, MirrorLinkRecord.self, BridgeRecord.self, QuestionnaireRunRecord.self, TakeRecord.self])
        let config = ModelConfiguration("HyperLearning", schema: schema)
        if let c = try? ModelContainer(for: schema, configurations: [config]) { return c }
        let base = config.url
        for suffix in ["", "-shm", "-wal"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: base.path + suffix))
        }
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not open the SwiftData store: \(error)")
        }
    }
}
