import AppIntents
import Foundation

/// App Intent wired to the Shortcuts Apple Wallet `Transaction` automation trigger.
/// Uses `IntentCurrencyAmount` for exact `Decimal` + currency code mapping.
/// `merchant` is optional so `0 → Select Variable → Transaction` never prompts or blocks.
struct LogWalletTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Wallet Transaction"
    static let description = IntentDescription("Records an Apple Pay transaction locally.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Amount")
    var amount: IntentCurrencyAmount

    @Parameter(title: "Merchant")
    var merchant: String?

    @Parameter(title: "Card or Pass")
    var cardName: String?

    @Parameter(title: "Date")
    var transactionDate: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount)") {
            \.$merchant
            \.$cardName
            \.$transactionDate
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let absAmount = amount.amount < 0 ? -amount.amount : amount.amount
        let currency = amount.currencyCode.uppercased()
        let resolvedMerchant = merchant?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayMerchant = (resolvedMerchant?.isEmpty == false) ? resolvedMerchant! : "Apple Pay"

        let payload = CapturePayload(
            sourceType: .wallet,
            sourceAppOrSender: "Apple Wallet",
            title: displayMerchant,
            rawBody: "\(displayMerchant) — \(currency) \(absAmount)",
            structuredAmount: absAmount,
            structuredCurrency: currency,
            structuredMerchant: displayMerchant,
            structuredCardName: cardName,
            receivedAt: transactionDate ?? Date(),
            hasVerifiedDate: transactionDate != nil
        )

        let coordinator = IngestionCoordinator(modelContainer: PersistenceController.shared.container)
        let result = await coordinator.ingest(payload)
        return .result(dialog: IntentDialog(stringLiteral: result.message))
    }
}
