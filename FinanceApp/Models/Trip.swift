import Foundation
import SwiftData

/// CloudKit-safe Trip entity grouping all charges within a date range into its own tracking scope.
@Model
final class Trip {
    var id: UUID = UUID()
    var name: String = ""
    var startDate: Date = Date()
    var endDate: Date = Date()
    var budgetAmount: Decimal = Decimal.zero
    var currencyCode: String = "USD"
    var excludeFromMonthlyBudget: Bool = false
    var symbolName: String = "airplane"
    var notes: String?
    var createdAt: Date = Date()

    init(
        id: UUID = UUID(),
        name: String,
        startDate: Date,
        endDate: Date,
        budgetAmount: Decimal = .zero,
        currencyCode: String = "USD",
        excludeFromMonthlyBudget: Bool = false,
        symbolName: String = "airplane",
        notes: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
        self.budgetAmount = budgetAmount
        self.currencyCode = currencyCode.uppercased()
        self.excludeFromMonthlyBudget = excludeFromMonthlyBudget
        self.symbolName = symbolName
        self.notes = notes
        self.createdAt = createdAt
    }

    /// Inclusive start-of-day lower bound.
    var rangeStart: Date {
        Calendar.current.startOfDay(for: startDate)
    }

    /// Exclusive end-of-day upper bound (start of day after `endDate`).
    var rangeEndExclusive: Date {
        let cal = Calendar.current
        let endStart = cal.startOfDay(for: endDate)
        return cal.date(byAdding: .day, value: 1, to: endStart) ?? endStart.addingTimeInterval(86400)
    }

    var dayCount: Int {
        let cal = Calendar.current
        let diff = cal.dateComponents([.day], from: rangeStart, to: rangeEndExclusive).day ?? 1
        return max(1, diff)
    }

    func contains(_ date: Date) -> Bool {
        date >= rangeStart && date < rangeEndExclusive
    }

    private nonisolated static let excludedCategoryTokens: [String] = [
        "bills & utilities",
        "bill",
        "utilit",
        "subscription",
        "payroll",
        "salary",
        "rent",
        "mortgage",
        "insurance",
        "income",
        "transfers & payments"
    ]

    private nonisolated static let excludedMerchantOrNoteTokens: [String] = [
        "payroll",
        "salary",
        "direct deposit",
        "paycheck",
        "auto-pay",
        "autopay",
        "recurring bill",
        "monthly subscription",
        "rent payment",
        "mortgage",
        "electric bill",
        "water bill",
        "gas bill",
        "internet bill",
        "phone bill",
        "wireless bill"
    ]

    /// Lowercased active recurring expense names for fast matching against trip-window charges.
    nonisolated static func normalizedRecurringNames(from expenses: [RecurringExpense]) -> Set<String> {
        Set(
            expenses
                .filter(\.isActive)
                .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { $0.count >= 3 }
        )
    }

    /// Returns `true` when an item represents an ongoing non-trip obligation (bills, utilities,
    /// payroll, or monthly subscriptions) that should never be counted toward a trip's cost.
    nonisolated static func isExcludedNonTripItem(
        categoryName: String?,
        merchantName: String,
        rawMerchant: String = "",
        note: String? = nil,
        recurringNames: Set<String> = []
    ) -> Bool {
        if let cat = categoryName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !cat.isEmpty {
            if excludedCategoryTokens.contains(where: { cat.contains($0) }) {
                return true
            }
        }
        let merchantLower = merchantName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let rawLower = rawMerchant.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let noteLower = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if !recurringNames.isEmpty {
            for rName in recurringNames {
                if merchantLower == rName
                    || merchantLower.contains(rName)
                    || (merchantLower.count >= 4 && rName.contains(merchantLower)) {
                    return true
                }
            }
        }

        return excludedMerchantOrNoteTokens.contains(where: {
            merchantLower.contains($0) || rawLower.contains($0) || noteLower.contains($0)
        })
    }

    /// Returns `true` when a transaction falls within the trip's dates, counts as spending,
    /// and is not an excluded non-trip obligation (bills, utilities, payroll, subscriptions).
    func includesTransaction(_ tx: Transaction, recurringNames: Set<String> = []) -> Bool {
        guard contains(tx.occurredAt), tx.isCountedInSpending else { return false }
        return !Self.isExcludedNonTripItem(
            categoryName: tx.category?.name,
            merchantName: tx.cleanMerchant,
            rawMerchant: tx.rawMerchant,
            note: tx.note,
            recurringNames: recurringNames
        )
    }

    func isActive(on now: Date = Date()) -> Bool {
        contains(now)
    }

    func isUpcoming(on now: Date = Date()) -> Bool {
        rangeStart > Calendar.current.startOfDay(for: now)
    }

    func statusLabel(on now: Date = Date()) -> String {
        if isActive(on: now) { return "Active" }
        if isUpcoming(on: now) { return "Upcoming" }
        return "Ended"
    }

    var dateRangeLabel: String {
        let cal = Calendar.current
        let startText = startDate.formatted(.dateTime.month(.abbreviated).day())
        let endText = cal.isDate(startDate, equalTo: endDate, toGranularity: .month)
            ? endDate.formatted(.dateTime.day())
            : endDate.formatted(.dateTime.month(.abbreviated).day())
        let sameYear = cal.component(.year, from: startDate) == cal.component(.year, from: endDate)
        if sameYear {
            return "\(startText) – \(endText)"
        }
        return "\(startDate.formatted(.dateTime.month(.abbreviated).day().year())) – \(endDate.formatted(.dateTime.month(.abbreviated).day().year()))"
    }
}
