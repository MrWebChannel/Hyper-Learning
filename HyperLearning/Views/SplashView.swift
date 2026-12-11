import SwiftUI

enum AppVersion {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?" }
    /// e.g. "v0.1.4 (build 4)". Bumped with every pull request so you can tell which build is running.
    static var label: String { "v\(version) (build \(build))" }
}

/// Shown for about two seconds at launch (tap to skip), with the version large so builds can be told apart.
struct SplashView: View {
    var onDone: () -> Void
    @State private var appear = false

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            VStack(spacing: 26) {
                NovaFace(size: 120)
                    .scaleEffect(appear ? 1 : 0.85)
                Text("Hyper-Learning")
                    .font(Theme.serif(64))
                    .foregroundStyle(Theme.ink)
                Text("“We perceive, encode, store, retrieve, but to learn is to link.”")
                    .font(.system(size: 22).italic())
                    .foregroundStyle(Theme.ink.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 60)
                VStack(spacing: 4) {
                    Text("Version \(AppVersion.version)")
                        .font(.system(size: 40, weight: .heavy).monospacedDigit())
                    Text("Build \(AppVersion.build)")
                        .font(.system(size: 28, weight: .bold).monospacedDigit())
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 36).padding(.vertical, 18)
                .background(RoundedRectangle(cornerRadius: 22).fill(Theme.ink))
            }
            .opacity(appear ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { onDone() }
        .task {
            withAnimation(.easeOut(duration: 0.4)) { appear = true }
            try? await Task.sleep(for: .seconds(2.5))
            onDone()
        }
    }
}
