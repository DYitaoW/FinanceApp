import SwiftData
import SwiftUI
import UserNotifications

@main
struct MyApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let container = PersistenceController.shared.container

    init() {
        UNUserNotificationCenter.current().delegate = NotificationBannerDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .task {
                    let coordinator = IngestionCoordinator(modelContainer: container)
                    try? await coordinator.seedDefaultCategoriesIfNeeded()
                    _ = try? await coordinator.applyDueAutoAllocationsIfNeeded()
                    _ = try? await coordinator.applyMonthEndSurplusIfNeeded()
                    _ = try? await coordinator.applyDueRecurringExpensesIfNeeded()
                    _ = await coordinator.reprocessPendingEvents()
                    _ = await coordinator.backfillMissingConversions()
                    _ = try? await coordinator.pruneExpiredFilteredEvents(olderThanDays: 30)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        Task {
                            let coordinator = IngestionCoordinator(modelContainer: container)
                            _ = try? await coordinator.applyDueAutoAllocationsIfNeeded()
                            _ = try? await coordinator.applyMonthEndSurplusIfNeeded()
                            _ = try? await coordinator.applyDueRecurringExpensesIfNeeded()
                            _ = await coordinator.reprocessPendingEvents()
                            _ = await coordinator.backfillMissingConversions()
                        }
                    }
                }
        }
        .modelContainer(container)
    }
}
