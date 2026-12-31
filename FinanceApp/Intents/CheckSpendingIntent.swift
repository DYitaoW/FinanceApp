import AppIntents
import Foundation

/// Siri / Shortcuts intent reporting exact net spending for a period and optional category.
struct CheckSpendingIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Spending"
    static let description = IntentDescription("Reports how much you've spent locally in Kandy.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Period", default: .thisMonth)
    var period: SpendingPeriodAppEnum

    @Parameter(title: "Category")
    var category: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Check \(\.$period) spending") {
            \.$category
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let snapshot = try await IntentQueryHelper.loadSnapshot()
        let range = snapshot.resolvePeriod(period.snapshotKey)
        let matchedCat = snapshot.matchCategoryName(category)
        let breakdown = snapshot.spendingBreakdown(in: range, categoryName: matchedCat)
        let netText = BudgetCalculations.compactCurrency(breakdown.net, code: snapshot.homeCurrency)
        let txWord = breakdown.count == 1 ? "transaction" : "transactions"

        let spoken: String
        if let matchedCat {
            spoken = "You've spent \(netText) on \(matchedCat) for \(range.label) across \(breakdown.count) \(txWord)."
        } else {
            spoken = "You've spent \(netText) for \(range.label) across \(breakdown.count) \(txWord)."
        }

        return .result(value: spoken, dialog: IntentDialog(stringLiteral: spoken))
    }
}
