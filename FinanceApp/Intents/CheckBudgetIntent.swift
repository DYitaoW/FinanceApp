import AppIntents
import Foundation

/// Siri / Shortcuts intent reporting remaining monthly budget (or a specific category's budget).
struct CheckBudgetIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Budget"
    static let description = IntentDescription("Tells you how much of your monthly budget is left in Kandy.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Category")
    var category: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Check budget") {
            \.$category
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let snapshot = try await IntentQueryHelper.loadSnapshot()
        let range = snapshot.resolvePeriod("this_month")
        let matchedCat = snapshot.matchCategoryName(category)

        let spoken: String
        if let matchedCat {
            let limit = snapshot.budgets.first { !$0.isOverallCap && $0.categoryName.lowercased() == matchedCat.lowercased() }?.monthlyLimit ?? .zero
            let spent = snapshot.spendingBreakdown(in: range, categoryName: matchedCat).net
            let spentText = BudgetCalculations.compactCurrency(spent, code: snapshot.homeCurrency)
            if limit <= 0 {
                spoken = "You've spent \(spentText) on \(matchedCat) in \(range.label) with no limit set."
            } else {
                let left = limit - spent
                let leftText = BudgetCalculations.compactCurrency(abs(left), code: snapshot.homeCurrency)
                let limitText = BudgetCalculations.compactCurrency(limit, code: snapshot.homeCurrency)
                spoken = "\(matchedCat) in \(range.label): \(leftText) \(left < 0 ? "over" : "left") (\(spentText) of \(limitText) spent)."
            }
        } else {
            let cap = snapshot.budgets.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
            let spent = snapshot.spendingBreakdown(in: range).net
            let upcoming = snapshot.upcomingBillsEstimate(in: range)
            let spentText = BudgetCalculations.compactCurrency(spent, code: snapshot.homeCurrency)
            if cap <= 0 {
                spoken = "You've spent \(spentText) in \(range.label). No monthly budget is set yet."
            } else {
                let left = cap - spent - upcoming
                let leftText = BudgetCalculations.compactCurrency(abs(left), code: snapshot.homeCurrency)
                let perDay = BudgetCalculations.estimatedPerDayLeft(flexibleLeft: left, daysRemaining: range.daysRemainingInMonth)
                let perDayText = perDay.map { " That's about \(BudgetCalculations.compactCurrency($0, code: snapshot.homeCurrency)) a day." } ?? ""
                let billsText = upcoming > 0 ? " after \(BudgetCalculations.compactCurrency(upcoming, code: snapshot.homeCurrency)) in upcoming bills" : ""
                spoken = "You have \(leftText) \(left < 0 ? "over budget" : "left") for \(range.label)\(billsText).\(perDayText)"
            }
        }

        return .result(value: spoken, dialog: IntentDialog(stringLiteral: spoken))
    }
}
