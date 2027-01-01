import Foundation

/// Pure calendar pacing and spending math helpers for the Budget tab.
nonisolated enum BudgetCalculations {

    /// Represents a single budget cycle (either a calendar month or a payday period).
    struct BudgetPeriod: Sendable, Equatable {
        let start: Date
        /// Exclusive upper bound (`date >= start && date < end`).
        let end: Date
        let label: String
        let key: String
        let isCurrent: Bool
        let paceFraction: Double?
        let daysRemaining: Int?
    }

    static func currentCalendarPeriod(
        monthOffset: Int = 0,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> BudgetPeriod {
        let currentStart = monthStart(for: now, calendar: calendar)
        let clampedOffset = min(0, monthOffset)
        let targetStart = calendar.date(byAdding: .month, value: clampedOffset, to: currentStart) ?? currentStart
        let targetEnd = calendar.date(byAdding: .month, value: 1, to: targetStart) ?? targetStart.addingTimeInterval(86400 * 30)
        let isCurrent = (clampedOffset == 0)
        let sameYear = calendar.component(.year, from: targetStart) == calendar.component(.year, from: now)
        let label = sameYear
            ? targetStart.formatted(.dateTime.month(.wide))
            : targetStart.formatted(.dateTime.month(.abbreviated).year())

        let pace: Double?
        let daysLeft: Int?
        if isCurrent, let range = calendar.range(of: .day, in: .month, for: now) {
            let day = calendar.component(.day, from: now)
            let total = max(1, range.count)
            pace = max(0, min(1, Double(day) / Double(total)))
            daysLeft = max(1, total - day + 1)
        } else {
            pace = nil
            daysLeft = nil
        }

        return BudgetPeriod(
            start: targetStart,
            end: targetEnd,
            label: label,
            key: monthKey(from: targetStart, calendar: calendar),
            isCurrent: isCurrent,
            paceFraction: pace,
            daysRemaining: daysLeft
        )
    }

    struct PaceResult: Sendable {
        let fraction: Double?
        let label: String
        let note: String?
    }

    /// Computes the pacing tick position, label, and optional quiet hero caption for the selected `PacingMode`.
    static func paceResult(
        enabled: Bool,
        mode: PacingMode,
        period: BudgetPeriod,
        transactions: [Transaction],
        cap: Decimal,
        billsTotal: Decimal,
        homeCurrency: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> PaceResult {
        guard enabled, period.isCurrent, let range = calendar.range(of: .day, in: .month, for: now) else {
            return PaceResult(fraction: nil, label: mode.tickLabel, note: nil)
        }
        let todayDay = calendar.component(.day, from: now)
        let totalDays = max(1, range.count)
        let linear = max(0, min(1, Double(todayDay) / Double(totalDays)))

        switch mode {
        case .linear, .payday:
            return PaceResult(fraction: linear, label: mode.tickLabel, note: nil)

        case .weekendWeighted:
            let monthStartDate = monthStart(for: now, calendar: calendar)
            var totalWeight = 0.0
            var elapsedWeight = 0.0
            for d in 1...totalDays {
                guard let date = calendar.date(byAdding: .day, value: d - 1, to: monthStartDate) else { continue }
                let weekday = calendar.component(.weekday, from: date)
                // Fri (6), Sat (7), Sun (1) weighted 1.4x vs. Mon–Thu 1.0x.
                let weight = (weekday == 1 || weekday == 6 || weekday == 7) ? 1.4 : 1.0
                totalWeight += weight
                if d <= todayDay { elapsedWeight += weight }
            }
            let frac = totalWeight > 0 ? max(0, min(1, elapsedWeight / totalWeight)) : linear
            return PaceResult(fraction: frac, label: mode.tickLabel, note: "Weekend-weighted pace")

        case .frontLoaded:
            guard cap > 0, billsTotal > 0 else {
                return PaceResult(fraction: linear, label: mode.tickLabel, note: nil)
            }
            let billsShare = min(1.0, max(0.0, NSDecimalNumber(decimal: billsTotal / cap).doubleValue))
            let flexShare = max(0.0, 1.0 - billsShare)
            let frac = max(0, min(1, billsShare + flexShare * linear))
            return PaceResult(fraction: frac, label: mode.tickLabel, note: "Bills-first target")

        case .previousMonth:
            let prev = currentCalendarPeriod(monthOffset: -1, now: now, calendar: calendar)
            let prevSpentAll = spendingTotal(transactions: transactions, in: prev, homeCurrency: homeCurrency)
            guard prevSpentAll > 0 else {
                return PaceResult(fraction: linear, label: "Today", note: "No last month data · linear")
            }
            let prevRangeDays = calendar.range(of: .day, in: .month, for: prev.start)?.count ?? 30
            let cutoffDay = min(todayDay, prevRangeDays)
            let cutoffDate = calendar.date(byAdding: .day, value: cutoffDay, to: prev.start) ?? prev.end
            let prevToDate = transactions.reduce(Decimal.zero) { partial, tx in
                guard tx.isCountedInSpending, tx.occurredAt >= prev.start && tx.occurredAt < cutoffDate else { return partial }
                guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
                return partial + amt
            }
            let denom = cap > 0 ? cap : prevSpentAll
            let frac = max(0, min(1, NSDecimalNumber(decimal: prevToDate / denom).doubleValue))
            return PaceResult(
                fraction: frac,
                label: mode.tickLabel,
                note: "Last month: \(compactCurrency(prevToDate, code: homeCurrency)) by day \(cutoffDay)"
            )

        case .historical:
            var fractions: [Double] = []
            var toDateAmounts: [Decimal] = []
            for offset in -6 ... -1 {
                let p = currentCalendarPeriod(monthOffset: offset, now: now, calendar: calendar)
                let total = spendingTotal(transactions: transactions, in: p, homeCurrency: homeCurrency)
                guard total > 0 else { continue }
                let pDays = calendar.range(of: .day, in: .month, for: p.start)?.count ?? 30
                let cutoffDay = min(todayDay, pDays)
                let cutoffDate = calendar.date(byAdding: .day, value: cutoffDay, to: p.start) ?? p.end
                let toDate = transactions.reduce(Decimal.zero) { partial, tx in
                    guard tx.isCountedInSpending, tx.occurredAt >= p.start && tx.occurredAt < cutoffDate else { return partial }
                    guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
                    return partial + amt
                }
                fractions.append(max(0, min(1, NSDecimalNumber(decimal: toDate / total).doubleValue)))
                toDateAmounts.append(toDate)
            }
            guard !fractions.isEmpty else {
                return PaceResult(fraction: linear, label: "Today", note: "No history yet · linear")
            }
            let avgFrac = fractions.reduce(0, +) / Double(fractions.count)
            var avgAmount = toDateAmounts.reduce(Decimal.zero, +) / Decimal(toDateAmounts.count)
            var rounded = Decimal()
            NSDecimalRound(&rounded, &avgAmount, 0, .plain)
            return PaceResult(
                fraction: max(0, min(1, avgFrac)),
                label: mode.tickLabel,
                note: "Avg by day \(todayDay): \(compactCurrency(rounded, code: homeCurrency)) (\(fractions.count) mo)"
            )
        }
    }

    /// Returns all payday dates falling inside the given calendar month `period`.
    static func paydayDates(
        in period: BudgetPeriod,
        frequency: PaydayFrequency,
        anchorDate: Date,
        calendar: Calendar = .current
    ) -> [Date] {
        let anchor = calendar.startOfDay(for: anchorDate)
        var results: [Date] = []

        switch frequency {
        case .weekly, .biweekly:
            let stepDays = (frequency == .weekly) ? 7 : 14
            let diff = calendar.dateComponents([.day], from: anchor, to: period.start).day ?? 0
            var index = Int(floor(Double(diff) / Double(stepDays)))
            while true {
                guard let candidate = calendar.date(byAdding: .day, value: index * stepDays, to: anchor) else { break }
                if candidate >= period.end { break }
                if candidate >= period.start {
                    results.append(candidate)
                }
                index += 1
            }

        case .semimonthly:
            let comps = calendar.dateComponents([.year, .month], from: period.start)
            if let first = calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: 1)),
               first >= period.start && first < period.end {
                results.append(first)
            }
            if let fifteenth = calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: 15)),
               fifteenth >= period.start && fifteenth < period.end {
                results.append(fifteenth)
            }

        case .monthly:
            let anchorDay = min(28, max(1, calendar.component(.day, from: anchor)))
            let comps = calendar.dateComponents([.year, .month], from: period.start)
            if let payday = calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: anchorDay)),
               payday >= period.start && payday < period.end {
                results.append(payday)
            }
        }

        return results.sorted()
    }

    /// Returns 0...1 marker positions along a monthly bar for paydays inside `period`
    /// (excluding day 1 so a marker does not sit on the rounded left edge).
    static func paydayFractions(
        in period: BudgetPeriod,
        frequency: PaydayFrequency,
        anchorDate: Date,
        calendar: Calendar = .current
    ) -> [Double] {
        guard let range = calendar.range(of: .day, in: .month, for: period.start) else { return [] }
        let totalDays = max(1, range.count)
        return paydayDates(in: period, frequency: frequency, anchorDate: anchorDate, calendar: calendar)
            .compactMap { date -> Double? in
                let day = calendar.component(.day, from: date)
                guard day > 1 && day < totalDays else { return nil }
                return max(0, min(1, Double(day) / Double(totalDays)))
            }
    }

    /// Returns the next payday on or after `now` for quiet hero/settings guidance.
    static func nextPayday(
        onOrAfter now: Date = Date(),
        frequency: PaydayFrequency,
        anchorDate: Date,
        calendar: Calendar = .current
    ) -> Date {
        let today = calendar.startOfDay(for: now)
        let anchor = calendar.startOfDay(for: anchorDate)

        switch frequency {
        case .weekly, .biweekly:
            let stepDays = (frequency == .weekly) ? 7 : 14
            let diff = calendar.dateComponents([.day], from: anchor, to: today).day ?? 0
            let index = Int(ceil(Double(diff) / Double(stepDays)))
            return calendar.date(byAdding: .day, value: index * stepDays, to: anchor) ?? today

        case .semimonthly:
            let comps = calendar.dateComponents([.year, .month, .day], from: today)
            let day = comps.day ?? 1
            if day == 1 || day == 15 {
                return today
            } else if day < 15 {
                return calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: 15)) ?? today
            } else if let nextMonth = calendar.date(byAdding: .month, value: 1, to: today) {
                let nc = calendar.dateComponents([.year, .month], from: nextMonth)
                return calendar.date(from: DateComponents(year: nc.year, month: nc.month, day: 1)) ?? nextMonth
            }
            return today

        case .monthly:
            let anchorDay = min(28, max(1, calendar.component(.day, from: anchor)))
            let comps = calendar.dateComponents([.year, .month, .day], from: today)
            if let thisMonth = calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: anchorDay)),
               thisMonth >= today {
                return thisMonth
            }
            if let nextMonth = calendar.date(byAdding: .month, value: 1, to: today) {
                let nc = calendar.dateComponents([.year, .month], from: nextMonth)
                return calendar.date(from: DateComponents(year: nc.year, month: nc.month, day: anchorDay)) ?? nextMonth
            }
            return today
        }
    }

    struct PaydaySnapshot: Sendable {
        let cycle: BudgetPeriod
        let budget: Decimal
        let spent: Decimal
        let remaining: Decimal
        let perDayLeft: Decimal?
        let isOver: Bool
    }

    /// Computes active payday cycle remaining budget, prorating from `monthlyCap` when no
    /// explicit `customPaydayBudget` is set.
    static func paydaySnapshot(
        transactions: [Transaction],
        monthlyCap: Decimal,
        customPaydayBudget: Decimal?,
        frequency: PaydayFrequency,
        anchorDate: Date,
        homeCurrency: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> PaydaySnapshot? {
        let cycle = paydayPeriod(offset: 0, frequency: frequency, anchorDate: anchorDate, now: now, calendar: calendar)
        let effectiveBudget: Decimal
        if let customPaydayBudget, customPaydayBudget > 0 {
            effectiveBudget = customPaydayBudget
        } else if monthlyCap > 0, let monthRange = calendar.range(of: .day, in: .month, for: now) {
            let cycleDays = max(1, calendar.dateComponents([.day], from: cycle.start, to: cycle.end).day ?? 14)
            let monthDays = max(1, monthRange.count)
            var raw = monthlyCap * Decimal(cycleDays) / Decimal(monthDays)
            var rounded = Decimal()
            NSDecimalRound(&rounded, &raw, 0, .plain)
            effectiveBudget = rounded
        } else {
            return nil
        }

        let spent = spendingTotal(transactions: transactions, in: cycle, homeCurrency: homeCurrency)
        let remaining = effectiveBudget - spent
        let perDay = estimatedPerDayLeft(flexibleLeft: remaining, daysRemaining: cycle.daysRemaining)
        return PaydaySnapshot(
            cycle: cycle,
            budget: effectiveBudget,
            spent: spent,
            remaining: remaining,
            perDayLeft: perDay,
            isOver: remaining < 0
        )
    }

    static func paydayPeriod(
        offset: Int = 0,
        frequency: PaydayFrequency,
        anchorDate: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> BudgetPeriod {
        let today = calendar.startOfDay(for: now)
        let anchor = calendar.startOfDay(for: anchorDate)
        let clampedOffset = min(0, offset)

        let baseStart: Date
        let baseEnd: Date

        switch frequency {
        case .weekly, .biweekly:
            let length = (frequency == .weekly) ? 7 : 14
            let diffDays = calendar.dateComponents([.day], from: anchor, to: today).day ?? 0
            let periodIndex = Int(floor(Double(diffDays) / Double(length))) + clampedOffset
            baseStart = calendar.date(byAdding: .day, value: periodIndex * length, to: anchor) ?? today
            baseEnd = calendar.date(byAdding: .day, value: length, to: baseStart) ?? baseStart.addingTimeInterval(Double(length) * 86400)

        case .semimonthly:
            // Standard 1st–14th and 15th–end-of-month cycles.
            let comps = calendar.dateComponents([.year, .month, .day], from: today)
            let isFirstHalf = (comps.day ?? 1) < 15
            var curStart = calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: isFirstHalf ? 1 : 15)) ?? today
            if clampedOffset < 0 {
                for _ in 0..<abs(clampedOffset) {
                    let c = calendar.dateComponents([.year, .month, .day], from: curStart)
                    if (c.day ?? 1) >= 15 {
                        curStart = calendar.date(from: DateComponents(year: c.year, month: c.month, day: 1)) ?? curStart
                    } else if let prevMonth = calendar.date(byAdding: .month, value: -1, to: curStart) {
                        let pc = calendar.dateComponents([.year, .month], from: prevMonth)
                        curStart = calendar.date(from: DateComponents(year: pc.year, month: pc.month, day: 15)) ?? prevMonth
                    }
                }
            }
            baseStart = curStart
            let sc = calendar.dateComponents([.year, .month, .day], from: baseStart)
            if (sc.day ?? 1) < 15 {
                baseEnd = calendar.date(from: DateComponents(year: sc.year, month: sc.month, day: 15)) ?? baseStart.addingTimeInterval(14 * 86400)
            } else if let nextMonth = calendar.date(byAdding: .month, value: 1, to: baseStart) {
                let nc = calendar.dateComponents([.year, .month], from: nextMonth)
                baseEnd = calendar.date(from: DateComponents(year: nc.year, month: nc.month, day: 1)) ?? nextMonth
            } else {
                baseEnd = baseStart.addingTimeInterval(16 * 86400)
            }

        case .monthly:
            let anchorDay = min(28, max(1, calendar.component(.day, from: anchor)))
            let todayComps = calendar.dateComponents([.year, .month, .day], from: today)
            var currentStart = calendar.date(from: DateComponents(year: todayComps.year, month: todayComps.month, day: anchorDay)) ?? today
            if currentStart > today, let prev = calendar.date(byAdding: .month, value: -1, to: currentStart) {
                currentStart = prev
            }
            baseStart = calendar.date(byAdding: .month, value: clampedOffset, to: currentStart) ?? currentStart
            baseEnd = calendar.date(byAdding: .month, value: 1, to: baseStart) ?? baseStart.addingTimeInterval(30 * 86400)
        }

        let displayEnd = calendar.date(byAdding: .day, value: -1, to: baseEnd) ?? baseStart
        let startText = baseStart.formatted(.dateTime.month(.abbreviated).day())
        let endText = displayEnd.formatted(.dateTime.month(.abbreviated).day())
        let isCurrent = (clampedOffset == 0)

        let totalDays = max(1, calendar.dateComponents([.day], from: baseStart, to: baseEnd).day ?? 1)
        let pace: Double?
        let daysLeft: Int?
        if isCurrent {
            let elapsed = max(1, min(totalDays, (calendar.dateComponents([.day], from: baseStart, to: today).day ?? 0) + 1))
            pace = max(0, min(1, Double(elapsed) / Double(totalDays)))
            daysLeft = max(1, totalDays - elapsed + 1)
        } else {
            pace = nil
            daysLeft = nil
        }

        let key = "pay-\(monthKey(from: baseStart, calendar: calendar))-\(String(format: "%02d", calendar.component(.day, from: baseStart)))"
        return BudgetPeriod(
            start: baseStart,
            end: baseEnd,
            label: "\(startText) – \(endText)",
            key: key,
            isCurrent: isCurrent,
            paceFraction: pace,
            daysRemaining: daysLeft
        )
    }

    struct SurplusCandidate: Sendable {
        let id: UUID
        let remainingTarget: Decimal
        let sharePercent: Int
    }

    struct SurplusAllocation: Sendable {
        let goalID: UUID
        let amount: Decimal
    }

    /// Splits a positive month-end `surplus` across eligible savings goals using their
    /// `sharePercent` (0–100). If total shares exceed 100%, scales down proportionally.
    /// Each goal's allocation is capped at its `remainingTarget` so goals never overfill.
    static func surplusAllocations(
        surplus: Decimal,
        candidates: [SurplusCandidate]
    ) -> [SurplusAllocation] {
        guard surplus > 0 else { return [] }
        let eligible = candidates.filter { $0.sharePercent > 0 && $0.remainingTarget > 0 }
        let totalShare = eligible.reduce(0) { $0 + $1.sharePercent }
        guard totalShare > 0 else { return [] }

        let denominator = Decimal(max(100, totalShare))
        var results: [SurplusAllocation] = []
        var allocatedSoFar = Decimal.zero

        for candidate in eligible {
            let maxLeft = surplus - allocatedSoFar
            guard maxLeft > 0 else { break }
            var raw = surplus * Decimal(candidate.sharePercent) / denominator
            var rounded = Decimal()
            NSDecimalRound(&rounded, &raw, 2, .plain)
            let amount = min(rounded, min(candidate.remainingTarget, maxLeft))
            guard amount > 0 else { continue }
            results.append(SurplusAllocation(goalID: candidate.id, amount: amount))
            allocatedSoFar += amount
        }
        return results
    }

    /// Sums `monthlyLimit` for all spending categories except `"Other"` (positive limits only).
    static func nonOtherAllocatedTotal(
        rules: [BudgetRule],
        replacingRuleID: UUID? = nil,
        withLimit replacement: Decimal? = nil
    ) -> Decimal {
        rules.reduce(Decimal.zero) { partial, rule in
            guard !rule.isOverallCap, let name = rule.category?.name, name != "Other" else {
                return partial
            }
            let value: Decimal
            if let replacingRuleID, rule.id == replacingRuleID, let replacement {
                value = replacement
            } else {
                value = rule.monthlyLimit
            }
            return value > 0 ? partial + value : partial
        }
    }

    /// Reconciles the `"Other"` category budget against the overall cap:
    /// - When non-Other category caps total `< overallCap`, allocates the remainder to `"Other"`.
    /// - When non-Other category caps total `>= overallCap`, sets `"Other"` to `0` and returns the overage (`> 0`).
    @MainActor
    @discardableResult
    static func reconcileOtherBudget(overallCap: Decimal, rules: [BudgetRule]) -> Decimal {
        guard overallCap > 0 else { return .zero }
        let allocated = nonOtherAllocatedTotal(rules: rules)
        let otherRule = rules.first { !$0.isOverallCap && $0.category?.name == "Other" }

        if allocated < overallCap {
            let remainder = overallCap - allocated
            if let otherRule {
                otherRule.monthlyLimit = remainder
                otherRule.updatedAt = Date()
            }
            return .zero
        } else {
            if let otherRule {
                otherRule.monthlyLimit = .zero
                otherRule.updatedAt = Date()
            }
            return max(.zero, allocated - overallCap)
        }
    }

    /// Returns active recurring expenses due today or within `daysAhead` days, sorted soonest first.
    static func upcomingRecurringItems(
        expenses: [RecurringExpense],
        limit: Int = 3,
        daysAhead: Int = 30,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [RecurringExpense] {
        let startOfToday = calendar.startOfDay(for: now)
        let cutoff = calendar.date(byAdding: .day, value: max(1, daysAhead), to: startOfToday) ?? startOfToday
        let filtered = expenses
            .filter { $0.isActive && $0.amount > 0 && $0.nextDueDate >= startOfToday && $0.nextDueDate <= cutoff }
            .sorted { $0.nextDueDate < $1.nextDueDate }
        return Array(filtered.prefix(max(1, limit)))
    }

    /// Totals every remaining active recurring occurrence falling inside `period` (after `now`),
    /// separating `Bills & Utilities` recurring payments from other categories so nothing is
    /// double-counted against the Bills & Utilities estimate while still factoring all recurring
    /// costs into the committed estimate & pacing bar.
    static func upcomingRecurringSplit(
        expenses: [RecurringExpense],
        in period: BudgetPeriod,
        homeCurrency: String,
        billsCategoryID: UUID?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> (billsUpcoming: Decimal, otherUpcoming: Decimal) {
        guard period.isCurrent else { return (.zero, .zero) }
        var billsTotal = Decimal.zero
        var otherTotal = Decimal.zero
        let targetCurrency = homeCurrency.uppercased()

        for expense in expenses where expense.isActive && expense.amount > 0 {
            guard expense.currencyCode.uppercased() == targetCurrency else { continue }
            var due = expense.nextDueDate
            var guardCount = 0
            while due < period.end && guardCount < 12 {
                if due >= period.start && due > now {
                    if let billsCategoryID, expense.category?.id == billsCategoryID {
                        billsTotal += expense.amount
                    } else {
                        otherTotal += expense.amount
                    }
                }
                let next = expense.frequency.nextDate(after: due, calendar: calendar)
                if next <= due { break }
                due = next
                guardCount += 1
            }
        }
        return (billsTotal, otherTotal)
    }

    /// Returns the remaining unpaid portion of must-pay bills and recurring expenses for the hero bar.
    /// Avoids double-counting `Bills & Utilities` recurring charges already covered by `billsBudget`,
    /// while adding recurring charges from other categories directly into the committed estimate.
    static func remainingBillsReserve(
        billsSpent: Decimal,
        billsBudget: Decimal,
        upcomingRecurringBills: Decimal,
        upcomingOtherRecurring: Decimal = .zero
    ) -> Decimal {
        let fromBudget = billsBudget > 0 ? max(.zero, billsBudget - billsSpent) : .zero
        let billsPart = max(fromBudget, max(.zero, upcomingRecurringBills))
        return billsPart + max(.zero, upcomingOtherRecurring)
    }

    static func estimatedPerDayLeft(flexibleLeft: Decimal, daysRemaining: Int?) -> Decimal? {
        guard flexibleLeft > 0, let daysRemaining, daysRemaining > 0 else { return nil }
        var raw = flexibleLeft / Decimal(daysRemaining)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .plain)
        return rounded
    }

    static func spendingTotal(
        transactions: [Transaction],
        in period: BudgetPeriod,
        homeCurrency: String,
        categoryID: UUID? = nil
    ) -> Decimal {
        transactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending else { return partial }
            guard tx.occurredAt >= period.start && tx.occurredAt < period.end else { return partial }
            if let categoryID {
                return partial + tx.amountForCategory(id: categoryID, in: homeCurrency)
            }
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
            return partial + amount
        }
    }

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
            if let categoryID {
                return partial + tx.amountForCategory(id: categoryID, in: homeCurrency)
            }
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
            return partial + amount
        }
    }

    /// Returns compact locale-aware currency formatting (e.g., "$410" or "$410.50")
    /// using Swift's internally cached `Decimal.FormatStyle.Currency`.
    static func compactCurrency(_ amount: Decimal, code: String) -> String {
        var value = amount
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        let isWhole = (amount == rounded)
        if isWhole {
            return amount.formatted(.currency(code: code).precision(.fractionLength(0)))
        }
        return amount.formatted(.currency(code: code).precision(.fractionLength(2)))
    }

    static func currencySymbol(for code: String) -> String {
        let locale = Locale.current
        if locale.currency?.identifier.uppercased() == code.uppercased(),
           let symbol = locale.currencySymbol {
            return symbol
        }
        return code.uppercased()
    }
}
