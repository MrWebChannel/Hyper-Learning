import SwiftUI

enum AppVersion {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?" }
    /// e.g. "v0.1.4 (build 4)". Bumped with every pull request so you can tell which build is running.
    static var label: String { "v\(version) (build \(build))" }
}

/// Shown for about two seconds at launch (tap to skip), with the version so builds can be told apart.
struct SplashView: View {
    var onDone: () -> Void
    @State private var appear = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.10, blue: 0.24), Color(red: 0.18, green: 0.12, blue: 0.38)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [.cyan, .indigo], center: .topLeading, startRadius: 6, endRadius: 110))
                        .frame(width: 140, height: 140)
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 60, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .scaleEffect(appear ? 1 : 0.85)
                Text("Hyper-Learning")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("“We perceive, encode, store, retrieve, but to learn is to link.”")
                    .font(.title3.italic())
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Text(AppVersion.label)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(Capsule().fill(.white.opacity(0.15)))
            }
            .opacity(appear ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { onDone() }
        .task {
            withAnimation(.easeOut(duration: 0.5)) { appear = true }
            try? await Task.sleep(for: .seconds(2))
            onDone()
        }
    }
}
