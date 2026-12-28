import Foundation
import PDFKit

/// On-device parser for CSV and PDF bank/card statements.
/// Extracts candidate transactions cleanly without any network calls or third-party dependencies.
nonisolated enum StatementImporter {

    struct ParsedRow: Identifiable, Sendable {
        let id: UUID = UUID()
        let date: Date
        let merchant: String
        let amount: Decimal
        let currencyCode: String
        let direction: TransactionDirection
        let categoryHint: String?
        let isPossibleDuplicate: Bool
        var isSelected: Bool
    }

    enum ImportFormat: String, Sendable {
        case csv = "CSV"
        case pdf = "PDF"
    }

    enum ImportError: LocalizedError {
        case unreadableFile
        case emptyContent
        case noRowsFound

        var errorDescription: String? {
            switch self {
            case .unreadableFile: "Could not read this file."
            case .emptyContent: "This file appears to be empty."
            case .noRowsFound: "No transaction rows were found in this file."
            }
        }
    }

    // MARK: - CSV Parsing

    static func parseCSV(
        data: Data,
        defaultCurrency: String,
        existingTransactions: [Transaction] = []
    ) throws -> [ParsedRow] {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw ImportError.unreadableFile
        }
        let lines = splitCSVLines(text).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard lines.count >= 2 else { throw ImportError.emptyContent }

        let headerFields = parseCSVRow(lines[0]).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

        let dateIdx = headerFields.firstIndex { $0.contains("date") || $0.contains("occurred") }
        let merchantIdx = headerFields.firstIndex {
            $0.contains("description") || $0.contains("merchant") || $0.contains("payee") || $0.contains("name") || $0.contains("memo")
        }
        let amountIdx = headerFields.firstIndex { $0 == "amount" || $0.contains("amount") || $0.contains("total") || $0.contains("value") }
        let debitIdx = headerFields.firstIndex { $0.contains("debit") || $0.contains("withdrawal") || $0.contains("charge") }
        let creditIdx = headerFields.firstIndex { $0.contains("credit") || $0.contains("deposit") }
        let currencyIdx = headerFields.firstIndex { $0.contains("currency") || $0 == "curr" }
        let categoryIdx = headerFields.firstIndex { $0.contains("category") }
        let directionIdx = headerFields.firstIndex { $0.contains("direction") || $0 == "type" }

        guard let dateIdx, let merchantIdx, (amountIdx != nil || debitIdx != nil || creditIdx != nil) else {
            // Fallback to headerless positional rows (date, merchant, amount)
            return try parseHeaderlessCSV(lines: lines, defaultCurrency: defaultCurrency, existingTransactions: existingTransactions)
        }

        var rows: [ParsedRow] = []
        for line in lines.dropFirst() {
            let fields = parseCSVRow(line)
            guard dateIdx < fields.count, merchantIdx < fields.count else { continue }
            guard let date = parseDate(fields[dateIdx]) else { continue }
            let rawMerchant = fields[merchantIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawMerchant.isEmpty else { continue }

            var parsedAmount: Decimal?
            var inferredDirection: TransactionDirection = .purchase

            if let amountIdx, amountIdx < fields.count, let amt = parseSignedAmount(fields[amountIdx]) {
                if amt < 0 {
                    // Most banks use negative for purchases; check explicit direction if present.
                    parsedAmount = -amt
                    inferredDirection = .purchase
                } else {
                    parsedAmount = amt
                    inferredDirection = .purchase
                }
            } else if let debitIdx, debitIdx < fields.count, let d = parseSignedAmount(fields[debitIdx]), d != 0 {
                parsedAmount = abs(d)
                inferredDirection = .purchase
            } else if let creditIdx, creditIdx < fields.count, let c = parseSignedAmount(fields[creditIdx]), c != 0 {
                parsedAmount = abs(c)
                inferredDirection = .refund
            }

            guard let finalAmount = parsedAmount, finalAmount > 0 else { continue }

            if let directionIdx, directionIdx < fields.count {
                let dirText = fields[directionIdx].lowercased()
                if dirText.contains("refund") || dirText.contains("credit") || dirText.contains("return") {
                    inferredDirection = .refund
                } else if dirText.contains("payment") && rawMerchant.lowercased().contains("thank you") {
                    inferredDirection = .cardPayment
                } else if dirText.contains("income") || dirText.contains("payroll") {
                    inferredDirection = .income
                }
            } else if rawMerchant.lowercased().contains("refund") || rawMerchant.lowercased().contains("return credit") {
                inferredDirection = .refund
            }

            let currency: String = {
                if let currencyIdx, currencyIdx < fields.count {
                    let c = fields[currencyIdx].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    if c.count == 3 { return c }
                }
                return defaultCurrency.uppercased()
            }()

            let catHint: String? = {
                guard let categoryIdx, categoryIdx < fields.count else { return nil }
                let value = fields[categoryIdx].trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty ? nil : value
            }()

            let duplicate = isDuplicate(date: date, amount: finalAmount, existing: existingTransactions)
            rows.append(ParsedRow(
                date: date,
                merchant: cleanMerchantName(rawMerchant),
                amount: finalAmount,
                currencyCode: currency,
                direction: inferredDirection,
                categoryHint: catHint,
                isPossibleDuplicate: duplicate,
                isSelected: !duplicate
            ))
        }

        guard !rows.isEmpty else { throw ImportError.noRowsFound }
        return rows.sorted { $0.date > $1.date }
    }

    private static func parseHeaderlessCSV(
        lines: [String],
        defaultCurrency: String,
        existingTransactions: [Transaction]
    ) throws -> [ParsedRow] {
        var rows: [ParsedRow] = []
        for line in lines {
            let fields = parseCSVRow(line)
            guard fields.count >= 3,
                  let date = parseDate(fields[0]),
                  let rawAmt = parseSignedAmount(fields[2]), rawAmt != 0 else { continue }
            let merchant = fields[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !merchant.isEmpty else { continue }
            let amt = abs(rawAmt)
            let duplicate = isDuplicate(date: date, amount: amt, existing: existingTransactions)
            rows.append(ParsedRow(
                date: date,
                merchant: cleanMerchantName(merchant),
                amount: amt,
                currencyCode: defaultCurrency.uppercased(),
                direction: .purchase,
                categoryHint: nil,
                isPossibleDuplicate: duplicate,
                isSelected: !duplicate
            ))
        }
        guard !rows.isEmpty else { throw ImportError.noRowsFound }
        return rows.sorted { $0.date > $1.date }
    }

    // MARK: - PDF Statement Parsing

    static func parsePDF(
        data: Data,
        defaultCurrency: String,
        existingTransactions: [Transaction] = []
    ) throws -> [ParsedRow] {
        guard let document = PDFDocument(data: data) else {
            throw ImportError.unreadableFile
        }
        var fullText = ""
        for pageIndex in 0..<document.pageCount {
            if let pageString = document.page(at: pageIndex)?.string {
                fullText += pageString + "\n"
            }
        }
        guard !fullText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ImportError.emptyContent
        }

        let currentYear = Calendar.current.component(.year, from: Date())
        let skipKeywords = [
            "previous balance", "new balance", "minimum payment", "total fees", "total interest",
            "credit limit", "available credit", "statement closing", "opening balance", "ending balance",
            "payment due date", "total payments", "total purchases", "page "
        ]

        // Matches e.g.: "12/14/2026 BLUE BOTTLE COFFEE $6.75" or "12/14 TRADER JOES #102 84.20" or "Dec 14 UBER EATS -23.50"
        let pattern = #"^\s*(\d{1,2}/\d{1,2}(?:/\d{2,4})?|[A-Za-z]{3}\s+\d{1,2}(?:,?\s+\d{4})?)\s+(.+?)\s+(-?\$?\s?[\d,]+\.\d{2}(?:\s?CR)?)\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            throw ImportError.noRowsFound
        }

        var rows: [ParsedRow] = []
        let lines = fullText.components(separatedBy: .newlines)

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let lower = line.lowercased()
            if skipKeywords.contains(where: { lower.contains($0) }) { continue }

            let nsLine = line as NSString
            let range = NSRange(location: 0, length: nsLine.length)
            guard let match = regex.firstMatch(in: line, range: range), match.numberOfRanges >= 4 else {
                continue
            }

            let dateToken = nsLine.substring(with: match.range(at: 1))
            let merchantToken = nsLine.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            let amountToken = nsLine.substring(with: match.range(at: 3))

            guard merchantToken.count >= 2 else { continue }
            guard let date = parseDate(dateToken, fallbackYear: currentYear) else { continue }
            let isCredit = amountToken.uppercased().contains("CR")
            guard let rawAmount = parseSignedAmount(amountToken.replacingOccurrences(of: "CR", with: "", options: .caseInsensitive)),
                  rawAmount != 0 else { continue }

            let amount = abs(rawAmount)
            let direction: TransactionDirection = (isCredit || merchantToken.lowercased().contains("refund")) ? .refund : .purchase
            let duplicate = isDuplicate(date: date, amount: amount, existing: existingTransactions)

            rows.append(ParsedRow(
                date: date,
                merchant: cleanMerchantName(merchantToken),
                amount: amount,
                currencyCode: defaultCurrency.uppercased(),
                direction: direction,
                categoryHint: nil,
                isPossibleDuplicate: duplicate,
                isSelected: !duplicate
            ))
        }

        guard !rows.isEmpty else { throw ImportError.noRowsFound }
        return rows.sorted { $0.date > $1.date }
    }

    // MARK: - Helpers

    private static func isDuplicate(date: Date, amount: Decimal, existing: [Transaction]) -> Bool {
        let cal = Calendar.current
        return existing.contains { tx in
            guard tx.verificationState != .discarded && tx.verificationState != .mergedArchive else { return false }
            guard tx.amount == amount else { return false }
            let diffDays = abs(cal.dateComponents([.day], from: cal.startOfDay(for: tx.occurredAt), to: cal.startOfDay(for: date)).day ?? 99)
            return diffDays <= 1
        }
    }

    private static func cleanMerchantName(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        if cleaned == cleaned.uppercased() && cleaned.count > 4 {
            return cleaned.capitalized
        }
        return cleaned
    }

    private static func parseSignedAmount(_ raw: String) -> Decimal? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let isParenNegative = text.hasPrefix("(") && text.hasSuffix(")")
        if isParenNegative {
            text = String(text.dropFirst().dropLast())
        }
        text = text
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "£", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard let value = Decimal(string: text) else { return nil }
        return isParenNegative ? -abs(value) : value
    }

    private static func parseDate(_ raw: String, fallbackYear: Int? = nil) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let formats = [
            "yyyy-MM-dd",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "MM/dd/yyyy",
            "M/d/yyyy",
            "MM/dd/yy",
            "M/d/yy",
            "MMM d, yyyy",
            "MMM d yyyy",
            "MM-dd-yyyy"
        ]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            formatter.dateFormat = fmt
            if let date = formatter.date(from: text) {
                return date
            }
        }

        // Handle short statement dates without year (e.g. "12/14" or "Dec 14").
        if let fallbackYear {
            let shortFormats = ["MM/dd", "M/d", "MMM d"]
            for fmt in shortFormats {
                formatter.dateFormat = fmt
                if let partial = formatter.date(from: text) {
                    var comps = Calendar.current.dateComponents([.month, .day], from: partial)
                    comps.year = fallbackYear
                    return Calendar.current.date(from: comps)
                }
            }
        }
        return nil
    }

    private static func splitCSVLines(_ text: String) -> [String] {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
    }

    private static func parseCSVRow(_ line: String) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "\"" {
                if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                    current.append("\"")
                    i += 1
                } else {
                    inQuotes.toggle()
                }
            } else if ch == "," && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(ch)
            }
            i += 1
        }
        fields.append(current)
        return fields
    }
}
