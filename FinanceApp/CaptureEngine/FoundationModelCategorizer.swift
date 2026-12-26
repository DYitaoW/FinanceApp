import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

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

    static func suggest(rawMerchant: String, contextSnippet: String) async -> AICategorySuggestion? {
        #if canImport(FoundationModels)
        guard isAvailable else { return nil }
        let trimmedMerchant = rawMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMerchant.isEmpty else { return nil }

        let session = LanguageModelSession(
            instructions: "Classify the merchant from a personal spending alert into one category. Be conservative: choose Other if unsure."
        )

        let shortContext = String(contextSnippet.prefix(180))
        let prompt = """
        Merchant: \(trimmedMerchant)
        Alert: \(shortContext)
        """

        do {
            let response = try await session.respond(
                to: prompt,
                generating: CategoryClassification.self
            )
            let result = response.content
            guard result.category != .other else { return nil }

            let clean = result.cleanMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
            return AICategorySuggestion(
                cleanMerchant: clean.isEmpty ? MerchantNormalizer.cleanDisplayName(for: trimmedMerchant) : clean,
                categoryName: result.category.rawValue
            )
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }
}
