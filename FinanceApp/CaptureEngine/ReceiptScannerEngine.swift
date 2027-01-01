import Foundation
import UIKit
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Parsed result returned by on-device Vision OCR (+ optional Apple Intelligence cleanup).
nonisolated struct ParsedReceiptResult: Sendable {
    var merchant: String
    var amount: Decimal?
    var currencyCode: String
    var direction: TransactionDirection
    var occurredAt: Date
    var categoryName: String
    var rawText: String
    var usedAI: Bool
}

/// 100% on-device receipt & screenshot scanner using Apple `Vision` (`VNRecognizeTextRequest`),
/// row-grouped layout pairing, exact `DecimalParser` extraction, and optional `FoundationModels`
/// refinement (always validated verbatim against OCR text so amounts can never be hallucinated).
nonisolated enum ReceiptScannerEngine {

    /// Recognizes text from one or more scanned images, preserving visual rows so labels
    /// like `TOTAL` stay paired with the dollar amount aligned on the same horizontal line.
    static func recognizeText(from images: [UIImage]) async throws -> String {
        var allLines: [String] = []

        for image in images {
            guard let cgImage = normalizedCGImage(from: image) else { continue }
            let lines = try await recognizeLines(in: cgImage)
            allLines.append(contentsOf: lines)
        }

        return allLines.joined(separator: "\n")
    }

    /// Parses raw OCR text into editable transaction fields with exact `Decimal` amounts.
    static func parse(
        rawText: String,
        homeCurrency: String,
        useAI: Bool,
        availableCategories: [String],
        knownExamples: [String] = []
    ) async -> ParsedReceiptResult {
        let lines = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let deterministicTotal = extractTotal(from: lines, defaultCurrency: homeCurrency)
        let deterministicMerchant = extractMerchant(from: lines)
        let deterministicDate = extractDate(from: rawText) ?? Date()
        let deterministicDirection = detectDirection(from: rawText)
        let currency = deterministicTotal?.currencyCode ?? homeCurrency.uppercased()
        let deterministicCategory = MerchantCategorizer.match(for: deterministicMerchant).category

        var result = ParsedReceiptResult(
            merchant: deterministicMerchant,
            amount: deterministicTotal?.amount,
            currencyCode: currency,
            direction: deterministicDirection,
            occurredAt: deterministicDate,
            categoryName: deterministicCategory,
            rawText: rawText,
            usedAI: false
        )

        #if canImport(FoundationModels)
        if useAI, FoundationModelCategorizer.isAvailable, !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let refined = await refineWithAI(
                rawText: rawText,
                defaultCurrency: currency,
                availableCategories: availableCategories,
                knownExamples: knownExamples
            ) {
                if let clean = refined.merchant, !clean.isEmpty {
                    result.merchant = clean
                }
                if let verifiedAmount = refined.verifiedAmount {
                    result.amount = verifiedAmount.amount
                    result.currencyCode = verifiedAmount.currencyCode
                }
                if let cat = refined.categoryName, !cat.isEmpty {
                    result.categoryName = cat
                }
                if let direction = refined.direction {
                    result.direction = direction
                }
                if let date = refined.date {
                    result.occurredAt = date
                }
                result.usedAI = true
            }
        }
        #endif

        return result
    }

    // MARK: - Vision OCR (row-grouped)

    private struct ObservedToken: Sendable {
        let text: String
        let minX: CGFloat
        let midY: CGFloat
        let height: CGFloat
    }

    private static func recognizeLines(in cgImage: CGImage) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { request, error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                    let tokens = observations.compactMap { obs -> ObservedToken? in
                        guard let candidate = obs.topCandidates(1).first else { return nil }
                        let box = obs.boundingBox
                        return ObservedToken(
                            text: candidate.string.trimmingCharacters(in: .whitespacesAndNewlines),
                            minX: box.minX,
                            midY: box.midY,
                            height: max(box.height, 0.012)
                        )
                    }
                    continuation.resume(returning: groupIntoRows(tokens))
                }
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Groups Vision observations sharing a similar Y coordinate (top-to-bottom)
    /// so left labels (`TOTAL`) and right numbers (`$24.80`) stay on the same line.
    private static func groupIntoRows(_ tokens: [ObservedToken]) -> [String] {
        let sortedByTop = tokens.sorted { $0.midY > $1.midY }
        var rows: [[ObservedToken]] = []

        for token in sortedByTop {
            if let lastIndex = rows.indices.last,
               let anchor = rows[lastIndex].first {
                let tolerance = max(anchor.height, token.height) * 0.65
                if abs(anchor.midY - token.midY) <= tolerance {
                    rows[lastIndex].append(token)
                    continue
                }
            }
            rows.append([token])
        }

        return rows.map { row in
            row.sorted { $0.minX < $1.minX }
                .map(\.text)
                .filter { !$0.isEmpty }
                .joined(separator: "  ")
        }
    }

    private static func normalizedCGImage(from image: UIImage) -> CGImage? {
        if let cg = image.cgImage, image.imageOrientation == .up {
            return cg
        }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }.cgImage
    }

    // MARK: - Deterministic Extraction

    private static let totalKeywords = [
        "grand total", "amount due", "total due", "balance due",
        "order total", "total paid", "amount charged", "amount paid",
        "total charged", "you paid", "total", "charged"
    ]

    private static let skipTotalKeywords = [
        "subtotal", "sub total", "sub-total", "tax", "vat", "gst", "tip",
        "gratuity", "savings", "saved", "discount", "points", "rewards",
        "change due", "change", "cash tendered", "tendered", "items"
    ]

    private static func extractTotal(from lines: [String], defaultCurrency: String) -> CurrencyMatch? {
        var bestKeywordMatch: (priority: Int, match: CurrencyMatch)?

        // Search from bottom up since totals usually appear near the bottom of receipts.
        for line in lines.reversed() {
            let lower = line.lowercased()
            let isSkipLine = skipTotalKeywords.contains { lower.contains($0) } && !lower.contains("grand total")
            if isSkipLine { continue }

            let currencyMatches = DecimalParser.extractMatches(from: line, defaultCurrency: defaultCurrency)
            let bareAmount = currencyMatches.isEmpty ? extractBareAmount(from: line, defaultCurrency: defaultCurrency) : nil
            let candidate = currencyMatches.last ?? bareAmount
            guard let candidate, candidate.amount > 0 else { continue }

            if let idx = totalKeywords.firstIndex(where: { lower.contains($0) }) {
                let priority = totalKeywords.count - idx
                if bestKeywordMatch == nil || priority > bestKeywordMatch!.priority {
                    bestKeywordMatch = (priority, candidate)
                }
            }
        }

        if let bestKeywordMatch {
            return bestKeywordMatch.match
        }

        // Fallback: pick the largest explicit currency token in the entire document.
        let allMatches = DecimalParser.extractMatches(from: lines.joined(separator: "\n"), defaultCurrency: defaultCurrency)
        return allMatches.filter { $0.amount > 0 }.max { $0.amount < $1.amount }
    }

    private static func extractBareAmount(from line: String, defaultCurrency: String) -> CurrencyMatch? {
        guard let regex = try? NSRegularExpression(pattern: #"(\d{1,3}(?:,\d{3})*\.\d{2}|\d+\.\d{2})"#) else {
            return nil
        }
        let nsRange = NSRange(line.startIndex..., in: line)
        guard let last = regex.matches(in: line, range: nsRange).last,
              let range = Range(last.range(at: 1), in: line) else {
            return nil
        }
        let raw = String(line[range])
        guard let amount = DecimalParser.parseExactDecimal(raw) else { return nil }
        return CurrencyMatch(
            amount: amount,
            currencyCode: defaultCurrency.uppercased(),
            rawToken: raw,
            range: range
        )
    }

    private static let noiseMerchantWords = [
        "welcome", "thank you", "thanks", "receipt", "order #", "invoice",
        "customer copy", "merchant copy", "sale", "approved", "visa", "mastercard",
        "amex", "debit", "credit", "apple pay", "subtotal", "total", "tax", "http", "www."
    ]

    private static func extractMerchant(from lines: [String]) -> String {
        for line in lines.prefix(8) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = trimmed.lowercased()
            if trimmed.count < 2 || trimmed.count > 48 { continue }
            if noiseMerchantWords.contains(where: { lower.contains($0) }) { continue }
            // Skip phone numbers, pure digits/symbols, or street-number addresses.
            let letterCount = trimmed.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
            if letterCount < 2 { continue }
            if lower.range(of: #"^\d+\s+\w+"#, options: .regularExpression) != nil { continue }
            if lower.range(of: #"\(\d{3}\)|\d{3}-\d{3}-\d{4}"#, options: .regularExpression) != nil { continue }

            let cleaned = MerchantNormalizer.cleanDisplayName(for: trimmed)
            return cleaned.isEmpty ? trimmed : cleaned
        }
        return "Scanned Receipt"
    }

    private static func extractDate(from text: String) -> Date? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        let nsRange = NSRange(text.startIndex..., in: text)
        let now = Date()
        let matches = detector?.matches(in: text, range: nsRange) ?? []
        let validDates = matches.compactMap(\.date).filter { $0 <= now.addingTimeInterval(86400 * 2) }
        return validDates.first
    }

    private static func detectDirection(from text: String) -> TransactionDirection {
        let lower = text.lowercased()
        if lower.contains("refund") || lower.contains("returned") || lower.contains("credit memo") || lower.contains("return receipt") {
            return .refund
        }
        return .purchase
    }

    // MARK: - Optional On-Device FoundationModels Cleanup

    #if canImport(FoundationModels)
    @Generable
    struct AIReceiptExtraction {
        @Guide(description: "Clean merchant or store name only (no store numbers or street address).")
        let merchant: String?

        @Guide(description: "Final total amount charged (after tax/tip, NOT subtotal or change).")
        let totalAmount: Double?

        @Guide(description: "Date in YYYY-MM-DD format if clearly present.")
        let dateISO: String?

        @Guide(description: "purchase or refund")
        let direction: String?

        @Guide(description: "Best fitting category name from the provided list.")
        let category: String?
    }

    private struct AIRefinedFields: Sendable {
        let merchant: String?
        let verifiedAmount: CurrencyMatch?
        let categoryName: String?
        let direction: TransactionDirection?
        let date: Date?
    }

    private static func refineWithAI(
        rawText: String,
        defaultCurrency: String,
        availableCategories: [String],
        knownExamples: [String]
    ) async -> AIRefinedFields? {
        let categoryList = availableCategories.isEmpty ? "Other" : availableCategories.joined(separator: ", ")
        let habitsBlock = knownExamples.isEmpty ? "" : "\nUser merchant habits: \(knownExamples.prefix(10).joined(separator: "; "))"
        let snippet = AIModelRuntime.safeSnippet(from: rawText, maxFraction: 0.45, floorChars: 1500, ceilingChars: 5500)
        let session = LanguageModelSession(
            instructions: """
            Extract structured purchase details from OCR text of a receipt or payment screenshot.
            Pick the FINAL total paid/charged, never subtotal, tax, or cash change.
            Categories: \(categoryList).\(habitsBlock)
            Return nil for any field that is unclear.
            """
        )

        do {
            let response = try await session.respond(
                to: "OCR text:\n\(snippet)",
                generating: AIReceiptExtraction.self
            )
            let content = response.content

            // Verify any AI-returned amount verbatim against OCR text tokens to prevent hallucination.
            var verifiedMatch: CurrencyMatch?
            if let amt = content.totalAmount, amt > 0 {
                if let exact = DecimalParser.matchVerbatim(amount: amt, in: rawText, defaultCurrency: defaultCurrency) {
                    verifiedMatch = exact
                } else {
                    let formatted = String(format: "%.2f", amt)
                    if rawText.contains(formatted), let dec = DecimalParser.parseExactDecimal(formatted) {
                        verifiedMatch = CurrencyMatch(
                            amount: dec,
                            currencyCode: defaultCurrency.uppercased(),
                            rawToken: formatted,
                            range: rawText.startIndex..<rawText.startIndex
                        )
                    }
                }
            }

            let matchedCategory = content.category.flatMap { raw in
                let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return availableCategories.first { $0.lowercased() == lower }
            }

            let direction: TransactionDirection? = content.direction.flatMap { raw in
                let lower = raw.lowercased()
                if lower.contains("refund") { return .refund }
                if lower.contains("purchase") { return .purchase }
                return nil
            }

            var parsedDate: Date?
            if let iso = content.dateISO?.trimmingCharacters(in: .whitespacesAndNewlines), iso.count == 10 {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.dateFormat = "yyyy-MM-dd"
                parsedDate = df.date(from: iso)
            }

            let cleanMerchant = content.merchant?
                .trimmingCharacters(in: .whitespacesAndNewlines)

            return AIRefinedFields(
                merchant: (cleanMerchant?.isEmpty == false) ? cleanMerchant : nil,
                verifiedAmount: verifiedMatch,
                categoryName: matchedCategory,
                direction: direction,
                date: parsedDate
            )
        } catch {
            return nil
        }
    }
    #endif

    // MARK: - Optional Split Prefill from Receipt Line Items

    /// Best-effort line-item category split prefill for scanned receipts.
    /// Always re-balances the exact `Decimal` remainder onto the largest bucket so
    /// the returned splits sum identically to `totalAmount`.
    static func suggestSplits(
        rawText: String,
        totalAmount: Decimal,
        availableCategories: [(id: UUID, name: String)],
        defaultCategoryName: String = "Other",
        useAI: Bool = false
    ) async -> [TransactionSplit] {
        guard totalAmount > 0, !availableCategories.isEmpty else { return [] }
        let lines = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let skipWords = [
            "subtotal", "sub total", "sub-total", "grand total", "total", "tax",
            "vat", "gst", "tip", "gratuity", "savings", "saved", "discount",
            "change", "cash", "tendered", "visa", "mastercard", "amex", "debit",
            "credit", "apple pay", "balance", "thank you", "receipt", "items sold",
            "approved", "auth", "points", "rewards"
        ]

        let amountRegex = try? NSRegularExpression(pattern: #"\$?\s*(\d{1,3}(?:,\d{3})*\.\d{2}|\d+\.\d{2})\s*[A-Z]?$"#)
        var buckets: [String: Decimal] = [:]

        func resolveCategoryName(for itemText: String) -> String {
            let lower = itemText.lowercased()
            let keywordMap: [(keywords: [String], candidates: [String])] = [
                (["milk", "egg", "bread", "apple", "banana", "berry", "produce", "chicken", "beef", "salmon", "cheese", "yogurt", "cereal", "pasta", "rice", "coffee bean", "oat", "avocado", "spinach", "organic", "grocery", "deli", "bakery"], ["Groceries", "Food"]),
                (["soap", "shampoo", "detergent", "towel", "tissue", "tp ", "toilet paper", "paper towel", "trash bag", "sponge", "cleaner", "bleach", "dishwasher", "foil", "wrap", "bulb", "battery"], ["Household", "Home", "Shopping"]),
                (["vitamin", "ibuprofen", "tylenol", "advil", "band-aid", "medicine", "pharmacy", "rx", "lotion", "toothpaste", "floss", "first aid", "allergy"], ["Health", "Medical", "Personal Care", "Shopping"]),
                (["shirt", "pants", "socks", "shoe", "jacket", "dress", "hoodie", "apparel", "jeans", "sweater", "hat"], ["Clothing", "Shopping"]),
                (["cable", "charger", "usb", "airpod", "laptop", "adapter", "hdmi", "headphone", "case", "screen", "batteries"], ["Electronics", "Tech", "Shopping"]),
                (["dog", "cat", "pet", "kibble", "treat", "litter"], ["Pets", "Shopping"]),
                (["latte", "espresso", "burger", "pizza", "taco", "sushi", "lunch", "dinner", "cafe", "donut", "muffin"], ["Dining", "Coffee", "Food"])
            ]
            for rule in keywordMap where rule.keywords.contains(where: { lower.contains($0) }) {
                for candidate in rule.candidates {
                    if let match = availableCategories.first(where: { $0.name.lowercased().contains(candidate.lowercased()) }) {
                        return match.name
                    }
                }
            }
            let merchGuess = MerchantCategorizer.match(for: itemText).category
            if let exact = availableCategories.first(where: { $0.name.lowercased() == merchGuess.lowercased() }) {
                return exact.name
            }
            return availableCategories.first(where: { $0.name.lowercased() == defaultCategoryName.lowercased() })?.name
                ?? availableCategories.first(where: { $0.name == "Other" })?.name
                ?? availableCategories[0].name
        }

        for line in lines {
            let lower = line.lowercased()
            if skipWords.contains(where: { lower.contains($0) }) { continue }
            guard let regex = amountRegex else { continue }
            let nsRange = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, range: nsRange),
                  let amtRange = Range(match.range(at: 1), in: line),
                  let amt = DecimalParser.parseExactDecimal(String(line[amtRange])),
                  amt > 0, amt < totalAmount else { continue }

            let labelPart = String(line[..<amtRange.lowerBound]).trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
            let letters = labelPart.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
            guard letters >= 2 else { continue }

            let catName = resolveCategoryName(for: labelPart)
            buckets[catName, default: .zero] += amt
        }

        // Optional AI pass when local deterministic parsing found fewer than 2 buckets.
        #if canImport(FoundationModels)
        if useAI, buckets.count < 2, AIModelRuntime.cachedIsAvailable {
            let aiBuckets = await suggestSplitsWithAI(
                rawText: rawText,
                categoryNames: availableCategories.map(\.name)
            )
            if aiBuckets.count >= 2 {
                buckets = aiBuckets
            }
        }
        #endif

        guard !buckets.isEmpty else { return [] }

        var sorted = buckets.sorted { $0.value > $1.value }
        let sum = sorted.reduce(Decimal.zero) { $0 + $1.value }
        if sum > totalAmount {
            // Scale proportionally down to totalAmount while preserving exact sum.
            var running = Decimal.zero
            for i in sorted.indices {
                if i == sorted.count - 1 {
                    sorted[i].value = max(.zero, totalAmount - running)
                } else {
                    var scaled = (sorted[i].value / sum) * totalAmount
                    var rounded = Decimal()
                    NSDecimalRound(&rounded, &scaled, 2, .plain)
                    sorted[i].value = max(.zero, rounded)
                    running += sorted[i].value
                }
            }
        } else if sum < totalAmount {
            // Fold tax/unparsed residual into the largest category so total stays exact.
            sorted[0].value += (totalAmount - sum)
        }

        return sorted
            .filter { $0.value > 0 }
            .map { name, amt in
                let matched = availableCategories.first { $0.name.lowercased() == name.lowercased() }
                return TransactionSplit(
                    categoryID: matched?.id,
                    categoryName: matched?.name ?? name,
                    amount: amt
                )
            }
    }

    #if canImport(FoundationModels)
    @Generable
    struct AISplitBucket {
        @Guide(description: "Category name from the allowed list.")
        let category: String
        @Guide(description: "Estimated subtotal of items belonging to this category.")
        let amount: Double
    }

    @Generable
    struct AISplitProposal {
        @Guide(description: "2 to 5 grouped category subtotals extracted from receipt line items.")
        let splits: [AISplitBucket]
    }

    private static func suggestSplitsWithAI(rawText: String, categoryNames: [String]) async -> [String: Decimal] {
        let snippet = AIModelRuntime.safeSnippet(from: rawText, maxFraction: 0.45, floorChars: 1400, ceilingChars: 5000)
        let allowed = categoryNames.joined(separator: ", ")
        let session = LanguageModelSession(
            instructions: """
            Group receipt line items into 2 to 5 spending categories from this list ONLY: \(allowed).
            Ignore subtotal, tax, tip, change, and payment lines. Sum item prices per category.
            """
        )
        do {
            let response = try await session.respond(to: "OCR receipt:\n\(snippet)", generating: AISplitProposal.self)
            var result: [String: Decimal] = [:]
            for item in response.content.splits where item.amount > 0 {
                let lower = item.category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard let matched = categoryNames.first(where: { $0.lowercased() == lower }) else { continue }
                var dec = Decimal(item.amount)
                var rounded = Decimal()
                NSDecimalRound(&rounded, &dec, 2, .plain)
                if rounded > 0 {
                    result[matched, default: .zero] += rounded
                }
            }
            return result
        } catch {
            return [:]
        }
    }
    #endif
}
