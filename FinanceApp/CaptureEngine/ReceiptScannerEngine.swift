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
}
