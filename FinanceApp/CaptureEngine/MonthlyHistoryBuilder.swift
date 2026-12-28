import Foundation

/// Single shared source of truth for monthly & yearly spending history across
/// Transactions (`LedgerHistoryView`), Budget (`BudgetHistoryView`), and future Insights.
/// Computes directly from SwiftData `Transaction` records — zero duplicated stored data.
nonisolated enum MonthlyHistoryBuilder {

    struct MonthEntry: Identifiable, Sendable, Equatable {
        let monthStart: Date
        let monthKey: String
        let monthOffset: Int
        let totalSpent: Decimal
        let transactionCount: Int
        let isCurrentMonth: Bool

        var id: Date { monthStart }
    }

    struct YearSection: Identifiable, Sendable, Equatable {
        let year: Int
        let totalSpent: Decimal
        let totalTransactions: Int
        let months: [MonthEntry]

        var id: Int { year }
    }

    /// Builds year-grouped history sections (newest first) using exact `Decimal` math.
    /// Counts only `tx.isCountedInSpending` transactions so totals and counts match identically
    /// across Transactions, Budget, and future Insights.
    static func yearSections(
        transactions: [Transaction],
        homeCurrency: String,
        unlockedMonthKeys: Set<String> = AppPreferences.unlockedMonthKeys(),
        includeCurrentMonth: Bool = true,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [YearSection] {
        let currentStart = BudgetCalculations.monthStart(for: now, calendar: calendar)
        var byMonthStart: [Date: (total: Decimal, count: Int)] = [:]

        for tx in transactions where tx.isCountedInSpending {
            let start = BudgetCalculations.monthStart(for: tx.occurredAt, calendar: calendar)
            let amt = tx.signedSpendingAmount(in: homeCurrency) ?? .zero
            var entry = byMonthStart[start] ?? (.zero, 0)
            entry.total += amt
            entry.count += 1
            byMonthStart[start] = entry
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        for key in unlockedMonthKeys {
            if let date = formatter.date(from: key) {
                let start = BudgetCalculations.monthStart(for: date, calendar: calendar)
                if byMonthStart[start] == nil {
                    byMonthStart[start] = (.zero, 0)
                }
            }
        }

        var grouped: [Int: [MonthEntry]] = [:]
        for (start, info) in byMonthStart {
            let offset = calendar.dateComponents([.month], from: currentStart, to: start).month ?? 0
            guard offset <= 0 else { continue }
            if !includeCurrentMonth && offset == 0 { continue }

            let year = calendar.component(.year, from: start)
            let entry = MonthEntry(
                monthStart: start,
                monthKey: BudgetCalculations.monthKey(from: start, calendar: calendar),
                monthOffset: offset,
                totalSpent: info.total,
                transactionCount: info.count,
                isCurrentMonth: offset == 0
            )
            grouped[year, default: []].append(entry)
        }

        return grouped.keys.sorted(by: >).compactMap { year in
            let entries = (grouped[year] ?? []).sorted { $0.monthStart > $1.monthStart }
            guard !entries.isEmpty else { return nil }
            let yearTotal = entries.reduce(Decimal.zero) { $0 + $1.totalSpent }
            let yearCount = entries.reduce(0) { $0 + $1.transactionCount }
            return YearSection(
                year: year,
                totalSpent: yearTotal,
                totalTransactions: yearCount,
                months: entries
            )
        }
    }
}
