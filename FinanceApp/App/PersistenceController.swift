import Foundation
import SwiftData

/// Shared SwiftData container factory.
/// Local-first; uses the App Group container automatically when entitled,
/// and falls back cleanly to the app's default store location during early local dev.
nonisolated final class PersistenceController: Sendable {
    static let shared = PersistenceController()

    let container: ModelContainer

    init(inMemory: Bool = false) {
        let schema = Schema([
            Transaction.self,
            RawCaptureEvent.self,
            CardAccount.self,
            MerchantAlias.self,
            Category.self,
            ReviewItem.self,
            BudgetRule.self,
            SavingsGoal.self,
            SavingsContribution.self,
            RecurringExpense.self,
            Trip.self,
            AssistantThread.self
        ])

        let config: ModelConfiguration
        if inMemory {
            config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppEnvironment.appGroupPlaceholder) {
            let storeURL = groupURL.appendingPathComponent("FinanceApp.sqlite")
            config = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
        } else {
            config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
        }

        do {
            self.container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
    }
}
