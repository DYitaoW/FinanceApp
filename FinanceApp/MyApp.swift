import SwiftData
import SwiftUI
import UserNotifications

@main
struct MyApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppPreferences.faceIDEnabledKey) private var faceIDEnabled: Bool = false
    @State private var lockManager = AppLockManager()
    @State private var didInitialLockCheck: Bool = false
    private let container = PersistenceController.shared.container

    init() {
        UNUserNotificationCenter.current().delegate = NotificationBannerDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .blur(radius: (faceIDEnabled && scenePhase == .inactive && !lockManager.isLocked) ? 18 : 0)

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
                _ = try? await coordinator.applyDueAutoAllocationsIfNeeded()
                _ = try? await coordinator.applyMonthEndSurplusIfNeeded()
                _ = try? await coordinator.applyDueRecurringExpensesIfNeeded()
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
