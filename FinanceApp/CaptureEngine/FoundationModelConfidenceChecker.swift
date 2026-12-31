import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Raw independent extraction emitted by the blind on-device Apple Intelligence extractor.
nonisolated struct AIExtractedFields: Sendable, Equatable {
    let isRealTransaction: Bool
    let amount: Decimal?
    let currencyCode: String?
    let merchant: String?
    let direction: TransactionDirection?
    let note: String
}

/// Result from the blind on-device Apple Intelligence vs. regex cross-check.
nonisolated struct AIConfidenceCheckResult: Sendable, Equatable {
    let score: Double
    let reason: String
    let aiMerchant: String?
    let aiAmount: Decimal?
    let aiCurrencyCode: String?
    let aiDirection: TransactionDirection?
    let allChecksAgreed: Bool
}

/// Blind on-device cross-verifier using Apple Intelligence (`FoundationModels`).
///
/// Unlike a "does this look right?" prompt (which causes confirmation bias on small 3B models),
/// this checker receives **only** the raw notification text, independently extracts
/// `{ isRealTransaction, amount, currencyCode, merchant, type }`, and lets deterministic
/// Swift code compare the AI extraction against the regex extraction.
///
/// Zero cloud calls; gracefully returns `nil` when Apple Intelligence is disabled,
/// unsupported, or fails.
nonisolated enum FoundationModelConfidenceChecker {

    #if canImport(FoundationModels)
    @Generable
    struct IndependentExtraction {
        @Guide(description: "True ONLY if this is a real payment, purchase, refund, deposit, or card charge notification. False for promos, offers, balance statements, OTP/login codes, statement-ready notices, or payment reminders.")
        let isRealTransaction: Bool

        @Guide(description: "Exact numeric transaction amount (e.g. 5.00 or 28.82). Do NOT use a balance, credit limit, reward points, or order ID. Use 0 if none or not a transaction.")
        let amount: Double

        @Guide(description: "3-letter ISO currency code if shown (USD, EUR, GBP, CAD, JPY, etc.), or empty string if only a symbol or unspecified.")
        let currencyCode: String

        @Guide(description: "Clean business/merchant name ONLY. Strip alert prefixes (e.g. 'Refund Alert'), payment tags ('SQ *'), and locations ('in San Francisco, CA'). Empty string if none.")
        let merchant: String

        @Guide(description: "Exactly one word: purchase, refund, income, transfer, payment, or declined.")
        let type: String

        @Guide(description: "Short reason under 12 words ONLY if isRealTransaction is false; otherwise empty string.")
        let note: String
    }
    #endif

    static var isAvailable: Bool {
        AIModelRuntime.isAvailable
    }

    /// Runs the blind on-device extractor on a raw notification and returns structured fields
    /// without comparing against regex. Used both by `verify(...)` and by the Review Queue's
    /// manual "Extract with AI" button.
    static func extractDetails(
        cleanedText: String,
        sourceApp: String? = nil,
        rawTitle: String? = nil
    ) async -> AIExtractedFields? {
        #if canImport(FoundationModels)
        guard isAvailable else { return nil }
        let snippet = AIModelRuntime.safeSnippet(from: cleanedText, maxFraction: 0.35, floorChars: 1200, ceilingChars: 3500)
        guard !snippet.isEmpty else { return nil }

        let session = LanguageModelSession(
            instructions: """
            Extract the transaction details from this notification sent by a user-selected bank, card, Wallet, or merchant app.
            Assume it is a real transaction UNLESS it is clearly a promo/offer, balance statement, OTP/login code, statement-ready notice, or payment reminder.
            Accept ISO currency codes without symbols (e.g. "USD 28.82", "EUR 14.50") just like $/€/£ amounts.
            Keep merchant clean and grounded in the notification text—strip alert prefixes, payment processor tags, and city/state locations ("in CITY, ST").
            Examples:
            - "Refund Alert Amazon Refund - USD 28.82" → isRealTransaction: true, amount: 28.82, currencyCode: "USD", merchant: "Amazon Refund", type: "refund", note: ""
            - "Your Debit card XXXX was used for an online purchase of $5.00 at ROBLOX ADS* CHARGE in San Jose, CA." → isRealTransaction: true, amount: 5.00, currencyCode: "USD", merchant: "ROBLOX ADS* CHARGE", type: "purchase", note: ""
            - "Your available balance is USD 1,450.22" → isRealTransaction: false, amount: 0, currencyCode: "", merchant: "", type: "purchase", note: "Balance statement"
            - "Save $20 on your next order this weekend" → isRealTransaction: false, amount: 0, currencyCode: "", merchant: "", type: "purchase", note: "Promotional offer"
            """
        )

        var promptLines: [String] = []
        if let rawTitle, !rawTitle.isEmpty { promptLines.append("Title: \(rawTitle)") }
        if let sourceApp, !sourceApp.isEmpty { promptLines.append("App: \(sourceApp)") }
        promptLines.append("Notification: \(snippet)")

        do {
            let response = try await session.respond(
                to: promptLines.joined(separator: "\n"),
                generating: IndependentExtraction.self
            )
            let ai = response.content
            let merchantTrimmed = ai.merchant.trimmingCharacters(in: .whitespacesAndNewlines)
            let currencyTrimmed = ai.currencyCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let amountDecimal: Decimal? = ai.amount > 0 ? Decimal(string: String(format: "%.2f", ai.amount)) : nil
            return AIExtractedFields(
                isRealTransaction: ai.isRealTransaction,
                amount: amountDecimal,
                currencyCode: currencyTrimmed.count == 3 ? currencyTrimmed : nil,
                merchant: merchantTrimmed.isEmpty ? nil : merchantTrimmed,
                direction: parseDirection(ai.type),
                note: ai.note.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    static func verify(
        cleanedText: String,
        amount: Decimal,
        currencyCode: String,
        merchant: String,
        rawMerchant: String? = nil,
        direction: TransactionDirection,
        isPending: Bool = false,
        sourceApp: String? = nil,
        cardHint: String? = nil,
        rawTitle: String? = nil,
        categoryName: String? = nil,
        seenMerchantBefore: Bool = false,
        seenCount: Int = 0,
        typicalAmountHint: String? = nil
    ) async -> AIConfidenceCheckResult? {
        #if canImport(FoundationModels)
        guard isAvailable else { return nil }

        let snippet = AIModelRuntime.safeSnippet(from: cleanedText, maxFraction: 0.35, floorChars: 1200, ceilingChars: 3500)
        guard !snippet.isEmpty else { return nil }

        guard let extracted = await extractDetails(
            cleanedText: snippet,
            sourceApp: sourceApp,
            rawTitle: rawTitle
        ) else {
            return nil
        }
        let ai = IndependentExtraction(
            isRealTransaction: extracted.isRealTransaction,
            amount: extracted.amount.map { NSDecimalNumber(decimal: $0).doubleValue } ?? 0,
            currencyCode: extracted.currencyCode ?? "",
            merchant: extracted.merchant ?? "",
            type: extracted.direction?.rawValue ?? "",
            note: extracted.note
        )
        return compare(
            ai: ai,
            cleanedText: snippet,
            rawTitle: rawTitle,
            regexAmount: amount,
            regexCurrency: currencyCode.uppercased(),
            regexMerchant: merchant,
            regexRawMerchant: rawMerchant,
            regexDirection: direction
        )
        #else
        return nil
        #endif
    }

    // MARK: - Deterministic AI vs. Regex Comparison

    #if canImport(FoundationModels)
    private static func compare(
        ai: IndependentExtraction,
        cleanedText: String,
        rawTitle: String?,
        regexAmount: Decimal,
        regexCurrency: String,
        regexMerchant: String,
        regexRawMerchant: String?,
        regexDirection: TransactionDirection
    ) -> AIConfidenceCheckResult {
        let combinedLower = "\(rawTitle ?? "") \(cleanedText)".lowercased()
        let hasBalanceOrPromoCue = [
            "available balance", "current balance", "your balance", "account balance",
            "credit limit", "available credit", "reward points", "otp", "one-time",
            "verification code", "save $", "% off", "promo", "coupon", "minimum spend",
            "order id", "order #", "login alert", "statement is ready", "payment due reminder",
            "flash sale", "on your next order"
        ].contains { combinedLower.contains($0) }

        let aiMerchantTrimmed = ai.merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let aiCurrencyTrimmed = ai.currencyCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let aiAmountDecimal: Decimal? = ai.amount > 0 ? Decimal(string: String(format: "%.2f", ai.amount)) : nil
        let aiDirection = parseDirection(ai.type)

        var score = 0.95
        var mismatches: [String] = []

        // 1. Real transaction check (guard against rare false non-transaction flags on clean alerts).
        let amountLiterallyPresent = textContainsAmount(regexAmount, in: combinedLower)
        let hasClearTxVerb = [
            "refund", "refunded", "credited", "purchase", "purchased",
            "charge", "charged", "spent", "paid", "payment", "approved", "authorized", "transaction"
        ].contains { combinedLower.contains($0) }

        if !ai.isRealTransaction {
            if hasBalanceOrPromoCue || !(amountLiterallyPresent && hasClearTxVerb) {
                score = min(score, 0.42)
                let note = ai.note.trimmingCharacters(in: .whitespacesAndNewlines)
                mismatches.append(note.isEmpty ? "AI flagged as promo, balance, or non-transaction" : "AI flagged: \(note)")
            }
        }

        // 2. Amount comparison (±$0.01 tolerance for floating-point representation).
        let regexDouble = NSDecimalNumber(decimal: regexAmount).doubleValue
        if let aiAmt = aiAmountDecimal {
            let aiDouble = NSDecimalNumber(decimal: aiAmt).doubleValue
            if abs(aiDouble - regexDouble) > 0.01 {
                score = min(score, 0.50)
                let rText = BudgetCalculations.compactCurrency(regexAmount, code: regexCurrency)
                let aText = BudgetCalculations.compactCurrency(aiAmt, code: aiCurrencyTrimmed.count == 3 ? aiCurrencyTrimmed : regexCurrency)
                mismatches.append("Amount mismatch (regex \(rText) vs AI \(aText))")
            }
        } else if !mismatches.contains(where: { $0.hasPrefix("AI flagged") }) && !amountLiterallyPresent {
            score = min(score, 0.55)
            mismatches.append("AI could not confirm the transaction amount")
        }

        // 3. Currency code comparison (only when AI explicitly found a 3-letter ISO code).
        if aiCurrencyTrimmed.count == 3,
           aiCurrencyTrimmed.allSatisfy({ $0.isLetter }),
           aiCurrencyTrimmed != regexCurrency,
           combinedLower.contains(aiCurrencyTrimmed.lowercased()) {
            score = min(score, 0.72)
            mismatches.append("Currency mismatch (regex \(regexCurrency) vs AI \(aiCurrencyTrimmed))")
        }

        // 4. Merchant comparison (compares against both canonical and raw extracted names).
        if !aiMerchantTrimmed.isEmpty {
            let aiGrounded = isMerchantGrounded(aiMerchantTrimmed, in: combinedLower)
            if aiGrounded {
                let matchesClean = merchantsAgree(regexMerchant, aiMerchantTrimmed)
                let matchesRaw = regexRawMerchant.map { merchantsAgree($0, aiMerchantTrimmed) } ?? false
                if !matchesClean && !matchesRaw {
                    score = min(score, 0.60)
                    mismatches.append("Merchant mismatch (regex '\(regexMerchant)' vs AI '\(aiMerchantTrimmed)')")
                }
            }
        }

        // 5. Direction comparison.
        if let aiDirection, aiDirection != regexDirection {
            score = min(score, 0.65)
            mismatches.append("Type mismatch (regex \(regexDirection.displayName) vs AI \(aiDirection.displayName))")
        }

        let allAgreed = mismatches.isEmpty
        let finalReason = allAgreed
            ? "Verified: regex & AI agree"
            : mismatches.joined(separator: "; ")

        return AIConfidenceCheckResult(
            score: score,
            reason: finalReason,
            aiMerchant: aiMerchantTrimmed.isEmpty ? nil : aiMerchantTrimmed,
            aiAmount: aiAmountDecimal,
            aiCurrencyCode: aiCurrencyTrimmed.count == 3 ? aiCurrencyTrimmed : nil,
            aiDirection: aiDirection,
            allChecksAgreed: allAgreed
        )
    }

    private static func parseDirection(_ raw: String) -> TransactionDirection? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "purchase", "charge", "spent": return .purchase
        case "refund", "return", "credit": return .refund
        case "income", "deposit", "payroll": return .income
        case "transfer": return .transfer
        case "payment", "cardpayment", "bill": return .cardPayment
        case "declined": return .declined
        default: return nil
        }
    }

    private static func isMerchantGrounded(_ aiMerchant: String, in lowerText: String) -> Bool {
        let tokens = MerchantNormalizer.normalizedPattern(for: aiMerchant)
            .split(separator: " ")
            .map(String.init)
            .filter { $0.count >= 3 }
        if tokens.isEmpty { return false }
        return tokens.contains { lowerText.contains($0) }
    }

    private static func merchantsAgree(_ a: String, _ b: String) -> Bool {
        let normA = stripMerchantNoise(a)
        let normB = stripMerchantNoise(b)
        if normA.isEmpty || normB.isEmpty { return false }
        if normA == normB { return true }
        if normA.contains(normB) || normB.contains(normA) { return true }
        if MerchantNormalizer.similarity(normA, normB) >= 0.50 { return true }

        let tokensA = Set(normA.split(separator: " ").map(String.init).filter { $0.count >= 4 })
        let tokensB = Set(normB.split(separator: " ").map(String.init).filter { $0.count >= 4 })
        return !tokensA.intersection(tokensB).isEmpty
    }

    private static func stripMerchantNoise(_ raw: String) -> String {
        var text = MerchantNormalizer.normalizedPattern(for: raw)
        let noiseSuffixes = [" refund", " return", " credit", " purchase", " charge", " payment", " order", " ads"]
        var changed = true
        while changed {
            changed = false
            for suffix in noiseSuffixes where text.hasSuffix(suffix) {
                text = String(text.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
                changed = true
            }
        }
        return text
    }

    private static func textContainsAmount(_ amount: Decimal, in lowerText: String) -> Bool {
        let doubleVal = NSDecimalNumber(decimal: amount).doubleValue
        guard doubleVal > 0 else { return false }
        let twoDecimal = String(format: "%.2f", doubleVal)
        let whole = String(format: "%.0f", doubleVal)
        let stripped = lowerText.replacingOccurrences(of: ",", with: "")
        return stripped.contains(twoDecimal) || (doubleVal.rounded() == doubleVal && stripped.contains(whole))
    }
    #endif
}
