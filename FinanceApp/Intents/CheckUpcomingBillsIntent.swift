import AppIntents
import Foundation

/// Siri / Shortcuts intent listing active recurring bills and estimated monthly total.
struct CheckUpcomingBillsIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Upcoming Bills"
    static let description = IntentDescription("Lists upcoming recurring bills and monthly committed total.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let snapshot = try await IntentQueryHelper.loadSnapshot()
        let active = snapshot.recurring.filter(\.isActive).sorted { $0.nextDueDate < $1.nextDueDate }
        guard !active.isEmpty else {
            let msg = "You don't have any active recurring bills tracked yet."
            return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
        }

        let monthlyEstimate = active.reduce(Decimal.zero) { partial, item in
            guard item.currencyCode == snapshot.homeCurrency else { return partial }
            switch item.frequency {
            case .weekly: return partial + item.amount * Decimal(52) / Decimal(12)
            case .biweekly: return partial + item.amount * Decimal(26) / Decimal(12)
            case .monthly: return partial + item.amount
            case .quarterly: return partial + item.amount / Decimal(3)
            case .yearly: return partial + item.amount / Decimal(12)
            }
        }
        var rounded = monthlyEstimate
        var finalMonthly = Decimal()
        NSDecimalRound(&finalMonthly, &rounded, 0, .plain)

        let nextText = active.prefix(3).map { item in
            let amt = BudgetCalculations.compactCurrency(item.amount, code: item.currencyCode)
            let due = item.nextDueDate.formatted(.dateTime.month(.abbreviated).day())
            return "\(item.name) (\(amt) on \(due))"
        }.joined(separator: ", ")

        let estText = BudgetCalculations.compactCurrency(finalMonthly, code: snapshot.homeCurrency)
        let spoken = "You have \(active.count) recurring bills totaling about \(estText) a month. Next up: \(nextText)."
        return .result(value: spoken, dialog: IntentDialog(stringLiteral: spoken))
    }
}
