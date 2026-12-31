import AppIntents
import Foundation
import SwiftData

/// Reusable timeframe enum for Siri voice queries and Shortcuts.
enum SpendingPeriodAppEnum: String, AppEnum {
    case today
    case thisWeek
    case thisMonth
    case lastMonth
    case thisYear

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Period")
    static let caseDisplayRepresentations: [SpendingPeriodAppEnum: DisplayRepresentation] = [
        .today: "Today",
        .thisWeek: "This Week",
        .thisMonth: "This Month",
        .lastMonth: "Last Month",
        .thisYear: "This Year"
    ]

    var snapshotKey: String {
        switch self {
        case .today: "today"
        case .thisWeek: "this_week"
        case .thisMonth: "this_month"
        case .lastMonth: "last_month"
        case .thisYear: "this_year"
        }
    }
}

/// Shared SwiftData snapshot builder for voice/Shortcuts query intents so Siri
/// uses the exact same `Decimal` math as Home, Insights, and Assistant.
@MainActor
enum IntentQueryHelper {
    static func loadSnapshot() throws -> AssistantDataSnapshot {
        let context = ModelContext(PersistenceController.shared.container)
        let transactions = try context.fetch(FetchDescriptor<Transaction>())
        let budgetRules = try context.fetch(FetchDescriptor<BudgetRule>())
        let savingsGoals = try context.fetch(FetchDescriptor<SavingsGoal>(sortBy: [SortDescriptor(\.sortOrder)]))
        let recurring = try context.fetch(FetchDescriptor<RecurringExpense>(sortBy: [SortDescriptor(\.nextDueDate)]))
        let categories = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))
        let homeCurrency = UserDefaults.standard.string(forKey: AppPreferences.defaultCurrencyKey)
            ?? Locale.current.currency?.identifier
            ?? "USD"

        return AssistantDataSnapshot.build(
            transactions: transactions,
            budgetRules: budgetRules,
            savingsGoals: savingsGoals,
            recurringExpenses: recurring,
            categories: categories,
            homeCurrency: homeCurrency
        )
    }
}
