import Foundation

/// Sendable input payload passed from App Intents (or test harnesses) into the capture engine.
nonisolated struct CapturePayload: Sendable {
    let sourceType: CaptureSourceType
    let sourceAppOrSender: String
    let title: String?
    let rawBody: String
    let structuredAmount: Decimal?
    let structuredCurrency: String?
    let structuredMerchant: String?
    let structuredCardName: String?
    let receivedAt: Date
    let hasVerifiedDate: Bool

    init(
        sourceType: CaptureSourceType,
        sourceAppOrSender: String,
        title: String? = nil,
        rawBody: String,
        structuredAmount: Decimal? = nil,
        structuredCurrency: String? = nil,
        structuredMerchant: String? = nil,
        structuredCardName: String? = nil,
        receivedAt: Date = Date(),
        hasVerifiedDate: Bool = true
    ) {
        self.sourceType = sourceType
        self.sourceAppOrSender = sourceAppOrSender
        self.title = title
        self.rawBody = rawBody
        self.structuredAmount = structuredAmount
        self.structuredCurrency = structuredCurrency
        self.structuredMerchant = structuredMerchant
        self.structuredCardName = structuredCardName
        self.receivedAt = receivedAt
        self.hasVerifiedDate = hasVerifiedDate
    }

    var combinedText: String {
        let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedBody = rawBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty && !trimmedBody.isEmpty {
            return "\(trimmedTitle)\n\(trimmedBody)"
        }
        return trimmedTitle.isEmpty ? trimmedBody : trimmedTitle
    }
}

/// Output of any TransactionExtracting implementation (Regex today, FoundationModels later).
nonisolated struct ParsedCandidate: Sendable {
    let direction: TransactionDirection
    let isPending: Bool
    let amount: Decimal?
    let currencyCode: String?
    let rawMerchant: String?
    let cardHint: String?
    let last4: String?
    let suggestedCategoryName: String?
    let confidenceScore: Double
    let reviewReason: ReviewReason?
    let reasoning: String
    let parserVersion: String
}

/// Clean seam allowing us to swap or layer Apple Intelligence (`FoundationModels`)
/// on top of the deterministic regex parser later without touching storage or dedup.
nonisolated protocol TransactionExtracting: Sendable {
    var parserVersion: String { get }
    func extract(from cleanedText: String, payload: CapturePayload, defaultCurrency: String) async -> ParsedCandidate
}

/// Result returned across the actor boundary after ingesting a CapturePayload.
nonisolated struct IngestionResult: Sendable {
    enum Outcome: String, Sendable {
        case duplicateRawIgnored
        case filteredOut
        case redactedPreviewFlagged
        case autoVerified
        case autoMerged
        case needsReview
        case failed
    }

    let rawEventID: UUID?
    let transactionID: UUID?
    let outcome: Outcome
    let message: String
}

