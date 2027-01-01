import Foundation
import SwiftData

/// Exact `Decimal` category allocation slice for splitting a single purchase across multiple categories.
nonisolated struct TransactionSplit: Identifiable, Codable, Sendable, Equatable {
    var id: UUID = UUID()
    var categoryID: UUID?
    var categoryName: String
    var amount: Decimal
    var note: String?
}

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
    var tagsRaw: String = ""
    var splitsJSON: String = ""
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
        tags: [String] = [],
        splits: [TransactionSplit] = [],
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
        self.tagsRaw = Self.serializeTags(tags)
        self.splitsJSON = Self.encodeSplits(splits)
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

    /// Preset cross-category tags users can tap in one step (custom tags are also supported).
    nonisolated static let presetTags: [String] = [
        "Reimbursable",
        "Work",
        "Tax Deductible",
        "Gift",
        "Shared",
        "Essential",
        "Treat",
        "Medical",
        "Travel",
        "Subscription"
    ]

    nonisolated static func normalizeTag(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^#+", with: "", options: .regularExpression)
            .replacingOccurrences(of: ",", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    nonisolated static func serializeTags(_ values: [String]) -> String {
        var seen: Set<String> = []
        var cleaned: [String] = []
        for raw in values {
            let norm = normalizeTag(raw)
            guard !norm.isEmpty else { continue }
            let key = norm.lowercased()
            if seen.insert(key).inserted {
                cleaned.append(norm)
            }
        }
        return cleaned.joined(separator: ",")
    }

    var tags: [String] {
        get {
            tagsRaw
                .split(separator: ",")
                .map { Self.normalizeTag(String($0)) }
                .filter { !$0.isEmpty }
        }
        set {
            tagsRaw = Self.serializeTags(newValue)
            updatedAt = Date()
        }
    }

    func hasTag(_ tag: String) -> Bool {
        let target = Self.normalizeTag(tag).lowercased()
        guard !target.isEmpty else { return false }
        return tags.contains { $0.lowercased() == target }
    }

    nonisolated static func encodeSplits(_ splits: [TransactionSplit]) -> String {
        let valid = splits.filter { $0.amount > 0 }
        guard !valid.isEmpty, let data = try? JSONEncoder().encode(valid),
              let string = String(data: data, encoding: .utf8) else {
            return ""
        }
        return string
    }

    nonisolated static func decodeSplits(_ raw: String) -> [TransactionSplit] {
        guard !raw.isEmpty, let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([TransactionSplit].self, from: data) else {
            return []
        }
        return decoded.filter { $0.amount > 0 }
    }

    var splits: [TransactionSplit] {
        get { Self.decodeSplits(splitsJSON) }
        set {
            splitsJSON = Self.encodeSplits(newValue)
            updatedAt = Date()
        }
    }

    var isSplit: Bool {
        splits.count >= 2
    }

    struct CategoryAllocation: Sendable {
        let categoryID: UUID?
        let categoryName: String
        let symbolName: String
        let amount: Decimal
    }

    /// Returns exact signed spending allocations per category in `targetCurrency`.
    /// Unsplit transactions emit a single allocation; split transactions emit one per slice,
    /// preserving the exact parent total on FX-converted amounts.
    func categoryAllocations(in targetCurrency: String, symbolLookup: [UUID: String] = [:]) -> [CategoryAllocation] {
        guard let signedTotal = signedSpendingAmount(in: targetCurrency) else { return [] }
        let activeSplits = splits
        guard activeSplits.count >= 2 else {
            return [
                CategoryAllocation(
                    categoryID: category?.id,
                    categoryName: category?.name ?? "Other",
                    symbolName: category?.symbolName ?? "tag",
                    amount: signedTotal
                )
            ]
        }

        let isSameCurrency = currencyCode.uppercased() == targetCurrency.uppercased()
        let sign: Decimal = direction == .refund ? -1 : 1
        if isSameCurrency {
            return activeSplits.map { split in
                let symbol = split.categoryID.flatMap { symbolLookup[$0] } ?? "tag"
                return CategoryAllocation(
                    categoryID: split.categoryID,
                    categoryName: split.categoryName,
                    symbolName: symbol,
                    amount: split.amount * sign
                )
            }
        }

        let rawTotal = activeSplits.reduce(Decimal.zero) { $0 + $1.amount }
        guard rawTotal > 0 else { return [] }
        let absTarget = abs(signedTotal)
        var running = Decimal.zero
        return activeSplits.enumerated().map { idx, split in
            let symbol = split.categoryID.flatMap { symbolLookup[$0] } ?? "tag"
            let sliceMag: Decimal
            if idx == activeSplits.count - 1 {
                sliceMag = max(.zero, absTarget - running)
            } else {
                var raw = (split.amount / rawTotal) * absTarget
                var rounded = Decimal()
                NSDecimalRound(&rounded, &raw, 2, .plain)
                sliceMag = max(.zero, rounded)
                running += sliceMag
            }
            return CategoryAllocation(
                categoryID: split.categoryID,
                categoryName: split.categoryName,
                symbolName: symbol,
                amount: sliceMag * sign
            )
        }
    }

    func matchesCategory(id categoryID: UUID) -> Bool {
        let activeSplits = splits
        if activeSplits.count >= 2 {
            return activeSplits.contains { $0.categoryID == categoryID }
        }
        return category?.id == categoryID
    }

    func amountForCategory(id categoryID: UUID, in targetCurrency: String) -> Decimal {
        categoryAllocations(in: targetCurrency)
            .filter { $0.categoryID == categoryID }
            .reduce(Decimal.zero) { $0 + $1.amount }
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
