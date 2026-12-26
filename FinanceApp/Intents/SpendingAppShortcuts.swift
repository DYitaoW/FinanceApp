import AppIntents
import Foundation

/// Registers premade App Shortcuts automatically on install so they appear
/// immediately in the Shortcuts app (no manual .shortcut import required for actions).
struct SpendingAppShortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TestCaptureIntent(),
            phrases: [
                "Test spending capture in \(.applicationName)",
                "Test capture in \(.applicationName)"
            ],
            shortTitle: "Test Capture",
            systemImageName: "checkmark.circle"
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
    }
}
