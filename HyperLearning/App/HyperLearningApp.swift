import SwiftUI
import SwiftData

@main
struct HyperLearningApp: App {
    var body: some Scene {
        WindowGroup {
            LibraryView()
        }
        .modelContainer(for: [BookRecord.self, CardRecord.self, ArrowRecord.self, EventRecord.self])
    }
}
