import Foundation
import SwiftData

/// Canonical transaction entity shown in the Ledger and used for aggregation.
/// Always uses `Decimal` for currency math (never raw binary Double).
@Model
final class Transaction {
    var id: UUID = UUID()
    var amount: Decimal = Decimal.zero
    var currencyCode: String = "USD"
    var directionRaw: String = TransactionDirection.purchase.rawValue
    var occurredAt: Date = Date()
    var rawMerchant: String = ""
    var cleanMerchant: String = "Unknown Merchant"
    var isPending: Bool = false
    var verificationStateRaw: String = VerificationState.needsReview.rawValue
    var confidenceScore: Double = 0.0
    var note: String?
    var isExcludedFromTotals: Bool = false
    var cardHint: String?
    var highestSourcePriority: Int = 0
    var hasVerifiedDate: Bool = true
    var convertedAmount: Decimal?
    var convertedCurrencyCode: String?
    var exchangeRateUsed: Decimal?
    var exchangeRateDate: String?
    var usedCurrentDayRateFallback: Bool = false
    var isCategoryAISuggested: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var cardAccount: CardAccount?
    var category: Category?
    var merchantAlias: MerchantAlias?

    @Relationship(deleteRule: .nullify, inverse: \RawCaptureEvent.linkedTransaction)
    var sourceEvents: [RawCaptureEvent]? = []

    @Relationship(deleteRule: .cascade, inverse: \ReviewItem.transaction)
    var reviewItems: [ReviewItem]? = []

    init(
        id: UUID = UUID(),
        amount: Decimal,
        currencyCode: String = "USD",
        direction: TransactionDirection = .purchase,
        occurredAt: Date = Date(),
        rawMerchant: String,
        cleanMerchant: String,
        isPending: Bool = false,
        verificationState: VerificationState = .needsReview,
        confidenceScore: Double = 0.0,
        note: String? = nil,
        isExcludedFromTotals: Bool? = nil,
        cardHint: String? = nil,
        highestSourcePriority: Int = 0,
        hasVerifiedDate: Bool = true,
        convertedAmount: Decimal? = nil,
        convertedCurrencyCode: String? = nil,
        exchangeRateUsed: Decimal? = nil,
        exchangeRateDate: String? = nil,
        usedCurrentDayRateFallback: Bool = false,
        isCategoryAISuggested: Bool = false,
        cardAccount: CardAccount? = nil,
        category: Category? = nil,
        merchantAlias: MerchantAlias? = nil
    ) {
        self.id = id
        self.amount = amount
        self.currencyCode = currencyCode
        self.directionRaw = direction.rawValue
        self.occurredAt = occurredAt
        self.rawMerchant = rawMerchant
        self.cleanMerchant = cleanMerchant
        self.isPending = isPending
        self.verificationStateRaw = verificationState.rawValue
        self.confidenceScore = confidenceScore
        self.note = note
        self.isExcludedFromTotals = isExcludedFromTotals ?? direction.defaultExcludedFromTotals
        self.cardHint = cardHint
        self.highestSourcePriority = highestSourcePriority
        self.hasVerifiedDate = hasVerifiedDate
        self.convertedAmount = convertedAmount
        self.convertedCurrencyCode = convertedCurrencyCode
        self.exchangeRateUsed = exchangeRateUsed
        self.exchangeRateDate = exchangeRateDate
        self.usedCurrentDayRateFallback = usedCurrentDayRateFallback
        self.isCategoryAISuggested = isCategoryAISuggested
        self.cardAccount = cardAccount
        self.category = category
        self.merchantAlias = merchantAlias
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var direction: TransactionDirection {
        get { TransactionDirection(rawValue: directionRaw) ?? .purchase }
        set { directionRaw = newValue.rawValue }
    }

    var verificationState: VerificationState {
        get { VerificationState(rawValue: verificationStateRaw) ?? .needsReview }
        set { verificationStateRaw = newValue.rawValue }
    }

    var isCountedInSpending: Bool {
        guard !isExcludedFromTotals else { return false }
        guard verificationState != .mergedArchive && verificationState != .discarded else { return false }
        return direction == .purchase || direction == .refund
    }

    var signedSpendingAmount: Decimal {
        switch direction {
        case .purchase: amount
        case .refund: -amount
        default: Decimal.zero
        }
    }

    /// Returns the snapshotted amount in `targetCurrency` when available,
    /// or `nil` if this transaction is in a foreign currency awaiting an FX rate.
    func amountInCurrency(_ targetCurrency: String) -> Decimal? {
        let target = targetCurrency.uppercased()
        if currencyCode.uppercased() == target {
            return amount
        }
        if convertedCurrencyCode?.uppercased() == target, let convertedAmount {
            return convertedAmount
        }
        return nil
    }

    func signedSpendingAmount(in targetCurrency: String) -> Decimal? {
        guard let resolved = amountInCurrency(targetCurrency) else { return nil }
        switch direction {
        case .purchase: return resolved
        case .refund: return -resolved
        default: return Decimal.zero
        }
    }

    var isConverted: Bool {
        guard let convertedCurrencyCode else { return false }
        return convertedCurrencyCode.uppercased() != currencyCode.uppercased() && convertedAmount != nil
    }

    var isMerged: Bool {
        (sourceEvents?.count ?? 0) > 1
    }

    var primarySourceBadge: String {
        if isMerged { return "Merged" }
        return sourceEvents?.first?.sourceType.displayName ?? "Captured"
    }

    /// Concise origin label for transaction rows: `Auto`, `Manual`, or `Reviewed`.
    var originBadge: String {
        if sourceEvents?.isEmpty ?? true {
            return "Manual"
        }
        if verificationState == .userConfirmed,
           let items = reviewItems,
           !items.isEmpty {
            return "Reviewed"
        }
        return "Auto"
    }
}
