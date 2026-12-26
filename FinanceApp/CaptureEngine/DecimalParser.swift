import Foundation

/// A single currency amount extracted verbatim from alert text.
nonisolated struct CurrencyMatch: Sendable, Equatable {
    let amount: Decimal
    let currencyCode: String
    let rawToken: String
    let range: Range<String.Index>
}

/// Locale-aware exact Decimal extractor supporting US (`$1,234.56`), EU (`1.234,56 €`),
/// UK (`£9.99`), JPY (`¥1,200`), prefixed dollars (`CA$`, `A$`, `MX$`), and ISO codes (`USD 42.18`).
nonisolated enum DecimalParser {

    private static let pattern = #"""
    (?xi)
    (?:
        (CA\$|C\$|A\$|AU\$|MX\$|NZ\$|HK\$|S\$|US\$|USD|EUR|GBP|CAD|AUD|JPY|CHF|MXN|\$|€|£|¥)
        \s*
        (\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{2})|\d+(?:[.,]\d{1,2})?)
    )
    |
    (?:
        (\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{2})|\d+(?:[.,]\d{1,2})?)
        \s*
        (USD|EUR|GBP|CAD|AUD|JPY|CHF|MXN|€|£|¥|\$)
    )
    """#

    private static let regex: NSRegularExpression? = try? NSRegularExpression(pattern: pattern)

    static func extractMatches(from text: String, defaultCurrency: String) -> [CurrencyMatch] {
        guard let regex else { return [] }
        let fullRange = NSRange(text.startIndex..., in: text)
        let nsMatches = regex.matches(in: text, range: fullRange)

        var results: [CurrencyMatch] = []
        for match in nsMatches {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            let rawToken = String(text[swiftRange])

            let symbolToken: String
            let numberToken: String

            if let r1 = Range(match.range(at: 1), in: text),
               let r2 = Range(match.range(at: 2), in: text) {
                symbolToken = String(text[r1])
                numberToken = String(text[r2])
            } else if let r3 = Range(match.range(at: 3), in: text),
                      let r4 = Range(match.range(at: 4), in: text) {
                numberToken = String(text[r3])
                symbolToken = String(text[r4])
            } else {
                continue
            }

            guard let amount = parseExactDecimal(numberToken), amount >= 0 else { continue }
            let currency = resolveCurrency(symbolToken, defaultCurrency: defaultCurrency)
            results.append(CurrencyMatch(amount: amount, currencyCode: currency, rawToken: rawToken, range: swiftRange))
        }
        return results
    }

    /// Parses a numeric string into an exact `Decimal`, detecting US vs. EU grouping/decimal separators.
    static func parseExactDecimal(_ raw: String) -> Decimal? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        let lastComma = cleaned.lastIndex(of: ",")
        let lastDot = cleaned.lastIndex(of: ".")

        let normalized: String
        switch (lastComma, lastDot) {
        case (let c?, let d?):
            if c > d {
                // EU style: 1.234,56 -> 1234.56
                normalized = cleaned
                    .replacingOccurrences(of: ".", with: "")
                    .replacingOccurrences(of: ",", with: ".")
            } else {
                // US style: 1,234.56 -> 1234.56
                normalized = cleaned.replacingOccurrences(of: ",", with: "")
            }
        case (let c?, nil):
            let digitsAfter = cleaned.distance(from: cleaned.index(after: c), to: cleaned.endIndex)
            if digitsAfter == 1 || digitsAfter == 2 {
                // Likely decimal comma: 12,50 -> 12.50
                normalized = cleaned.replacingOccurrences(of: ",", with: ".")
            } else {
                // Thousands separator: 1,200 -> 1200
                normalized = cleaned.replacingOccurrences(of: ",", with: "")
            }
        case (nil, let d?):
            let digitsAfter = cleaned.distance(from: cleaned.index(after: d), to: cleaned.endIndex)
            if digitsAfter == 3 {
                // EU thousands separator without decimals: 1.200 -> 1200
                normalized = cleaned.replacingOccurrences(of: ".", with: "")
            } else {
                normalized = cleaned
            }
        case (nil, nil):
            normalized = cleaned
        }

        return Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Verifies that a candidate Double (e.g. from a future LLM) matches a verbatim amount in raw text.
    static func matchVerbatim(amount: Double, in text: String, defaultCurrency: String) -> CurrencyMatch? {
        let matches = extractMatches(from: text, defaultCurrency: defaultCurrency)
        let target = Decimal(string: String(format: "%.2f", amount), locale: Locale(identifier: "en_US_POSIX"))
        return matches.first { $0.amount == target }
    }

    static func resolveCurrency(_ token: String, defaultCurrency: String) -> String {
        let upper = token.trimmingCharacters(in: .whitespaces).uppercased()
        switch upper {
        case "$": return defaultCurrency.uppercased()
        case "US$", "USD": return "USD"
        case "CA$", "C$", "CAD": return "CAD"
        case "A$", "AU$", "AUD": return "AUD"
        case "MX$", "MXN": return "MXN"
        case "NZ$": return "NZD"
        case "HK$": return "HKD"
        case "S$": return "SGD"
        case "€", "EUR": return "EUR"
        case "£", "GBP": return "GBP"
        case "¥", "JPY": return "JPY"
        case "CHF": return "CHF"
        default: return defaultCurrency.uppercased()
        }
    }
}
