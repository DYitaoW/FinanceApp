import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Shared iOS 27 on-device Apple Intelligence runtime & dynamic token-budget helper.
///
/// Privacy note: Kandy intentionally uses **`SystemLanguageModel.default`** ONLY (100% on-device,
/// zero cloud calls). iOS 27 also ships `PrivateCloudComputeLanguageModel` (Apple's larger server
/// model via Private Cloud Compute), which we do **not** call silently because it sends prompts
/// off-device and consumes user PCC quota.
nonisolated enum AIModelRuntime {
    private static let availabilityLock = NSLock()
    private nonisolated(unsafe) static var cachedAvailability: Bool?

    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability {
            updateMemoryCacheOnly(true)
            return true
        }
        updateMemoryCacheOnly(false)
        return false
        #else
        return false
        #endif
    }

    /// Fast, non-blocking cached availability check safe to read inside SwiftUI `body` / `Menu`.
    /// Never writes to `UserDefaults` (avoiding SwiftUI `@AppStorage` invalidation loops).
    static var cachedIsAvailable: Bool {
        availabilityLock.lock()
        let existing = cachedAvailability
        availabilityLock.unlock()
        if let existing { return existing }
        return (UserDefaults.standard.object(forKey: "app.cache.aiAvailable") as? Bool) ?? false
    }

    @discardableResult
    static func refreshAvailabilityCache() -> Bool {
        let live = isAvailable
        let key = "app.cache.aiAvailable"
        let prev = UserDefaults.standard.object(forKey: key) as? Bool
        if prev != live {
            UserDefaults.standard.set(live, forKey: key)
        }
        return live
    }

    private static func updateMemoryCacheOnly(_ value: Bool) {
        availabilityLock.lock()
        cachedAvailability = value
        availabilityLock.unlock()
    }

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

    /// Queries the live on-device model context size (falls back to 4096 tokens if unknown).
    static var contextSize: Int {
        #if canImport(FoundationModels)
        let size = SystemLanguageModel.default.contextSize
        return size > 0 ? size : 4096
        #else
        return 4096
        #endif
    }

    /// Character cap approximated conservatively (~3.5 chars/token) to keep prompts well inside budget.
    static func safeSnippet(from raw: String, maxFraction: Double = 0.40, floorChars: Int = 600, ceilingChars: Int = 6000) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let approxChars = Int(Double(contextSize) * maxFraction * 3.5)
        let limit = max(floorChars, min(ceilingChars, approxChars))
        return String(trimmed.prefix(limit))
    }

    /// Measures exact prompt tokens using iOS 27's `tokenCount(for:)` API when available.
    static func exactTokenCount(for text: String) async -> Int {
        #if canImport(FoundationModels)
        if isAvailable, let count = try? await SystemLanguageModel.default.tokenCount(for: text) {
            return count
        }
        #endif
        return max(1, Int(ceil(Double(text.count) / 3.5)))
    }

    /// Detects context-window overflow using iOS 27's typed `LanguageModelError` plus fallback matching.
    static func isContextExceededError(_ error: Error) -> Bool {
        #if canImport(FoundationModels)
        if let lmError = error as? LanguageModelError, case .contextSizeExceeded = lmError {
            return true
        }
        #endif
        let lower = error.localizedDescription.lowercased()
        return lower.contains("context") || lower.contains("token")
    }

    /// Packs as many recent chat messages as fit inside `budgetTokens` using exact token counting.
    static func packRecentHistory(
        _ history: [AssistantChatMessage],
        budgetTokens: Int
    ) async -> String {
        let result = await AssistantContextCompactor.buildBudgetedContext(
            history: history,
            existingSummary: nil,
            currentPrompt: "",
            budgetTokens: budgetTokens,
            knownCategories: [],
            knownMerchants: []
        )
        return result.formattedForInstructions
    }
}
