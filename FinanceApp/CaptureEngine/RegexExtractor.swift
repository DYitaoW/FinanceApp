import Foundation

/// Deterministic, 100% local regex extractor used both during Phase 1 core system
/// development (before FoundationModels LLM integration is layered on) and as the
/// permanent offline fallback when Apple Intelligence is disabled or unavailable.
nonisolated struct RegexExtractor: TransactionExtracting {
    let parserVersion = "regex-v1.0"

    func extract(from cleanedText: String, payload: CapturePayload, defaultCurrency: String) async -> ParsedCandidate {
        // Fast path for structured Apple Pay Wallet Transaction triggers.
        if payload.sourceType == .wallet, let amount = payload.structuredAmount {
            let merchant = payload.structuredMerchant?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown Merchant"
            let currency = (payload.structuredCurrency ?? defaultCurrency).uppercased()
            let last4 = extractLast4(from: payload.structuredCardName ?? "")
            return ParsedCandidate(
                direction: .purchase,
                isPending: false,
                amount: amount,
                currencyCode: currency,
                rawMerchant: merchant,
                cardHint: payload.structuredCardName,
                last4: last4,
                suggestedCategoryName: MerchantCategorizer.match(for: merchant).category,
                confidenceScore: 0.98,
                reviewReason: nil,
                reasoning: "Structured Apple Pay Wallet transaction payload.",
                parserVersion: "wallet-v1.0"
            )
        }

        let lower = cleanedText.lowercased()
        let direction = classifyDirection(lower)
        let isPending = detectPending(lower)

        let matches = DecimalParser.extractMatches(from: cleanedText, defaultCurrency: defaultCurrency)
        let chosenMatch = selectPrimaryAmount(matches: matches, in: cleanedText)
        let rawMerchant = extractMerchant(from: cleanedText, fallbackSender: payload.sourceAppOrSender)
        let last4 = extractLast4(from: cleanedText)
        let cardHint = extractCardHint(from: cleanedText, last4: last4, fallbackSender: payload.sourceAppOrSender)

        var confidence = 0.0
        var reviewReason: ReviewReason?

        if direction == .nonTransaction {
            return ParsedCandidate(
                direction: .nonTransaction,
                isPending: false,
                amount: nil,
                currencyCode: nil,
                rawMerchant: nil,
                cardHint: nil,
                last4: nil,
                suggestedCategoryName: nil,
                confidenceScore: 0.90,
                reviewReason: nil,
                reasoning: "Classified as non-transaction alert (balance/reminder/info).",
                parserVersion: parserVersion
            )
        }

        if chosenMatch != nil { confidence += 0.45 }
        if rawMerchant != nil && !(rawMerchant?.isEmpty ?? true) { confidence += 0.30 }
        if direction == .purchase || direction == .refund || direction == .income { confidence += 0.15 }
        if last4 != nil { confidence += 0.10 }

        if chosenMatch == nil {
            reviewReason = .verifyAmount
            confidence = min(confidence, 0.45)
        } else if direction == .declined {
            reviewReason = .declinedCheck
        } else if direction == .cardPayment || direction == .transfer {
            // Valid non-spending classification; keep out of spending totals.
            reviewReason = nil
        } else if rawMerchant == nil || rawMerchant == payload.sourceAppOrSender {
            reviewReason = .lowConfidence
            confidence = min(confidence, 0.72)
        }

        return ParsedCandidate(
            direction: direction,
            isPending: isPending,
            amount: chosenMatch?.amount,
            currencyCode: chosenMatch?.currencyCode ?? defaultCurrency,
            rawMerchant: rawMerchant,
            cardHint: cardHint,
            last4: last4,
            suggestedCategoryName: MerchantCategorizer.match(for: rawMerchant ?? "").category,
            confidenceScore: confidence,
            reviewReason: reviewReason,
            reasoning: "Extracted deterministically via \(parserVersion).",
            parserVersion: parserVersion
        )
    }

    // MARK: - Direction & Pending

    private func classifyDirection(_ lower: String) -> TransactionDirection {
        if lower.contains("declined") || lower.contains("was not approved") || lower.contains("insufficient funds") {
            return .declined
        }
        if lower.contains("refund") || lower.contains("return credit") || lower.contains("credited back") {
            return .refund
        }
        if lower.contains("thank you for your payment") || lower.contains("payment to your") || lower.contains("credit card payment") || lower.contains("card payment received") {
            return .cardPayment
        }
        if lower.contains("direct deposit") || lower.contains("payroll") || lower.contains("salary") {
            return .income
        }
        if lower.contains("transfer between") || lower.contains("internal transfer") || lower.contains("transferred from") || lower.contains("transferred to") {
            return .transfer
        }
        if (lower.contains("available balance") || lower.contains("current balance") || lower.contains("your balance is"))
            && !lower.contains("spent") && !lower.contains("charged") && !lower.contains("purchase") && !lower.contains("transaction") {
            return .nonTransaction
        }
        return .purchase
    }

    private func detectPending(_ lower: String) -> Bool {
        let cues = ["pending", "pre-auth", "preauth", "temporary authorization", "authorization hold", "authorized a charge"]
        return cues.contains(where: { lower.contains($0) })
    }

    // MARK: - Amount Selection (Avoids Balances & Credit Limits)

    private func selectPrimaryAmount(matches: [CurrencyMatch], in text: String) -> CurrencyMatch? {
        guard !matches.isEmpty else { return nil }
        if matches.count == 1 { return matches[0] }

        let badContext = ["balance", "credit limit", "available credit", "available balance", "over ", "exceeds "]
        let goodContext = ["spent", "charged", "purchase", "transaction", "total", "refund", "payment of", "authorized", "approved", "amount"]

        var bestMatch = matches[0]
        var bestScore = Int.min

        for match in matches {
            let start = text.index(match.range.lowerBound, offsetBy: -32, limitedBy: text.startIndex) ?? text.startIndex
            let prefix = String(text[start..<match.range.lowerBound]).lowercased()
            var score = 0
            if badContext.contains(where: { prefix.contains($0) }) { score -= 50 }
            if goodContext.contains(where: { prefix.contains($0) }) { score += 30 }
            if match.range.lowerBound < text.index(text.startIndex, offsetBy: min(80, text.count)) {
                score += 5
            }
            if score > bestScore {
                bestScore = score
                bestMatch = match
            }
        }
        return bestMatch
    }

    // MARK: - Merchant & Card Extraction

    private func extractMerchant(from text: String, fallbackSender: String) -> String? {
        let patterns = [
            #"(?i)\b(?:transaction|purchase|charge|charged|spent|approved|authorized|payment|order|refund|used)\b.{0,32}?\b(?:at|with|from|to)\s+([^\n,;!]+?)(?=\s+(?:in|on|at|using|for|with|card|ending|acct|account|is|was|has|near)\b|[,;!\n]|\.\s|\.$|$)"#,
            #"(?i)\bmerchant\s*:\s*([^\n]+)"#,
            #"(?i)\bat\s+([A-Z0-9][A-Za-z0-9 &*'\-#/+:.()]{1,64}?)(?=\s+(?:in|on|using|with|card|ending|for|is|was|has|near)\b|[,;!\n]|\.\s|\.$|$)"#,
            #"(?i)\b(?:refund|purchase|charge|transaction|payment)\s+alert\s*[:\-]?\s*([A-Z0-9][A-Za-z0-9 &*'\-#/]{2,48}?)(?:\s*[-–—:]\s*(?:[A-Z]{3}\s*|[$€£¥])\d|\s+(?:for|of)\s+(?:[A-Z]{3}\s*|[$€£¥])\d|[.,;\n]|$)"#
        ]

        let rejected: Set<String> = [
            "your card", "debit card", "credit card", "your account",
            "online", "merchant", "a merchant", "the merchant", "this merchant"
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            if let match = regex.firstMatch(in: text, range: range),
               let swiftRange = Range(match.range(at: 1), in: text) {
                var candidate = String(text[swiftRange])
                    .trimmingCharacters(in: CharacterSet(charactersIn: " .,:;-"))
                // Defensively strip trailing location suffixes ("in CITY, ST") if a Merchant: line included one.
                if let locRegex = try? NSRegularExpression(pattern: #"\s+in\s+.+$"#, options: [.caseInsensitive]) {
                    candidate = locRegex.stringByReplacingMatches(
                        in: candidate,
                        range: NSRange(candidate.startIndex..., in: candidate),
                        withTemplate: ""
                    ).trimmingCharacters(in: CharacterSet(charactersIn: " .,:;-"))
                }
                if candidate.count >= 2 && !rejected.contains(candidate.lowercased()) {
                    return candidate
                }
            }
        }

        let trimmedSender = fallbackSender.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedSender.isEmpty ? nil : trimmedSender
    }

    private func extractLast4(from text: String) -> String? {
        let patterns = [
            #"(?i)(?:ending in|ending|acct|account|card|••|\*{2,4})\s*(\d{4})\b"#,
            #"\b\*{2,4}(\d{4})\b"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            if let match = regex.firstMatch(in: text, range: range),
               let swiftRange = Range(match.range(at: 1), in: text) {
                return String(text[swiftRange])
            }
        }
        return nil
    }

    private func extractCardHint(from text: String, last4: String?, fallbackSender: String) -> String? {
        let issuer = fallbackSender.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last4 {
            if !issuer.isEmpty {
                return "\(issuer) ••\(last4)"
            }
            return "••\(last4)"
        }
        return issuer.isEmpty ? nil : issuer
    }
}
