import SwiftData
import SwiftUI
import UIKit
import UserNotifications

@main
struct MyApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppPreferences.faceIDEnabledKey) private var faceIDEnabled: Bool = false
    @State private var lockManager = AppLockManager()
    @State private var didInitialLockCheck: Bool = false
    @State private var showIntro: Bool = AppPreferences.isIntroAnimationEnabled
    @State private var isInitialLoadReady: Bool = false
    @State private var lastMaintenanceAt: Date = .distantPast
    private let container = PersistenceController.shared.container

    init() {
        UNUserNotificationCenter.current().delegate = NotificationBannerDelegate.shared
        AppSummaryCache.startObservingSaves(container: container)
        Self.configureNavigationBarAppearance()
    }

    /// Applies the warm translucent frosted navigation bar across all pushed subpages.
    private static func configureNavigationBarAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterial)
        appearance.backgroundColor = UIColor { traits in
            let hex: UInt32 = traits.userInterfaceStyle == .dark ? 0x161715 : 0xF7F4EE
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 0.58
            )
        }
        appearance.shadowColor = UIColor { traits in
            let hex: UInt32 = traits.userInterfaceStyle == .dark ? 0x32352F : 0xE4DED3
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 0.55
            )
        }

        let navBar = UINavigationBar.appearance()
        navBar.standardAppearance = appearance
        navBar.compactAppearance = appearance
        navBar.scrollEdgeAppearance = appearance
        navBar.compactScrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .blur(radius: (faceIDEnabled && scenePhase == .inactive && !lockManager.isLocked) ? 18 : 0)

                if showIntro {
                    DogLaunchView(isReady: isInitialLoadReady) {
                        withAnimation(.easeOut(duration: 0.28)) {
                            showIntro = false
                        }
                    }
                    .transition(.opacity)
                }

                if lockManager.isLocked {
                    AppLockOverlayView(
                        iconName: lockManager.biometryIconName,
                        label: lockManager.biometryLabel,
                        isAuthenticating: lockManager.isAuthenticating
                    ) {
                        Task { await lockManager.unlock() }
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: lockManager.isLocked)
            .task {
                if !didInitialLockCheck {
                    didInitialLockCheck = true
                    lockManager.lockIfEnabled()
                    if lockManager.isLocked {
                        await lockManager.unlock()
                    }
                }
                let coordinator = IngestionCoordinator(modelContainer: container)
                try? await coordinator.seedDefaultCategoriesIfNeeded()
                isInitialLoadReady = true
                lastMaintenanceAt = Date()
                // Let the initial frame, first tab switches, and menu taps complete with zero contention.
                try? await Task.sleep(for: .milliseconds(1200))
                guard !Task.isCancelled else { return }
                _ = try? await coordinator.applyDueAutoAllocationsIfNeeded()
                _ = try? await coordinator.applyMonthEndSurplusIfNeeded()
                _ = try? await coordinator.applyDueRecurringExpensesIfNeeded()
                _ = try? await coordinator.cleanupOrphanedReviewItems()
                _ = await coordinator.reprocessPendingEvents()
                _ = await coordinator.enrichPendingTransactionsWithAI()
                _ = await coordinator.backfillMissingConversions()
                _ = try? await coordinator.pruneExpiredFilteredEvents(olderThanDays: 30)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    lockManager.lockIfEnabled()
                } else if newPhase == .active {
                    if lockManager.isLocked {
                        Task { await lockManager.unlock() }
                    }
                    // Skip duplicate catch-up pass immediately after cold launch.
                    guard Date().timeIntervalSince(lastMaintenanceAt) >= 5 else { return }
                    lastMaintenanceAt = Date()
                    Task {
                        let coordinator = IngestionCoordinator(modelContainer: container)
                        _ = try? await coordinator.applyDueAutoAllocationsIfNeeded()
                        _ = try? await coordinator.applyMonthEndSurplusIfNeeded()
                        _ = try? await coordinator.applyDueRecurringExpensesIfNeeded()
                        _ = await coordinator.reprocessPendingEvents()
                        _ = await coordinator.enrichPendingTransactionsWithAI()
                        _ = await coordinator.backfillMissingConversions()
                    }
                }
            }
        }
        .modelContainer(container)
    }
}
