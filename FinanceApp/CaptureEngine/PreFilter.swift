import Foundation

/// Outcome of the fast deterministic gate before extraction runs.
nonisolated enum PreFilterDecision: Sendable, Equatable {
    case pass
    case reject(reason: String)
    case redactedPreview(reason: String)
}

/// Fast (<1 ms) high-recall filter that drops obvious OTP codes, login alerts,
/// marketing promos, and detects lock-screen redacted notification placeholders.
nonisolated enum PreFilter {

    private static let redactedPatterns: [String] = [
        "you have a new notification",
        "new notification",
        "you have a new message",
        "new message",
        "content hidden",
        "notification content hidden",
        "locked by face id"
    ]

    private static let otpKeywords: [String] = [
        "verification code",
        "one-time password",
        "one-time passcode",
        "one time passcode",
        "security code",
        "passcode is",
        "2fa code",
        "do not share this code",
        "sign-in attempt",
        "login code",
        "authentication code"
    ]

    private static let nonPurchaseAlerts: [String] = [
        "new device signed in",
        "password was changed",
        "password changed",
        "your monthly statement is ready",
        "statement is now available",
        "statement is ready",
        "estatements are ready",
        "paperless statement",
        "auto-pay is scheduled",
        "payment due reminder",
        "minimum payment due"
    ]

    private static let promoKeywords: [String] = [
        "earn 5x points",
        "earn 3x points",
        "pre-approved",
        "you're invited to apply",
        "limited time offer",
        "refer a friend",
        "special financing offer",
        "activate your bonus"
    ]

    private static let transactionVerbs: [String] = [
        "charged", "spent", "purchase", "transaction", "approved",
        "authorized", "authorization", "declined", "refund", "refunded",
        "credit", "deposit", "deposited", "withdrawn", "withdrawal",
        "sent you", "you sent", "received", "paid", "order total",
        "debit", "payment of", "amount:", "total:", "at "
    ]

    static func evaluate(cleanedText: String, payload: CapturePayload, defaultCurrency: String) -> PreFilterDecision {
        // Structured Apple Pay Wallet taps and manual test inputs always pass.
        if payload.sourceType == .wallet && payload.structuredAmount != nil {
            return .pass
        }

        let lower = cleanedText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.isEmpty {
            return .reject(reason: "empty_text")
        }

        // Catch redacted lock-screen previews so Capture Health can warn the user clearly.
        if payload.sourceType == .notification,
           redactedPatterns.contains(where: { lower == $0 || (lower.count < 45 && lower.contains($0)) }) {
            return .redactedPreview(reason: "Hidden lock-screen preview from \(payload.sourceAppOrSender)")
        }

        let currencyMatches = DecimalParser.extractMatches(from: cleanedText, defaultCurrency: defaultCurrency)
        let hasAmount = !currencyMatches.isEmpty
        let hasTransactionVerb = transactionVerbs.contains(where: { lower.contains($0) })

        // Reject OTP/2FA messages unless they explicitly contain a currency amount.
        if otpKeywords.contains(where: { lower.contains($0) }) && !hasAmount {
            return .reject(reason: "otp_code")
        }

        // Reject pure login / statement-ready reminders when there is no transaction verb or amount.
        if nonPurchaseAlerts.contains(where: { lower.contains($0) }) && !hasStrongPurchaseLanguage(lower) {
            return .reject(reason: "account_reminder")
        }

        // Reject obvious promotional alerts unless tied to an actual purchase/charge.
        if promoKeywords.contains(where: { lower.contains($0) }) && !hasStrongPurchaseLanguage(lower) {
            return .reject(reason: "promo")
        }

        if hasAmount || hasTransactionVerb {
            return .pass
        }

        return .reject(reason: "no_financial_signal")
    }

    private static func hasStrongPurchaseLanguage(_ lower: String) -> Bool {
        let strong = [
            "you spent", "you made a", "charged ", "purchase of",
            "purchase at", "transaction of", "transaction at",
            "approved for", "declined for", "refund of", "refund from"
        ]
        return strong.contains(where: { lower.contains($0) })
    }
}
