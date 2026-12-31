import AppIntents
import Foundation
import SwiftData

/// Siri / Shortcuts intent to log a manual cash or card expense quickly by voice.
struct QuickAddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Expense"
    static let description = IntentDescription("Logs a manual purchase locally in Kandy.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Amount")
    var amount: IntentCurrencyAmount

    @Parameter(title: "Merchant")
    var merchant: String

    @Parameter(title: "Category")
    var categoryName: String?

    @Parameter(title: "Date")
    var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$amount) at \(\.$merchant)") {
            \.$categoryName
            \.$date
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let absAmount = amount.amount < 0 ? -amount.amount : amount.amount
        let currency = amount.currencyCode.uppercased()
        let cleanMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalMerchant = cleanMerchant.isEmpty ? "Expense" : cleanMerchant

        let context = ModelContext(PersistenceController.shared.container)
        let categories = (try? context.fetch(FetchDescriptor<Category>())) ?? []

        let resolvedName: String
        if let requested = categoryName?.trimmingCharacters(in: .whitespacesAndNewlines), !requested.isEmpty {
            resolvedName = requested
        } else {
            resolvedName = MerchantCategorizer.match(for: finalMerchant).category
        }

        let matchedCategory = categories.first { $0.name.lowercased() == resolvedName.lowercased() }
            ?? categories.first { $0.name.lowercased().contains(resolvedName.lowercased()) }
            ?? categories.first { $0.name == "Other" }

        let tx = Transaction(
            amount: absAmount,
            currencyCode: currency,
            direction: .purchase,
            occurredAt: date ?? Date(),
            rawMerchant: finalMerchant,
            cleanMerchant: finalMerchant,
            verificationState: .userConfirmed,
            confidenceScore: 1.0,
            hasVerifiedDate: true,
            category: matchedCategory
        )
        context.insert(tx)
        try context.save()
        WidgetSnapshotStore.buildAndSaveNow(container: PersistenceController.shared.container)

        let amtText = BudgetCalculations.compactCurrency(absAmount, code: currency)
        let catLabel = matchedCategory?.name ?? "Other"
        return .result(dialog: IntentDialog(stringLiteral: "Logged \(amtText) at \(finalMerchant) under \(catLabel)."))
    }
}
