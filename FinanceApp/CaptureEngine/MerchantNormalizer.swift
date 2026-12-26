import Foundation

/// Cleans raw bank/payment processor merchant descriptors into human-readable names.
nonisolated enum MerchantNormalizer {

    private static let leadingPrefixes: [String] = [
        "APLPAY ", "APPLE PAY ", "APPL*",
        "SQ *", "SQ*", "TST*", "TST *",
        "PAYPAL *", "PAYPAL*", "PP*",
        "SP *", "SP*", "STRIPE*", "STRIPE *",
        "POS PURCHASE ", "POS DEBIT ", "DEBIT CARD PURCHASE ",
        "CARD PURCHASE ", "PURCHASE AT ", "GOOGLE *", "AMZN MKTP "
    ]

    private static let preservedAcronyms: Set<String> = [
        "CVS", "REI", "IKEA", "H&M", "ATM", "UPS", "USPS", "DHL", "IBM",
        "BMW", "NYC", "LA", "SF", "DC", "UK", "US", "HEB", "KFC", "AMC",
        "B&H", "AT&T", "NFL", "NBA"
    ]

    /// Produces a stable lowercase key for `MerchantAlias` lookups.
    static func normalizedPattern(for raw: String) -> String {
        let stripped = stripNoise(raw)
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9& ]", with: " ", options: .regularExpression)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return stripped
    }

    /// Produces a clean, human-readable merchant display name.
    static func cleanDisplayName(for raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Unknown Merchant" }

        // Keep Amazon recognizable cleanly.
        if trimmed.uppercased().hasPrefix("AMZN MKTP") || trimmed.uppercased().hasPrefix("AMAZON.COM") {
            return "Amazon"
        }

        let stripped = stripNoise(trimmed)
        if stripped.isEmpty {
            return smartTitleCase(trimmed)
        }
        return smartTitleCase(stripped)
    }

    private static func stripNoise(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip common leading processor prefixes repeatedly (e.g. "APLPAY SQ *BLUE BOTTLE").
        var changed = true
        while changed {
            changed = false
            let upper = text.uppercased()
            for prefix in leadingPrefixes {
                if upper.hasPrefix(prefix) {
                    text = String(text.dropFirst(prefix.count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    changed = true
                    break
                }
            }
        }

        // Remove common trailing help URLs / phone numbers / store numbers / state codes.
        let trailingPatterns = [
            #"\s+help\.[a-z0-9.-]+"#,
            #"\s+www\.[a-z0-9.-]+"#,
            #"\s+\d{3}[-.\s]?\d{3}[-.\s]?\d{4}$"#,
            #"\s+#\s*\d+[a-z]?$"#,
            #"\s+store\s*\d+$"#,
            #"\s+\d{2}/\d{2}$"#,
            #"\s+(AL|AK|AZ|AR|CA|CO|CT|DE|FL|GA|HI|ID|IL|IN|IA|KS|KY|LA|ME|MD|MA|MI|MN|MS|MO|MT|NE|NV|NH|NJ|NM|NY|NC|ND|OH|OK|OR|PA|RI|SC|SD|TN|TX|UT|VT|VA|WA|WV|WI|WY)$"#
        ]
        for pat in trailingPatterns {
            if let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) {
                text = regex.stringByReplacingMatches(
                    in: text,
                    range: NSRange(text.startIndex..., in: text),
                    withTemplate: ""
                )
            }
        }

        // Replace remaining asterisks/underscores with spaces and trim trailing punctuation.
        text = text
            .replacingOccurrences(of: "*", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " -.,:;"))

        return text
    }

    private static func smartTitleCase(_ input: String) -> String {
        let minorWords: Set<String> = ["at", "of", "the", "and", "in", "on", "for", "to", "by"]
        let parts = input.split(separator: " ")
        var result: [String] = []

        for (index, part) in parts.enumerated() {
            let word = String(part)
            let upper = word.uppercased()
            if preservedAcronyms.contains(upper) {
                result.append(upper)
            } else if index > 0 && minorWords.contains(word.lowercased()) {
                result.append(word.lowercased())
            } else if word.allSatisfy({ $0.isUppercase || !$0.isLetter }) {
                result.append(word.capitalized)
            } else {
                result.append(word)
            }
        }
        return result.joined(separator: " ")
    }

    /// Jaccard/token similarity between two merchant strings (0.0...1.0) for deduplication.
    static func similarity(_ a: String, _ b: String) -> Double {
        let normA = normalizedPattern(for: a)
        let normB = normalizedPattern(for: b)
        if normA.isEmpty || normB.isEmpty { return 0.0 }
        if normA == normB { return 1.0 }
        if normA.contains(normB) || normB.contains(normA) { return 0.9 }

        let tokensA = Set(normA.split(separator: " ").map(String.init))
        let tokensB = Set(normB.split(separator: " ").map(String.init))
        let intersection = tokensA.intersection(tokensB).count
        let union = tokensA.union(tokensB).count
        if union == 0 { return 0.0 }
        return Double(intersection) / Double(union)
    }
}
