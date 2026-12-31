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
        "verify your",
        "one-time password",
        "one-time passcode",
        "one time passcode",
        "one-time code",
        "one time code",
        "security code",
        "passcode is",
        "passcode:",
        "code is",
        "code:",
        "verification pin",
        "two-factor",
        "two factor",
        "do not share this code",
        "don't share this code",
        "never share this code",
        "do not share this otp",
        "don't share this otp",
        "sign-in attempt",
        "sign in attempt",
        "login attempt",
        "login code",
        "authentication code",
        "access code",
        "reset code",
        "confirmation code",
        "authorization code",
        "temporary code",
        "temp code",
        "code to verify",
        "passcode to sign in"
    ]

    /// Matches standalone 2FA/OTP/MFA acronyms without matching inside unrelated words (e.g. "hotspot").
    private static let otpAcronymRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\b(?:otp|2fa|mfa)\b"#,
        options: [.caseInsensitive]
    )

    /// Matches a bare 5–8 digit code with no currency symbol prefix/suffix and no decimal separator.
    private static let standaloneCodeRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?<![\$€£¥.,\d])\b\d{5,8}\b(?![.,\d])"#,
        options: []
    )

    private static let nonPurchaseAlerts: [String] = [
        "new device signed in",
        "unrecognized sign-in",
        "password was changed",
        "password changed",
        "password reset",
        "email address was changed",
        "phone number was changed",
        "card has been locked",
        "card is locked",
        "card unlocked",
        "card activated",
        "card is on the way",
        "your monthly statement is ready",
        "statement is now available",
        "statement is ready",
        "estatements are ready",
        "paperless statement",
        "auto-pay is scheduled",
        "autopay is scheduled",
        "payment due reminder",
        "payment is due",
        "minimum payment due",
        "daily balance summary",
        "weekly balance summary",
        "your available balance is",
        "your current balance is",
        "balance alert",
        "low balance",
        "out for delivery",
        "has shipped",
        "package delivered",
        "tracking number",
        "rate your experience",
        "how did we do"
    ]

    private static let promoKeywords: [String] = [
        "earn 5x points",
        "earn 3x points",
        "earn up to",
        "pre-approved",
        "you're invited to apply",
        "limited time offer",
        "refer a friend",
        "special financing offer",
        "activate your bonus",
        "flash sale",
        "free delivery on your next",
        "on your next order",
        "cashback offer",
        "% off",
        "% back",
        "use promo code",
        "coupon code",
        "bonus points",
        "sweepstakes",
        "unsubscribe"
    ]

    private static let transactionVerbs: [String] = [
        "charged", "spent", "purchase", "transaction", "approved",
        "authorized", "authorization", "declined", "refund", "refunded",
        "credit", "deposit", "deposited", "withdrawn", "withdrawal",
        "sent you", "you sent", "received", "paid", "order total",
        "debit", "payment of", "amount:", "total:"
    ]

    static func evaluate(cleanedText: String, payload: CapturePayload, defaultCurrency: String) -> PreFilterDecision {
        // Structured Apple Pay Wallet taps and manual test inputs always pass.
        if payload.sourceType == .wallet && payload.structuredAmount != nil {
            return .pass
        }

        let trimmed = cleanedText.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.isEmpty {
            return .reject(reason: "empty_text")
        }

        // Catch redacted lock-screen previews so Capture Health can warn the user clearly.
        if payload.sourceType == .notification,
           redactedPatterns.contains(where: { lower == $0 || (lower.count < 45 && lower.contains($0)) }) {
            return .redactedPreview(reason: "Hidden lock-screen preview from \(payload.sourceAppOrSender)")
        }

        let currencyMatches = DecimalParser.extractMatches(from: trimmed, defaultCurrency: defaultCurrency)
        let hasAmount = !currencyMatches.isEmpty
        let hasTransactionVerb = transactionVerbs.contains(where: { lower.contains($0) })
        let fullRange = NSRange(trimmed.startIndex..., in: trimmed)
        let hasOTPAcronym = otpAcronymRegex?.firstMatch(in: trimmed, range: fullRange) != nil
        let hasStandaloneCode = standaloneCodeRegex?.firstMatch(in: trimmed, range: fullRange) != nil

        // Always reject OTP / verification / 2FA alerts straight to Filtered Out, even when
        // a 3DS check mentions a purchase amount (the real charge sends its own alert).
        let isExplicitOTP = otpKeywords.contains(where: { lower.contains($0) }) || hasOTPAcronym
        if isExplicitOTP {
            return .reject(reason: "otp_code")
        }

        // Bare 5–8 digit code with no currency symbol and no decimals is a clear non-transaction
        // (OTP, tracking/reference stub, PIN reset, etc.) when no real currency amount is present.
        if hasStandaloneCode && !hasAmount {
            return .reject(reason: "verification_code_digits")
        }

        // Reject pure login / security / shipping / statement-ready reminders unless tied to a purchase.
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
