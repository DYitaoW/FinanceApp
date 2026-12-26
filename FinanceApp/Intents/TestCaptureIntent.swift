import AppIntents
import Foundation

/// Lightweight test intent so users can verify Shortcuts → App communication
/// without waiting for a real purchase.
struct TestCaptureIntent: AppIntent {
    static let title: LocalizedStringResource = "Test Spending Capture"
    static let description = IntentDescription("Sends a sample purchase into the app to confirm your Shortcut works.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let payload = CapturePayload(
            sourceType: .manualTest,
            sourceAppOrSender: "Shortcuts Test",
            title: "Test Alert",
            rawBody: "TEST BANK: You spent $1.23 at SQ *COFFEE TEST on card ending in 0000.",
            receivedAt: Date()
        )
        let coordinator = IngestionCoordinator(modelContainer: PersistenceController.shared.container)
        let result = await coordinator.ingest(payload)
        return .result(dialog: IntentDialog(stringLiteral: result.message))
    }
}
