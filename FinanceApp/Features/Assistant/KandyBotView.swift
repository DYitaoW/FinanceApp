import Lottie
import SwiftUI

/// Kandy, the chat assistant. Displays any of 9 animated Lottie expressions (matching light/dark).
/// Caches parsed `LottieAnimation` objects in memory so mood transitions never block the main thread
/// or stall keyboard presentation.
struct KandyBotView: View {
    enum Mood: String, CaseIterable {
        case idle, listening, thinking, talking, quip, happy, confused, concerned, sleepy

        var loops: Bool { self != .quip }

        /// The frame used for the still pose. Matches the PNG and SVG images.
        var poseFrame: CGFloat {
            switch self {
            case .idle, .listening, .confused: return 0
            case .thinking: return 30
            case .talking: return 3
            case .quip: return 62
            case .happy: return 22
            case .concerned: return 20
            case .sleepy: return 60
            }
        }
    }

    @MainActor
    private static var animationCache: [String: LottieAnimation] = [:]

    @MainActor
    private static func cachedAnimation(named name: String) -> LottieAnimation? {
        if let hit = animationCache[name] {
            return hit
        }
        guard let loaded = LottieAnimation.named(name) else { return nil }
        animationCache[name] = loaded
        return loaded
    }

    private let mood: Mood
    private let size: CGFloat
    private let showsDisc: Bool
    private let onFinish: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `onFinish` is called only for moods that play once (`.quip`).
    init(mood: Mood, size: CGFloat = 36, showsDisc: Bool = true, onFinish: @escaping () -> Void = {}) {
        self.mood = mood
        self.size = size
        self.showsDisc = showsDisc
        self.onFinish = onFinish
    }

    private var isDark: Bool { colorScheme == .dark }
    private var fileName: String { "kandy-\(mood.rawValue)-\(isDark ? "dark" : "light")" }

    /// Sage Tint: #E7EFE9 light, #222E27 dark.
    private var sageTint: Color {
        isDark ? Color(red: 34 / 255, green: 46 / 255, blue: 39 / 255)
               : Color(red: 231 / 255, green: 239 / 255, blue: 233 / 255)
    }

    var body: some View {
        ZStack {
            if showsDisc { Circle().fill(sageTint) }

            if let anim = Self.cachedAnimation(named: fileName) {
                LottieView(animation: anim)
                    .playbackMode(
                        reduceMotion
                            ? .paused(at: .frame(mood.poseFrame))
                            : .playing(.fromProgress(0, toProgress: 1, loopMode: mood.loops ? .loop : .playOnce))
                    )
                    .animationDidFinish { completed in
                        if completed && !mood.loops && !reduceMotion { onFinish() }
                    }
                    .resizable()
                    .id(fileName)
            }
        }
        .frame(width: size, height: size)
        .task(id: mood) {
            // With Reduce Motion on, hold the still pose briefly before finishing.
            guard reduceMotion, !mood.loops else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { onFinish() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kandy, \(mood.rawValue)")
    }
}

#Preview("Light") {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], spacing: 16) {
        ForEach(KandyBotView.Mood.allCases, id: \.self) { mood in
            VStack(spacing: 6) {
                KandyBotView(mood: mood, size: 64)
                Text(mood.rawValue)
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
            }
        }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], spacing: 16) {
        ForEach(KandyBotView.Mood.allCases, id: \.self) { mood in
            VStack(spacing: 6) {
                KandyBotView(mood: mood, size: 64)
                Text(mood.rawValue)
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
            }
        }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
