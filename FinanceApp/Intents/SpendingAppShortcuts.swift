import AppIntents
import Foundation

/// Registers premade App Shortcuts automatically on install so they appear
/// immediately in the Shortcuts app and Siri voice queries (max 10 per app).
struct SpendingAppShortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckBudgetIntent(),
            phrases: [
                "Check my budget in \(.applicationName)",
                "How much budget is left in \(.applicationName)"
            ],
            shortTitle: "Check Budget",
            systemImageName: "chart.bar"
        )
        AppShortcut(
            intent: CheckSpendingIntent(),
            phrases: [
                "How much did I spend in \(.applicationName)",
                "Check spending in \(.applicationName)"
            ],
            shortTitle: "Check Spending",
            systemImageName: "dollarsign.circle"
        )
        AppShortcut(
            intent: CheckSavingsGoalsIntent(),
            phrases: [
                "Check savings goals in \(.applicationName)",
                "How are my savings in \(.applicationName)"
            ],
            shortTitle: "Savings Goals",
            systemImageName: "target"
        )
        AppShortcut(
            intent: CheckUpcomingBillsIntent(),
            phrases: [
                "Check upcoming bills in \(.applicationName)",
                "What bills are coming up in \(.applicationName)"
            ],
            shortTitle: "Upcoming Bills",
            systemImageName: "calendar.badge.clock"
        )
        AppShortcut(
            intent: QuickAddExpenseIntent(),
            phrases: [
                "Add expense in \(.applicationName)",
                "Log cash expense in \(.applicationName)"
            ],
            shortTitle: "Add Expense",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: LogWalletTransactionIntent(),
            phrases: [
                "Log wallet purchase in \(.applicationName)",
                "Record Apple Pay purchase in \(.applicationName)"
            ],
            shortTitle: "Log Wallet Tap",
            systemImageName: "creditcard"
        )
        AppShortcut(
            intent: LogAlertTextIntent(),
            phrases: [
                "Log spending alert in \(.applicationName)",
                "Log bank alert in \(.applicationName)"
            ],
            shortTitle: "Log Alert",
            systemImageName: "bell.badge"
        )
        AppShortcut(
            intent: TestCaptureIntent(),
            phrases: [
                "Test spending capture in \(.applicationName)",
                "Test capture in \(.applicationName)"
            ],
            shortTitle: "Test Capture",
            systemImageName: "checkmark.circle"
        )
    }
}
