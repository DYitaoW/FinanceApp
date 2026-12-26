import Foundation

/// Pure calendar pacing and spending math helpers for the Budget tab.
nonisolated enum BudgetCalculations {

    /// Returns 0...1 elapsed fraction of the current month for the `Today` pacing tick.
    /// Returns `nil` for past or future months so the tick only appears on the active month.
    static func paceFraction(for monthDate: Date, now: Date = Date(), calendar: Calendar = .current) -> Double? {
        guard calendar.isDate(monthDate, equalTo: now, toGranularity: .month) else {
            return nil
        }
        guard let range = calendar.range(of: .day, in: .month, for: now) else {
            return nil
        }
        let day = calendar.component(.day, from: now)
        let total = max(1, range.count)
        return max(0, min(1, Double(day) / Double(total)))
    }

    static func isCurrentMonth(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, equalTo: now, toGranularity: .month)
    }

    static func monthStart(for date: Date, calendar: Calendar = .current) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: comps) ?? date
    }

    static func monthKey(from date: Date, calendar: Calendar = .current) -> String {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        return String(format: "%04d-%02d", year, month)
    }

    /// Unclamped spent fraction (e.g., 1.15 when 15% over limit) for color threshold checks.
    static func rawFraction(_ amount: Decimal, of limit: Decimal) -> Double {
        guard limit > 0 else { return 0 }
        return max(0, NSDecimalNumber(decimal: amount / limit).doubleValue)
    }

    /// Clamped 0...1 fraction for bar fill geometry.
    static func ratio(_ amount: Decimal, of limit: Decimal) -> Double {
        min(1, rawFraction(amount, of: limit))
    }

    /// Estimated flexible amount user can spend per remaining day (including today).
    static func estimatedPerDayLeft(
        flexibleLeft: Decimal,
        for monthDate: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Decimal? {
        guard flexibleLeft > 0 else { return nil }
        guard calendar.isDate(monthDate, equalTo: now, toGranularity: .month),
              let range = calendar.range(of: .day, in: .month, for: now) else {
            return nil
        }
        let currentDay = calendar.component(.day, from: now)
        let daysLeft = max(1, range.count - currentDay + 1)
        var raw = flexibleLeft / Decimal(daysLeft)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .plain)
        return rounded
    }

    /// Computes total spending (purchases minus refunds) in `homeCurrency` for a given month.
    static func spendingTotal(
        transactions: [Transaction],
        in monthDate: Date,
        homeCurrency: String,
        categoryID: UUID? = nil,
        calendar: Calendar = .current
    ) -> Decimal {
        transactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending else { return partial }
            guard calendar.isDate(tx.occurredAt, equalTo: monthDate, toGranularity: .month) else { return partial }
            if let categoryID, tx.category?.id != categoryID { return partial }
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
            return partial + amount
        }
    }

    /// Returns whole-dollar rounded formatting for compact budget labels (e.g., "$410").
    static func compactCurrency(_ amount: Decimal, code: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        var value = amount
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        let isWhole = (amount == rounded)
        formatter.maximumFractionDigits = isWhole ? 0 : 2
        formatter.minimumFractionDigits = isWhole ? 0 : 2
        return formatter.string(from: NSDecimalNumber(decimal: amount)) ?? "\(code) \(amount)"
    }
}