/// Shared non-sensitive runtime preferences (stored in UserDefaults / App Group later).
nonisolated enum AppPreferences {
    static let defaultCurrencyKey = "app.preferences.defaultCurrencyCode"
    static let autoConvertFXKey = "app.preferences.autoConvertFX"
    static let unlockedMonthsKey = "app.preferences.unlockedBudgetMonths"
    static let paydayEnabledKey = "app.preferences.paydayEnabled"
    static let paydayFrequencyKey = "app.preferences.paydayFrequency"
    static let paydayAnchorDateKey = "app.preferences.paydayAnchorDate"
    static let paydayBudgetAmountKey = "app.preferences.paydayBudgetAmount"
    static let monthlyIncomeAmountKey = "app.preferences.monthlyIncomeAmount"
    static let pinnedCategoryIDsKey = "app.preferences.pinnedCategoryIDs"
    static let pacingEnabledKey = "app.preferences.pacingEnabled"
    static let pacingModeKey = "app.preferences.pacingMode"
    static let insightsPaceReferenceKey = "app.preferences.insightsPaceReference"
    static let insightsTimeframeKey = "app.preferences.insightsTimeframe"
    static let aiFeaturesEnabledKey = "app.preferences.aiFeaturesEnabled"
    static let aiCheckedTransactionIDsKey = "app.preferences.aiCheckedTransactionIDs"
    static let surplusAutoSaveEnabledKey = "app.preferences.surplusAutoSaveEnabled"
    static let surplusGoalAmountKey = "app.preferences.surplusGoalAmount"
    static let lastSurplusProcessedMonthKey = "app.preferences.lastSurplusProcessedMonth"
    static let faceIDEnabledKey = "app.preferences.faceIDEnabled"
    static let hideWidgetAmountsKey = "app.preferences.hideWidgetAmounts"
    static let homeHeroDisplayModeKey = "app.preferences.homeHeroDisplayMode"
    static let introAnimationEnabledKey = "app.preferences.introAnimationEnabled"
    static let cardTrackingEnabledKey = "app.preferences.cardTrackingEnabled"
    static let customTagsKey = "app.preferences.customTags"

    // Full Calendar Color & Threshold Settings
    static let calendarLowThresholdPercentKey = "app.preferences.calendar.lowThresholdPercent"
    static let calendarHighThresholdPercentKey = "app.preferences.calendar.highThresholdPercent"
    static let calendarLowColorKey = "app.preferences.calendar.lowColor"
    static let calendarMidColorKey = "app.preferences.calendar.midColor"
    static let calendarHighColorKey = "app.preferences.calendar.highColor"
    static let calendarTodayColorKey = "app.preferences.calendar.todayColor"

    // Local Alerts & Reminders
    static let alertsEnabledKey = "app.preferences.alerts.enabled"
    static let alertBudgetThresholdEnabledKey = "app.preferences.alerts.budgetThresholdEnabled"
    static let alertBudgetThresholdPercentKey = "app.preferences.alerts.budgetThresholdPercent"
    static let alertCategoryThresholdEnabledKey = "app.preferences.alerts.categoryThresholdEnabled"
    static let alertCategoryThresholdPercentKey = "app.preferences.alerts.categoryThresholdPercent"
    static let alertSpendAmountEnabledKey = "app.preferences.alerts.spendAmountEnabled"
    static let alertSpendAmountValueKey = "app.preferences.alerts.spendAmountValue"
    static let alertBillReminderEnabledKey = "app.preferences.alerts.billReminderEnabled"
    static let alertBillReminderDaysKey = "app.preferences.alerts.billReminderDays"
    static let alertStreakEnabledKey = "app.preferences.alerts.streakEnabled"
    static let alertStreakDaysKey = "app.preferences.alerts.streakDays"
    static let alertStreakLowSpendCapKey = "app.preferences.alerts.streakLowSpendCap"
    static let alertWeeklyRecapEnabledKey = "app.preferences.alerts.weeklyRecapEnabled"
    static let alertFiredKeysKey = "app.preferences.alerts.firedKeys"

    static var isIntroAnimationEnabled: Bool {
        if UserDefaults.standard.object(forKey: introAnimationEnabledKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: introAnimationEnabledKey)
    }

    static var isCardTrackingEnabled: Bool {
        UserDefaults.standard.bool(forKey: cardTrackingEnabledKey)
    }

    static var isAIFeaturesEnabled: Bool {
        if UserDefaults.standard.object(forKey: aiFeaturesEnabledKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: aiFeaturesEnabledKey)
    }

    static func aiCheckedTransactionIDs() -> Set<String> {
        let raw = UserDefaults.standard.string(forKey: aiCheckedTransactionIDsKey) ?? ""
        return Set(raw.split(separator: ",").map(String.init).filter { !$0.isEmpty })
    }

    static func markTransactionAIChecked(_ id: UUID) {
        var ids = Array(aiCheckedTransactionIDs())
        let key = id.uuidString
        guard !ids.contains(key) else { return }
        ids.append(key)
        if ids.count > 500 {
            ids = Array(ids.suffix(500))
        }
        UserDefaults.standard.set(ids.joined(separator: ","), forKey: aiCheckedTransactionIDsKey)
    }

    static func unlockedMonthKeys() -> Set<String> {
        let raw = UserDefaults.standard.string(forKey: unlockedMonthsKey) ?? ""
        return Set(raw.split(separator: ",").map(String.init).filter { !$0.isEmpty })
    }

    static func unlockMonth(_ monthKey: String) {
        var keys = unlockedMonthKeys()
        keys.insert(monthKey)
        UserDefaults.standard.set(keys.sorted().joined(separator: ","), forKey: unlockedMonthsKey)
    }

    static let supportedHomeCurrencies: [String] = [
        "USD", "EUR", "GBP", "CAD", "AUD", "JPY", "CHF", "MXN"
    ]

    static var defaultCurrencyCode: String {
        get {
            let stored = UserDefaults.standard.string(forKey: defaultCurrencyKey)
            if let stored, !stored.isEmpty {
                return stored.uppercased()
            }
            return Locale.current.currency?.identifier ?? "USD"
        }
        set {
            UserDefaults.standard.set(newValue.uppercased(), forKey: defaultCurrencyKey)
        }
    }

    static var autoConvertCurrencies: Bool {
        get {
            if UserDefaults.standard.object(forKey: autoConvertFXKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: autoConvertFXKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: autoConvertFXKey)
        }
    }
}
