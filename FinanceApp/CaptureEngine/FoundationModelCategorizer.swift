import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Temporary diagnostic log stored in UserDefaults (zero SwiftData migration needed).
/// Shows exactly whether Apple Intelligence fired, was skipped, returned Other, or failed.
nonisolated enum AIDiagnosticLog {
    static let defaultsKey = "app.debug.lastAIDiagnostic"
    static let didUseKey = "app.debug.lastAIDidUse"

    static func record(_ message: String, didUse: Bool) {
        UserDefaults.standard.set(message, forKey: defaultsKey)
        UserDefaults.standard.set(didUse, forKey: didUseKey)
    }
}

/// Output from the on-device Apple Intelligence merchant/category fallback.
nonisolated struct AICategorySuggestion: Sendable, Equatable {
    let cleanMerchant: String
    let categoryName: String
}

/// Layer 4 on-device categorizer using Apple Intelligence (`FoundationModels`).
/// Invoked ONLY when user `MerchantAlias`, `MerchantCatalog`, and word-boundary
/// keyword rules all return `"Other"`. Zero cloud calls; gracefully returns `nil`
/// if Apple Intelligence is disabled or unsupported.
nonisolated enum FoundationModelCategorizer {

    #if canImport(FoundationModels)
    @Generable
    enum ConfidenceLevel: String, CaseIterable {
        case high
        case medium
        case low
    }

    @Generable
    struct CategoryClassification {
        @Guide(description: "Clean, human-readable merchant brand name without payment prefixes like SQ *, TST*, or store numbers.")
        let cleanMerchant: String

        @Guide(description: "Best-fitting category copied EXACTLY from the provided Allowed Categories list. Use Other if genuinely unsure.")
        let categoryName: String

        @Guide(description: "Confidence level: high, medium, or low. Use low if guessing blindly.")
        let confidence: ConfidenceLevel
    }
    #endif

    private static let defaultCategories: [String] = [
        "Dining", "Groceries", "Coffee & Drinks", "Transportation",
        "Shopping", "Entertainment", "Health & Wellness", "Travel",
        "Bills & Utilities", "Personal Care", "Other"
    ]

    static var availabilityDescription: String {
        AIModelRuntime.availabilityDescription
    }

    static var isAvailable: Bool {
        AIModelRuntime.isAvailable
    }

    static func suggest(
        rawMerchant: String,
        amount: Decimal? = nil,
        currencyCode: String? = nil,
        contextSnippet: String,
        sourceApp: String? = nil,
        cardHint: String? = nil,
        rawTitle: String? = nil,
        occurredAt: Date? = nil,
        availableCategories: [String] = [],
        knownExamples: [String] = [],
        similarHistory: [String] = []
    ) async -> AICategorySuggestion? {
        #if canImport(FoundationModels)
        guard isAvailable else {
            AIDiagnosticLog.record("Skipped: \(availabilityDescription)", didUse: false)
            return nil
        }

        let trimmedMerchant = rawMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMerchant.isEmpty else {
            AIDiagnosticLog.record("Skipped: empty merchant", didUse: false)
            return nil
        }

        let start = Date()
        let allowed = availableCategories.isEmpty ? defaultCategories : availableCategories
        let allowedList = allowed.joined(separator: ", ")

        let examplesBlock = knownExamples.isEmpty
            ? ""
            : "\nUser's past habits: \(knownExamples.prefix(12).joined(separator: "; "))"

        let similarBlock = similarHistory.isEmpty
            ? ""
            : "\nSimilar past purchases: \(similarHistory.prefix(5).joined(separator: "; "))"

        let session = LanguageModelSession(
            instructions: """
            Classify a personal spending alert into exactly one category from Allowed Categories.
            Allowed Categories: \(allowedList).
            Use every context clue available:
            - Amount (e.g. ~$3–$10 suggests Coffee & Drinks/transit; ~$15–$85 suggests Dining/Groceries/Shopping; ~$100+ with travel words suggests Travel).
            - Weekday/time (e.g. morning small spend hints Coffee & Drinks; late evening food hints Dining).
            - Location or descriptor clues (city, neighborhood, airport code, street, plaza, station, suite, mall, domain).
            - Source app/sender, notification title, card hint, and user habits/similar past purchases.
            Copy the exact category name from Allowed Categories. NEVER copy a merchant name from User's past habits unless the current alert actually names that merchant; cleanMerchant must come from the current Merchant/Alert text. Return Other or low confidence when genuinely unsure.\(examplesBlock)\(similarBlock)
            """
        )

        // Dynamically scale alert snippet to the device's on-device model contextSize.
        let fullSnippet = AIModelRuntime.safeSnippet(from: contextSnippet, maxFraction: 0.35, floorChars: 1200, ceilingChars: 3500)
        let amountLine: String
        if let amount, let currencyCode {
            amountLine = "\(currencyCode.uppercased()) \(amount)"
        } else if let amount {
            amountLine = "\(amount)"
        } else {
            amountLine = "unknown"
        }

        var metaLines: [String] = [
            "Merchant: \(trimmedMerchant)",
            "Amount: \(amountLine)"
        ]
        if let occurredAt {
            metaLines.append("When: \(occurredAt.formatted(.dateTime.weekday(.abbreviated).hour().minute()))")
        }
        if let sourceApp, !sourceApp.isEmpty { metaLines.append("Source: \(sourceApp)") }
        if let rawTitle, !rawTitle.isEmpty { metaLines.append("Title: \(rawTitle)") }
        if let cardHint, !cardHint.isEmpty { metaLines.append("Card: \(cardHint)") }
        metaLines.append("Full Alert: \(fullSnippet)")
        let prompt = metaLines.joined(separator: "\n")

        do {
            let response = try await session.respond(
                to: prompt,
                generating: CategoryClassification.self
            )
            let elapsed = String(format: "%.2fs", Date().timeIntervalSince(start))
            let result = response.content

            guard result.confidence != .low else {
                AIDiagnosticLog.record("AI ran (\(elapsed), ctx \(AIModelRuntime.contextSize)): \"\(trimmedMerchant)\" → low confidence (skipped)", didUse: true)
                return nil
            }

            let rawChosen = result.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchedCategory = allowed.first { $0.lowercased() == rawChosen.lowercased() }
                ?? allowed.first { rawChosen.lowercased().contains($0.lowercased()) || $0.lowercased().contains(rawChosen.lowercased()) }

            guard let finalCategory = matchedCategory, finalCategory != "Other" else {
                AIDiagnosticLog.record("AI ran (\(elapsed), ctx \(AIModelRuntime.contextSize)): \"\(trimmedMerchant)\" → Other", didUse: true)
                return nil
            }

            let clean = result.cleanMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                let groundedSource = "\(trimmedMerchant) \(rawTitle ?? "") \(fullSnippet)".lowercased()
                let cleanTokens = clean
                    .lowercased()
                    .components(separatedBy: CharacterSet.alphanumerics.inverted)
                    .filter { $0.count >= 3 }
                let isCleanNameGrounded = cleanTokens.isEmpty || cleanTokens.contains { groundedSource.contains($0) }
                // If the small model hallucinated an unrelated merchant name (e.g., copied from past habits),
                // refuse to accept both the fabricated merchant and its copied category.
                guard isCleanNameGrounded else {
                    AIDiagnosticLog.record("AI ran (\(elapsed), ctx \(AIModelRuntime.contextSize)): \"\(trimmedMerchant)\" → ungrounded name \"\(clean)\" (rejected)", didUse: true)
                    return nil
                }
            }
            let finalName = clean.isEmpty ? MerchantNormalizer.cleanDisplayName(for: trimmedMerchant) : clean
            AIDiagnosticLog.record("AI ran (\(elapsed), \(result.confidence.rawValue), ctx \(AIModelRuntime.contextSize)): \"\(trimmedMerchant)\" → \(finalName) · \(finalCategory)", didUse: true)

            return AICategorySuggestion(
                cleanMerchant: finalName,
                categoryName: finalCategory
            )
        } catch {
            AIDiagnosticLog.record("AI error: \(error.localizedDescription)", didUse: false)
            return nil
        }
        #else
        AIDiagnosticLog.record("FoundationModels not linked", didUse: false)
        return nil
        #endif
    }
}
