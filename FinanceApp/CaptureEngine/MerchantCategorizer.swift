import Foundation

/// Result of matching a raw merchant descriptor against the curated catalog or keyword rules.
nonisolated struct MerchantCategoryMatch: Sendable, Equatable {
    let canonicalName: String?
    let category: String
    let matchedPattern: String?
}

/// Curated merchant catalog + strict word-boundary categorizer.
/// Prevents false substring matches (e.g., `"tea"` inside `"Steam"` or `"Steakhouse"`).
nonisolated enum MerchantCategorizer {

    private struct CatalogEntry: Decodable, Sendable {
        let canonicalName: String
        let category: String
        let patterns: [String]
    }

    private struct CompiledRule: Sendable {
        let canonicalName: String?
        let category: String
        let pattern: String
        let regex: NSRegularExpression
    }

    private static let catalogRules: [CompiledRule] = {
        guard let url = Bundle.main.url(forResource: "MerchantCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([CatalogEntry].self, from: data) else {
            return []
        }

        // Flatten and sort longest patterns first so "uber eats" beats "uber"
        // and "costco gas" beats "costco".
        var flat: [(canonicalName: String, category: String, pattern: String)] = []
        for entry in entries {
            for rawPattern in entry.patterns {
                let normalized = normalizeForMatch(rawPattern)
                guard !normalized.isEmpty else { continue }
                flat.append((entry.canonicalName, entry.category, normalized))
            }
        }
        flat.sort { $0.pattern.count > $1.pattern.count }

        return flat.compactMap { item in
            let escaped = NSRegularExpression.escapedPattern(for: item.pattern)
            guard let regex = try? NSRegularExpression(pattern: "(?:^|\\s)\(escaped)(?:$|\\s)", options: [.caseInsensitive]) else {
                return nil
            }
            return CompiledRule(
                canonicalName: item.canonicalName,
                category: item.category,
                pattern: item.pattern,
                regex: regex
            )
        }
    }()

    private static let keywordRules: [CompiledRule] = {
        let groups: [(category: String, words: [String])] = [
            ("Coffee & Drinks", ["coffee", "espresso", "cafe", "café", "matcha", "boba", "tea", "teahouse", "roasters", "roastery", "bakery"]),
            ("Groceries", ["grocery", "groceries", "supermarket", "produce", "butcher", "foods market", "farmers market"]),
            ("Dining", ["restaurant", "dining", "ramen", "sushi", "pizza", "pizzeria", "burger", "tacos", "taqueria", "bistro", "steakhouse", "noodle", "kitchen", "eatery", "grill", "diner", "pub", "bar & grill", "izakaya", "thai", "pho"]),
            ("Transportation", ["gas station", "fuel", "gas", "parking", "garage", "transit", "subway", "railway", "metro", "rideshare", "taxi", "toll"]),
            ("Entertainment", ["cinema", "theatre", "theater", "arcade", "bowling", "concert", "tickets", "museum", "gaming", "games"]),
            ("Subscriptions", ["subscription", "membership", "monthly plan", "annual plan"]),
            ("Health & Wellness", ["pharmacy", "dental", "dentist", "clinic", "hospital", "medical", "optometry", "gym", "fitness", "pilates", "yoga"]),
            ("Travel", ["airlines", "airline", "airways", "hotel", "inn", "resort", "lodging", "motel", "airport"]),
            ("Bills & Utilities", ["electric", "utility", "utilities", "internet", "broadband", "wireless", "mobile", "insurance"]),
            ("Personal Care", ["salon", "barber", "barbershop", "spa", "nails", "skincare", "cosmetics"])
        ]

        var flat: [(category: String, word: String)] = []
        for group in groups {
            for word in group.words {
                let normalized = normalizeForMatch(word)
                guard !normalized.isEmpty else { continue }
                flat.append((group.category, normalized))
            }
        }
        flat.sort { $0.word.count > $1.word.count }

        return flat.compactMap { item in
            let escaped = NSRegularExpression.escapedPattern(for: item.word)
            guard let regex = try? NSRegularExpression(pattern: "(?:^|\\s)\(escaped)(?:$|\\s)", options: [.caseInsensitive]) else {
                return nil
            }
            return CompiledRule(
                canonicalName: nil,
                category: item.category,
                pattern: item.word,
                regex: regex
            )
        }
    }()

    /// Matches a raw merchant descriptor strictly on word/token boundaries.
    /// Punctuation (`*`, `_`, `.`, `-`, `/`) is normalized to spaces first so
    /// `"WL*STEAM_PURCHASE"` matches `"steam"`, while `"steam"` never matches `"tea"`.
    static func match(for rawMerchant: String) -> MerchantCategoryMatch {
        let normalized = normalizeForMatch(rawMerchant)
        guard !normalized.isEmpty else {
            return MerchantCategoryMatch(canonicalName: nil, category: "Other", matchedPattern: nil)
        }

        let fullRange = NSRange(normalized.startIndex..., in: normalized)

        // 1. Curated international brand catalog (longest/most specific pattern first).
        for rule in catalogRules {
            if rule.regex.firstMatch(in: normalized, range: fullRange) != nil {
                return MerchantCategoryMatch(
                    canonicalName: rule.canonicalName,
                    category: rule.category,
                    matchedPattern: rule.pattern
                )
            }
        }

        // 2. Word-boundary generic keyword fallback rules.
        for rule in keywordRules {
            if rule.regex.firstMatch(in: normalized, range: fullRange) != nil {
                return MerchantCategoryMatch(
                    canonicalName: nil,
                    category: rule.category,
                    matchedPattern: rule.pattern
                )
            }
        }

        return MerchantCategoryMatch(canonicalName: nil, category: "Other", matchedPattern: nil)
    }

    static func normalizeForMatch(_ input: String) -> String {
        input
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9+&]", with: " ", options: .regularExpression)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
