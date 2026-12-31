import SwiftUI
import Lottie   // Swift Package: https://github.com/airbnb/lottie-spm

/// Kandy's intro. Plays one fetch and calls `onFinish` as the dog leaves the screen.
/// If the app is still loading at that point, the name and tagline stay up until
/// `isReady` turns true. The animation never repeats.
struct DogLaunchView: View {
    private let isReady: Bool
    private let onFinish: () -> Void

    @State private var hasPlayed = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(isReady: Bool = true, onFinish: @escaping () -> Void) {
        self.isReady = isReady
        self.onFinish = onFinish
    }

    /// Sage Tint: #E7EFE9 light, #222E27 dark.
    private var sageTint: Color {
        colorScheme == .dark
            ? Color(red: 34 / 255, green: 46 / 255, blue: 39 / 255)
            : Color(red: 231 / 255, green: 239 / 255, blue: 233 / 255)
    }

    var body: some View {
        ZStack {
            sageTint.ignoresSafeArea()

            // Spans the full width, so the bone and dog enter and leave at the real screen edge.
            LottieView(animation: .named(colorScheme == .dark ? "dog-fetch-dark" : "dog-fetch-light"))
                .playbackMode(
                    reduceMotion
                        ? .paused(at: .frame(180)) // still pose: bone in mouth, winking, name and tagline showing
                        : .playing(.fromProgress(0, toProgress: 1, loopMode: .playOnce))
                )
                .animationDidFinish { completed in
                    if completed { hasPlayed = true }
                }
                .resizable()
                .aspectRatio(800.0 / 700.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .ignoresSafeArea(edges: .horizontal)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Kandy. Private Money Planning.")
        }
        .task {
            // Reduce Motion shows the still pose briefly instead of the animation.
            guard reduceMotion else { return }
            try? await Task.sleep(for: .seconds(1))
            hasPlayed = true
        }
        .task(id: hasPlayed && isReady) {
            if hasPlayed && isReady { onFinish() }
        }
    }
}

#Preview("Light") {
    DogLaunchView(isReady: true) {}
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    DogLaunchView(isReady: true) {}
        .preferredColorScheme(.dark)
}
