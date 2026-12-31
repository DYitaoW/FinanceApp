import AppIntents
import Foundation

/// Siri / Shortcuts intent summarizing progress across savings goals.
struct CheckSavingsGoalsIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Savings Goals"
    static let description = IntentDescription("Reads out progress toward your savings goals in Kandy.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let snapshot = try await IntentQueryHelper.loadSnapshot()
        guard !snapshot.goals.isEmpty else {
            let msg = "You don't have any savings goals set up yet."
            return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
        }

        let summary = snapshot.goals.prefix(3).map { goal in
            let current = BudgetCalculations.compactCurrency(goal.currentAmount, code: snapshot.homeCurrency)
            let target = BudgetCalculations.compactCurrency(goal.targetAmount, code: snapshot.homeCurrency)
            let pct = Int((goal.progressFraction * 100).rounded())
            return "\(goal.name): \(current) of \(target) (\(pct)%)"
        }.joined(separator: ". ")

        let extra = snapshot.goals.count > 3 ? " Plus \(snapshot.goals.count - 3) more." : ""
        let spoken = "\(summary).\(extra)"
        return .result(value: spoken, dialog: IntentDialog(stringLiteral: spoken))
    }
}
