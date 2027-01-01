import Foundation

/// Source channel that delivered a raw financial signal.
nonisolated enum CaptureSourceType: String, Codable, CaseIterable, Sendable {
    case wallet
    case notification
    case sms
    case email
    case manualTest

    var displayName: String {
        switch self {
        case .wallet: "Wallet"
        case .notification: "Alert"
        case .sms: "SMS"
        case .email: "Email"
        case .manualTest: "Test"
        }
    }

    /// Higher priority wins field-level merge conflicts during deduplication.
    var mergePriority: Int {
        switch self {
        case .wallet: 4
        case .notification: 3
        case .sms: 2
        case .email: 2
        case .manualTest: 1
        }
    }
}

/// Semantic direction of a captured financial event.
nonisolated enum TransactionDirection: String, Codable, CaseIterable, Sendable {
    case purchase
    case refund
    case cardPayment
    case transfer
    case income
    case declined
    case nonTransaction

    var displayName: String {
        switch self {
        case .purchase: "Purchase"
        case .refund: "Refund"
        case .cardPayment: "Card Payment"
        case .transfer: "Transfer"
        case .income: "Income"
        case .declined: "Declined"
        case .nonTransaction: "Non-Transaction"
        }
    }

    /// Only purchases (and optionally refunds netted separately) count toward spending totals.
    var countsAsSpending: Bool {
        self == .purchase
    }

    var defaultExcludedFromTotals: Bool {
        switch self {
        case .purchase, .refund:
            false
        case .cardPayment, .transfer, .income, .declined, .nonTransaction:
            true
        }
    }
}

/// Lifecycle state of a canonical Transaction row in the Ledger.
nonisolated enum VerificationState: String, Codable, CaseIterable, Sendable {
    case autoVerified
    case needsReview
    case userConfirmed
    case mergedArchive
    case discarded

    var displayName: String {
        switch self {
        case .autoVerified: "Auto-Verified"
        case .needsReview: "Needs Review"
        case .userConfirmed: "Confirmed"
        case .mergedArchive: "Merged"
        case .discarded: "Discarded"
        }
    }
}

/// Processing status of an immutable RawCaptureEvent.
nonisolated enum ProcessingStatus: String, Codable, CaseIterable, Sendable {
    case pending
    case filteredOut
    case parsed
    case merged
    case needsReview
    case failed
    case ignoredByUser
}

/// Reason a capture was routed to the Needs Review inbox.
nonisolated enum ReviewReason: String, Codable, CaseIterable, Sendable {
    case verifyAmount
    case verifyDirection
    case possibleDuplicate
    case pendingTipUpdate
    case holdReplacement
    case redactedPreview
    case unknownCard
    case declinedCheck
    case aiCategoryCheck
    case lowConfidence

    var badgeTitle: String {
        switch self {
        case .verifyAmount: "Verify Amount"
        case .verifyDirection: "Verify Type"
        case .possibleDuplicate: "Possible Duplicate"
        case .pendingTipUpdate: "Final Tip Update?"
        case .holdReplacement: "Hold Replaced?"
        case .redactedPreview: "Preview Hidden"
        case .unknownCard: "Confirm Card"
        case .declinedCheck: "Declined?"
        case .aiCategoryCheck: "AI Category"
        case .lowConfidence: "Needs Review"
        }
    }
}

/// Resolution state of a ReviewItem.
nonisolated enum ReviewStatus: String, Codable, CaseIterable, Sendable {
    case open
    case resolved
    case dismissed
}

/// Controls what the pacing tick marker and pace guidance represent on Budget bars.
nonisolated enum PacingMode: String, Codable, CaseIterable, Sendable {
    case linear
    case payday
    case historical
    case previousMonth
    case frontLoaded
    case weekendWeighted

    var displayName: String {
        switch self {
        case .linear: "Linear Daily"
        case .payday: "Payday"
        case .historical: "Historical Avg"
        case .previousMonth: "Last Month"
        case .frontLoaded: "Bills First"
        case .weekendWeighted: "Weekend Weighted"
        }
    }

    var tickLabel: String {
        switch self {
        case .linear, .payday, .weekendWeighted: "Today"
        case .historical: "Avg"
        case .previousMonth: "Last mo"
        case .frontLoaded: "Target"
        }
    }

    var shortHint: String {
        switch self {
        case .linear: "Even daily spend across the month."
        case .payday: "Tracks your active paycheck cycle."
        case .historical: "Matches your avg spend by today."
        case .previousMonth: "Compares to last month by today."
        case .frontLoaded: "Accounts for bills up front."
        case .weekendWeighted: "Allows 40% more on Fri–Sun."
        }
    }
}

/// Paycheck cycle cadence used for optional payday-based budget pacing.
nonisolated enum PaydayFrequency: String, Codable, CaseIterable, Sendable {
    case weekly
    case biweekly
    case semimonthly
    case monthly

    var displayName: String {
        switch self {
        case .weekly: "Weekly"
        case .biweekly: "Every 2 Weeks"
        case .semimonthly: "1st & 15th"
        case .monthly: "Monthly"
        }
    }
}

/// Frequency options for manually added recurring expenses/bills.
nonisolated enum RecurrenceFrequency: String, Codable, CaseIterable, Sendable {
    case weekly
    case biweekly
    case monthly
    case quarterly
    case yearly

    var displayName: String {
        switch self {
        case .weekly: "Weekly"
        case .biweekly: "Every 2 Weeks"
        case .monthly: "Monthly"
        case .quarterly: "Quarterly"
        case .yearly: "Yearly"
        }
    }

    func nextDate(after date: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .weekly:
            return calendar.date(byAdding: .day, value: 7, to: date) ?? date.addingTimeInterval(86400 * 7)
        case .biweekly:
            return calendar.date(byAdding: .day, value: 14, to: date) ?? date.addingTimeInterval(86400 * 14)
        case .monthly:
            return calendar.date(byAdding: .month, value: 1, to: date) ?? date.addingTimeInterval(86400 * 30)
        case .quarterly:
            return calendar.date(byAdding: .month, value: 3, to: date) ?? date.addingTimeInterval(86400 * 90)
        case .yearly:
            return calendar.date(byAdding: .year, value: 1, to: date) ?? date.addingTimeInterval(86400 * 365)
        }
    }

    func previousDate(before date: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .weekly:
            return calendar.date(byAdding: .day, value: -7, to: date) ?? date.addingTimeInterval(-86400 * 7)
        case .biweekly:
            return calendar.date(byAdding: .day, value: -14, to: date) ?? date.addingTimeInterval(-86400 * 14)
        case .monthly:
            return calendar.date(byAdding: .month, value: -1, to: date) ?? date.addingTimeInterval(-86400 * 30)
        case .quarterly:
            return calendar.date(byAdding: .month, value: -3, to: date) ?? date.addingTimeInterval(-86400 * 90)
        case .yearly:
            return calendar.date(byAdding: .year, value: -1, to: date) ?? date.addingTimeInterval(-86400 * 365)
        }
    }
}
