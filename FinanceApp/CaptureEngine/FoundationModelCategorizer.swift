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
    enum SuggestedCategory: String, CaseIterable {
        case dining = "Dining"
        case groceries = "Groceries"
        case coffeeAndDrinks = "Coffee & Drinks"
        case transportation = "Transportation"
        case shopping = "Shopping"
        case entertainment = "Entertainment"
        case healthAndWellness = "Health & Wellness"
        case travel = "Travel"
        case billsAndUtilities = "Bills & Utilities"
        case subscriptions = "Subscriptions"
        case personalCare = "Personal Care"
        case other = "Other"
    }

    @Generable
    struct CategoryClassification {
        @Guide(description: "Clean, human-readable merchant brand name without payment prefixes like SQ *, TST*, or store numbers.")
        let cleanMerchant: String

        @Guide(description: "Best-fitting spending category for this merchant. Use Other if genuinely unsure.")
        let category: SuggestedCategory
    }
    #endif

    static var availabilityDescription: String {
        #if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available:
            return "available"
        case .unavailable(let reason):
            return "unavailable (\(reason))"
        }
        #else
        return "FoundationModels unavailable"
        #endif
    }

    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability {
            return true
        }
        return false
        #else
        return false
        #endif
    }

    static func suggest(
        rawMerchant: String,
        amount: Decimal? = nil,
        currencyCode: String? = nil,
        contextSnippet: String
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
        let session = LanguageModelSession(
            instructions: """
            Classify a personal spending alert into one category.
            Use every context clue available when a merchant name is unfamiliar or shared by multiple businesses:
            - Purchase amount (e.g. small ~$4–$10 suggests Coffee & Drinks/transit; larger ~$20–$80 suggests Dining/Groceries/Shopping; ~$100+ with travel words suggests Travel).
            - Location or descriptor clues (city, neighborhood, airport code, street, plaza, station, suite, mall, domain).
            - Source wording (pending tip, fuel, recurring bill, ticket, refund, etc.).
            Choose Other if still genuinely unsure.
            """
        )

        // Allow full push/SMS notification bodies (600 chars) without truncating trailing location clues.
        let fullSnippet = String(contextSnippet.prefix(600))
        let amountLine: String
        if let amount, let currencyCode {
            amountLine = "\(currencyCode.uppercased()) \(amount)"
        } else if let amount {
            amountLine = "\(amount)"
        } else {
            amountLine = "unknown"
        }

        let prompt = """
        Merchant: \(trimmedMerchant)
        Amount: \(amountLine)
        Full Alert: \(fullSnippet)
        """

        do {
            let response = try await session.respond(
                to: prompt,
                generating: CategoryClassification.self
            )
            let elapsed = String(format: "%.2fs", Date().timeIntervalSince(start))
            let result = response.content

            guard result.category != .other else {
                AIDiagnosticLog.record("AI ran (\(elapsed)): \"\(trimmedMerchant)\" → Other", didUse: true)
                return nil
            }

            let clean = result.cleanMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
            let finalName = clean.isEmpty ? MerchantNormalizer.cleanDisplayName(for: trimmedMerchant) : clean
            AIDiagnosticLog.record("AI ran (\(elapsed)): \"\(trimmedMerchant)\" → \(finalName) · \(result.category.rawValue)", didUse: true)

            return AICategorySuggestion(
                cleanMerchant: finalName,
                categoryName: result.category.rawValue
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
