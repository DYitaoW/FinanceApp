import Foundation
import SwiftUI

/// Pure exact-`Decimal` math and pattern detection helpers for the Insights tab.
nonisolated enum InsightsCalculations {

    // MARK: - Insights Timeframe

    enum Timeframe: String, CaseIterable, Identifiable, Sendable {
        case weekly
        case monthly
        case quarterly
        case yearly

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .weekly: "Weekly"
            case .monthly: "Monthly"
            case .quarterly: "Quarterly"
            case .yearly: "Yearly"
            }
        }

        var bucketTitle: String {
            switch self {
            case .weekly: "Spend per day"
            case .monthly: "Spend per day"
            case .quarterly: "Spend per week"
            case .yearly: "Spend per month"
            }
        }

        var previousSectionTitle: String {
            switch self {
            case .weekly: "PREVIOUS WEEKS"
            case .monthly: "PREVIOUS MONTHS"
            case .quarterly: "PREVIOUS QUARTERS"
            case .yearly: "PREVIOUS YEARS"
            }
        }

        var paceNavTitle: String {
            switch self {
            case .weekly: "Weekly Pace"
            case .monthly: "Monthly Pace"
            case .quarterly: "Quarterly Pace"
            case .yearly: "Yearly Pace"
            }
        }

        var firstPeriodLabel: String {
            switch self {
            case .weekly: "First week"
            case .monthly: "First month"
            case .quarterly: "First quarter"
            case .yearly: "First year"
            }
        }

        var comparisonWord: String {
            switch self {
            case .weekly: "last week"
            case .monthly: "last month"
            case .quarterly: "last quarter"
            case .yearly: "last year"
            }
        }

        var averageWord: String {
            switch self {
            case .weekly: "6-week avg"
            case .monthly: "6-month avg"
            case .quarterly: "4-quarter avg"
            case .yearly: "3-year avg"
            }
        }
    }

    static func period(
        for timeframe: Timeframe,
        offset: Int = 0,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> BudgetCalculations.BudgetPeriod {
        let clampedOffset = min(0, offset)

        switch timeframe {
        case .monthly:
            return BudgetCalculations.currentCalendarPeriod(monthOffset: clampedOffset, now: now, calendar: calendar)

        case .weekly:
            var monCal = Calendar(identifier: .gregorian)
            monCal.firstWeekday = 2
            monCal.timeZone = calendar.timeZone
            let todayStart = monCal.startOfDay(for: now)
            let weekday = monCal.component(.weekday, from: todayStart)
            let daysFromMonday = (weekday + 5) % 7
            let currentMonday = monCal.date(byAdding: .day, value: -daysFromMonday, to: todayStart) ?? todayStart
            let targetStart = monCal.date(byAdding: .day, value: clampedOffset * 7, to: currentMonday) ?? currentMonday
            let targetEnd = monCal.date(byAdding: .day, value: 7, to: targetStart) ?? targetStart.addingTimeInterval(7 * 86400)
            let displayEnd = monCal.date(byAdding: .day, value: -1, to: targetEnd) ?? targetStart
            let startText = targetStart.formatted(.dateTime.month(.abbreviated).day())
            let endText = monCal.isDate(targetStart, equalTo: displayEnd, toGranularity: .month)
                ? displayEnd.formatted(.dateTime.day())
                : displayEnd.formatted(.dateTime.month(.abbreviated).day())
            let isCurrent = (clampedOffset == 0)
            let pace: Double? = isCurrent ? max(0, min(1, Double(daysFromMonday + 1) / 7.0)) : nil
            let daysLeft: Int? = isCurrent ? max(1, 7 - daysFromMonday) : nil
            return BudgetCalculations.BudgetPeriod(
                start: targetStart,
                end: targetEnd,
                label: "\(startText) – \(endText)",
                key: "wk-\(targetStart.formatted(.iso8601.year().month().day()))",
                isCurrent: isCurrent,
                paceFraction: pace,
                daysRemaining: daysLeft
            )

        case .quarterly:
            let comps = calendar.dateComponents([.year, .month], from: now)
            let curYear = comps.year ?? 2026
            let curQIndex = ((comps.month ?? 1) - 1) / 3 // 0...3
            let totalQuarters = curYear * 4 + curQIndex + clampedOffset
            let targetYear = totalQuarters / 4
            let targetQIndex = ((totalQuarters % 4) + 4) % 4
            let startMonth = targetQIndex * 3 + 1
            let targetStart = calendar.date(from: DateComponents(year: targetYear, month: startMonth, day: 1)) ?? now
            let targetEnd = calendar.date(byAdding: .month, value: 3, to: targetStart) ?? targetStart.addingTimeInterval(90 * 86400)
            let isCurrent = (clampedOffset == 0)
            let totalDays = max(1, calendar.dateComponents([.day], from: targetStart, to: targetEnd).day ?? 90)
            let elapsed = max(1, min(totalDays, (calendar.dateComponents([.day], from: targetStart, to: now).day ?? 0) + 1))
            return BudgetCalculations.BudgetPeriod(
                start: targetStart,
                end: targetEnd,
                label: "Q\(targetQIndex + 1) \(targetYear)",
                key: "q-\(targetYear)-\(targetQIndex + 1)",
                isCurrent: isCurrent,
                paceFraction: isCurrent ? max(0, min(1, Double(elapsed) / Double(totalDays))) : nil,
                daysRemaining: isCurrent ? max(1, totalDays - elapsed + 1) : nil
            )

        case .yearly:
            let curYear = calendar.component(.year, from: now)
            let targetYear = curYear + clampedOffset
            let targetStart = calendar.date(from: DateComponents(year: targetYear, month: 1, day: 1)) ?? now
            let targetEnd = calendar.date(from: DateComponents(year: targetYear + 1, month: 1, day: 1)) ?? targetStart.addingTimeInterval(365 * 86400)
            let isCurrent = (clampedOffset == 0)
            let totalDays = max(1, calendar.dateComponents([.day], from: targetStart, to: targetEnd).day ?? 365)
            let elapsed = max(1, min(totalDays, (calendar.dateComponents([.day], from: targetStart, to: now).day ?? 0) + 1))
            return BudgetCalculations.BudgetPeriod(
                start: targetStart,
                end: targetEnd,
                label: "\(targetYear)",
                key: "yr-\(targetYear)",
                isCurrent: isCurrent,
                paceFraction: isCurrent ? max(0, min(1, Double(elapsed) / Double(totalDays))) : nil,
                daysRemaining: isCurrent ? max(1, totalDays - elapsed + 1) : nil
            )
        }
    }

    /// Scales a monthly budget cap cleanly to the active timeframe using exact `Decimal` math.
    static func periodBudget(monthlyBudget: Decimal, timeframe: Timeframe) -> Decimal {
        guard monthlyBudget > 0 else { return .zero }
        switch timeframe {
        case .weekly:
            var raw = monthlyBudget * Decimal(12) / Decimal(52)
            var rounded = Decimal()
            NSDecimalRound(&rounded, &raw, 0, .plain)
            return rounded
        case .monthly:
            return monthlyBudget
        case .quarterly:
            return monthlyBudget * Decimal(3)
        case .yearly:
            return monthlyBudget * Decimal(12)
        }
    }

    // MARK: - Editorial Chart Palette

    /// Curated muted editorial palette harmonizing with Alabaster & Warm Dark Espresso.
    static let chartPalette: [Color] = [
        AppColor.sage,
        AppColor.todaySpend,
        AppColor.budgetYellow,
        AppColor.terracotta,
        Color.dynamic(light: 0x7A7288, dark: 0xA89FB8), // muted plum
        Color.dynamic(light: 0x8A7F6B, dark: 0xB5AA96), // warm taupe
        Color.dynamic(light: 0x5E7E7A, dark: 0x88ACA7), // mineral teal
        Color.dynamic(light: 0xB58463, dark: 0xD4A484)  // clay
    ]

    static func categoryColor(at index: Int) -> Color {
        chartPalette[index % chartPalette.count]
    }

    // MARK: - Period Summary & Quick Insight

    struct PeriodSummary: Codable, Sendable {
        let totalSpent: Decimal
        let priorTotal: Decimal
        let deltaAmount: Decimal
        let deltaPercent: Double?
        let dailyAverage: Decimal
        let purchaseCount: Int
        let recapLine: String
    }

    static func periodSummary(
        transactions: [Transaction],
        period: BudgetCalculations.BudgetPeriod,
        priorPeriod: BudgetCalculations.BudgetPeriod,
        homeCurrency: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> PeriodSummary {
        var total = Decimal.zero
        var count = 0
        var categoryTotals: [String: Decimal] = [:]
        var priorCategoryTotals: [String: Decimal] = [:]

        for tx in transactions where tx.isCountedInSpending {
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            let catName = tx.category?.name ?? "Other"

            if tx.occurredAt >= period.start && tx.occurredAt < period.end {
                total += amount
                count += 1
                categoryTotals[catName, default: .zero] += amount
            } else if tx.occurredAt >= priorPeriod.start && tx.occurredAt < priorPeriod.end {
                priorCategoryTotals[catName, default: .zero] += amount
            }
        }

        let priorTotal = priorCategoryTotals.values.reduce(Decimal.zero, +)
        let deltaAmount = total - priorTotal
        let deltaPercent: Double? = {
            guard priorTotal > 0 else { return nil }
            return NSDecimalNumber(decimal: (deltaAmount / priorTotal) * Decimal(100)).doubleValue
        }()

        let elapsedDays: Int = {
            if period.isCurrent {
                let days = (calendar.dateComponents([.day], from: period.start, to: now).day ?? 0) + 1
                return max(1, days)
            }
            return max(1, calendar.dateComponents([.day], from: period.start, to: period.end).day ?? 30)
        }()

        var rawDaily = total / Decimal(elapsedDays)
        var roundedDaily = Decimal()
        NSDecimalRound(&roundedDaily, &rawDaily, 0, .plain)

        let recap = buildRecap(
            total: total,
            priorTotal: priorTotal,
            period: period,
            priorPeriod: priorPeriod,
            currentByCategory: categoryTotals,
            priorByCategory: priorCategoryTotals,
            transactions: transactions,
            homeCurrency: homeCurrency,
            now: now,
            calendar: calendar
        )

        return PeriodSummary(
            totalSpent: total,
            priorTotal: priorTotal,
            deltaAmount: deltaAmount,
            deltaPercent: deltaPercent,
            dailyAverage: roundedDaily,
            purchaseCount: count,
            recapLine: recap
        )
    }

    static func weeklyWinText(
        transactions: [Transaction],
        homeCurrency: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String? {
        guard let weekAgo = calendar.date(byAdding: .day, value: -7, to: now),
              let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: now) else {
            return nil
        }
        var thisWeek = Decimal.zero
        var lastWeek = Decimal.zero
        for tx in transactions where tx.isCountedInSpending {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            if tx.occurredAt >= weekAgo && tx.occurredAt <= now {
                thisWeek += amt
            } else if tx.occurredAt >= twoWeeksAgo && tx.occurredAt < weekAgo {
                lastWeek += amt
            }
        }
        if lastWeek > 0 && thisWeek < lastWeek {
            let saved = lastWeek - thisWeek
            return "Spent \(BudgetCalculations.compactCurrency(saved, code: homeCurrency)) less than last week"
        }
        if thisWeek > 0 && lastWeek == 0 {
            return "\(BudgetCalculations.compactCurrency(thisWeek, code: homeCurrency)) spent in the past 7 days"
        }
        return nil
    }

    private static func buildRecap(
        total: Decimal,
        priorTotal: Decimal,
        period: BudgetCalculations.BudgetPeriod,
        priorPeriod: BudgetCalculations.BudgetPeriod,
        currentByCategory: [String: Decimal],
        priorByCategory: [String: Decimal],
        transactions: [Transaction],
        homeCurrency: String,
        now: Date,
        calendar: Calendar
    ) -> String {
        if period.isCurrent, let weeklyWin = weeklyWinText(transactions: transactions, homeCurrency: homeCurrency, now: now, calendar: calendar) {
            return weeklyWin
        }

        if total <= 0 {
            return "No spending recorded in \(period.label)."
        }

        if priorTotal > 0 {
            let allNames = Set(currentByCategory.keys).union(priorByCategory.keys)
            var biggestShift: (name: String, delta: Decimal)?
            for name in allNames {
                let d = (currentByCategory[name] ?? .zero) - (priorByCategory[name] ?? .zero)
                if let currentBest = biggestShift {
                    if abs(d) > abs(currentBest.delta) {
                        biggestShift = (name, d)
                    }
                } else if d != 0 {
                    biggestShift = (name, d)
                }
            }
            if let shift = biggestShift, abs(shift.delta) >= 5 {
                let verb = shift.delta < 0 ? "down" : "up"
                let amtText = BudgetCalculations.compactCurrency(abs(shift.delta), code: homeCurrency)
                return "\(shift.name) is \(verb) \(amtText) vs. \(priorPeriod.label)."
            }
        }

        if let top = currentByCategory.max(by: { $0.value < $1.value }) {
            let amtText = BudgetCalculations.compactCurrency(top.value, code: homeCurrency)
            return "Top category: \(top.key) (\(amtText))."
        }

        return "\(BudgetCalculations.compactCurrency(total, code: homeCurrency)) spent in \(period.label)."
    }

    // MARK: - Category Slices & Breakdown

    struct CategorySlice: Identifiable, Codable, Sendable {
        let id: String
        let categoryID: UUID?
        let name: String
        let symbolName: String
        let spent: Decimal
        let budgetLimit: Decimal
        let share: Double
        let budgetFraction: Double
        let colorIndex: Int
    }

    static func categorySlices(
        transactions: [Transaction],
        rules: [BudgetRule],
        period: BudgetCalculations.BudgetPeriod,
        homeCurrency: String
    ) -> [CategorySlice] {
        var totalsByID: [String: (categoryID: UUID?, name: String, symbol: String, amount: Decimal)] = [:]

        let symbolLookup: [UUID: String] = rules.reduce(into: [:]) { dict, rule in
            guard let cat = rule.category else { return }
            dict[cat.id] = cat.symbolName
        }

        for tx in transactions where tx.isCountedInSpending {
            guard tx.occurredAt >= period.start && tx.occurredAt < period.end else { continue }
            for alloc in tx.categoryAllocations(in: homeCurrency, symbolLookup: symbolLookup) where alloc.amount != 0 {
                let key = alloc.categoryID?.uuidString ?? alloc.categoryName.lowercased()
                let existing = totalsByID[key]
                totalsByID[key] = (
                    alloc.categoryID,
                    alloc.categoryName,
                    existing?.symbol ?? alloc.symbolName,
                    (existing?.amount ?? .zero) + alloc.amount
                )
            }
        }

        let positiveTotals = totalsByID
            .mapValues { $0 }
            .filter { $0.value.amount > 0 }

        let grandTotal = positiveTotals.values.reduce(Decimal.zero) { $0 + $1.amount }
        guard grandTotal > 0 else { return [] }

        let budgetLookup: [UUID: Decimal] = rules.reduce(into: [:]) { dict, rule in
            guard !rule.isOverallCap, let catID = rule.category?.id else { return }
            dict[catID] = rule.monthlyLimit
        }

        let sorted = positiveTotals.sorted { $0.value.amount > $1.value.amount }
        return sorted.enumerated().map { index, entry in
            let item = entry.value
            let limit = item.categoryID.flatMap { budgetLookup[$0] } ?? .zero
            let share = max(0, min(1, NSDecimalNumber(decimal: item.amount / grandTotal).doubleValue))
            let budgetFrac = BudgetCalculations.rawFraction(item.amount, of: limit)
            return CategorySlice(
                id: entry.key,
                categoryID: item.categoryID,
                name: item.name,
                symbolName: item.symbol,
                spent: item.amount,
                budgetLimit: limit,
                share: share,
                budgetFraction: budgetFrac,
                colorIndex: index
            )
        }
    }

    // MARK: - Insights Pace Reference Mode

    enum PaceReference: String, CaseIterable, Identifiable, Sendable {
        case budgetPace
        case previousMonth
        case historicalAverage
        case none

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .budgetPace: "Budget Pace"
            case .previousMonth: "Previous Month"
            case .historicalAverage: "Average Monthly"
            case .none: "No Reference"
            }
        }

        var subtitle: String {
            switch self {
            case .budgetPace: "Even daily line toward your monthly budget"
            case .previousMonth: "Compare against last month's cumulative curve"
            case .historicalAverage: "Average cumulative pace across prior 6 months"
            case .none: "Show only your actual spending line"
            }
        }

        var legendLabel: String {
            switch self {
            case .budgetPace: "Budget pace"
            case .previousMonth: "Last month"
            case .historicalAverage: "Avg monthly"
            case .none: ""
            }
        }
    }

    // MARK: - Cumulative Monthly Spend Series

    struct DailyCumulativePoint: Identifiable, Codable, Sendable {
        let day: Int
        let date: Date
        let cumulativeSpent: Decimal
        let daySpent: Decimal
        let priorCumulative: Decimal?
        let averageCumulative: Decimal?
        let paceTarget: Decimal?
        var shortLabel: String = ""

        var id: Int { day }
    }

    /// Builds a timeframe-appropriate series (daily for Weekly/Monthly, weekly for Quarterly, monthly for Yearly),
    /// including linear budget pace, prior-period comparison, and rolling historical average comparison.
    static func cumulativeSeries(
        transactions: [Transaction],
        timeframe: Timeframe,
        periodOffset: Int,
        monthlyBudget: Decimal,
        homeCurrency: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyCumulativePoint] {
        let active = period(for: timeframe, offset: periodOffset, now: now, calendar: calendar)
        let prior = period(for: timeframe, offset: periodOffset - 1, now: now, calendar: calendar)
        let totalBudget = periodBudget(monthlyBudget: monthlyBudget, timeframe: timeframe)

        if timeframe == .monthly {
            return cumulativeMonthlySeries(
                transactions: transactions,
                period: active,
                priorPeriod: prior,
                overallBudget: totalBudget,
                homeCurrency: homeCurrency,
                now: now,
                calendar: calendar
            )
        }

        let bucketCount: Int = {
            switch timeframe {
            case .weekly: 7
            case .monthly: 30
            case .quarterly: 13
            case .yearly: 12
            }
        }()

        let historyLookback: Int = {
            switch timeframe {
            case .weekly: 6
            case .monthly: 6
            case .quarterly: 4
            case .yearly: 3
            }
        }()

        func bucketIndex(for date: Date, in p: BudgetCalculations.BudgetPeriod) -> Int {
            switch timeframe {
            case .weekly:
                let diff = calendar.dateComponents([.day], from: p.start, to: date).day ?? 0
                return min(bucketCount - 1, max(0, diff))
            case .quarterly:
                let diff = calendar.dateComponents([.day], from: p.start, to: date).day ?? 0
                return min(bucketCount - 1, max(0, diff / 7))
            case .yearly:
                let month = calendar.component(.month, from: date) - 1
                return min(11, max(0, month))
            case .monthly:
                return min(bucketCount - 1, max(0, calendar.component(.day, from: date) - 1))
            }
        }

        func bucketDate(index: Int, in p: BudgetCalculations.BudgetPeriod) -> Date {
            switch timeframe {
            case .weekly:
                return calendar.date(byAdding: .day, value: index, to: p.start) ?? p.start
            case .quarterly:
                return calendar.date(byAdding: .day, value: index * 7, to: p.start) ?? p.start
            case .yearly:
                return calendar.date(byAdding: .month, value: index, to: p.start) ?? p.start
            case .monthly:
                return calendar.date(byAdding: .day, value: index, to: p.start) ?? p.start
            }
        }

        func shortLabel(index: Int, date: Date) -> String {
            switch timeframe {
            case .weekly:
                let weekday = ["M", "T", "W", "T", "F", "S", "S"]
                return index < weekday.count ? weekday[index] : ""
            case .quarterly:
                return "W\(index + 1)"
            case .yearly:
                return date.formatted(.dateTime.month(.narrow))
            case .monthly:
                return "\(index + 1)"
            }
        }

        let cutoffIndex: Int = active.isCurrent ? bucketIndex(for: now, in: active) : (bucketCount - 1)

        var currentBuckets: [Int: Decimal] = [:]
        var priorBuckets: [Int: Decimal] = [:]
        let historyPeriods = (-historyLookback ... -1).map { period(for: timeframe, offset: periodOffset + $0, now: now, calendar: calendar) }
        var historyBuckets: [String: [Int: Decimal]] = [:]

        for tx in transactions where tx.isCountedInSpending {
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            if tx.occurredAt >= active.start && tx.occurredAt < active.end {
                currentBuckets[bucketIndex(for: tx.occurredAt, in: active), default: .zero] += amount
            } else if tx.occurredAt >= prior.start && tx.occurredAt < prior.end {
                priorBuckets[bucketIndex(for: tx.occurredAt, in: prior), default: .zero] += amount
            }
            for hp in historyPeriods where tx.occurredAt >= hp.start && tx.occurredAt < hp.end {
                historyBuckets[hp.key, default: [:]][bucketIndex(for: tx.occurredAt, in: hp), default: .zero] += amount
            }
        }

        let hasPrior = !priorBuckets.isEmpty
        let historyKeys = historyBuckets.keys.sorted()
        let hasHistory = !historyKeys.isEmpty
        var historyRunning: [String: Decimal] = [:]

        var running = Decimal.zero
        var priorRunning = Decimal.zero
        var results: [DailyCumulativePoint] = []

        for idx in 0..<bucketCount {
            let bDate = bucketDate(index: idx, in: active)
            let spent = currentBuckets[idx] ?? .zero
            if idx <= cutoffIndex {
                running += spent
            }
            if hasPrior {
                priorRunning += priorBuckets[idx] ?? .zero
            }

            let avgCum: Decimal? = {
                guard hasHistory else { return nil }
                var sum = Decimal.zero
                for key in historyKeys {
                    let next = (historyRunning[key] ?? .zero) + (historyBuckets[key]?[idx] ?? .zero)
                    historyRunning[key] = next
                    sum += next
                }
                var raw = sum / Decimal(historyKeys.count)
                var rounded = Decimal()
                NSDecimalRound(&rounded, &raw, 2, .plain)
                return max(.zero, rounded)
            }()

            let target: Decimal? = {
                guard totalBudget > 0 else { return nil }
                var raw = totalBudget * Decimal(idx + 1) / Decimal(bucketCount)
                var rounded = Decimal()
                NSDecimalRound(&rounded, &raw, 2, .plain)
                return rounded
            }()

            results.append(DailyCumulativePoint(
                day: idx + 1,
                date: bDate,
                cumulativeSpent: max(.zero, running),
                daySpent: idx <= cutoffIndex ? spent : .zero,
                priorCumulative: hasPrior ? max(.zero, priorRunning) : nil,
                averageCumulative: avgCum,
                paceTarget: target,
                shortLabel: shortLabel(index: idx, date: bDate)
            ))
        }

        return results
    }

    static func currentBucketNumber(
        timeframe: Timeframe,
        period: BudgetCalculations.BudgetPeriod,
        bucketCount: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        guard period.isCurrent else { return max(1, bucketCount) }
        switch timeframe {
        case .weekly:
            let diff = calendar.dateComponents([.day], from: period.start, to: now).day ?? 0
            return min(bucketCount, max(1, diff + 1))
        case .monthly:
            return min(bucketCount, max(1, calendar.component(.day, from: now)))
        case .quarterly:
            let diff = calendar.dateComponents([.day], from: period.start, to: now).day ?? 0
            return min(bucketCount, max(1, (diff / 7) + 1))
        case .yearly:
            return min(bucketCount, max(1, calendar.component(.month, from: now)))
        }
    }

    /// Returns past period summary entries for Weekly/Quarterly/Yearly lists in `MonthlyPaceDetailView`.
    static func periodHistoryEntries(
        transactions: [Transaction],
        timeframe: Timeframe,
        homeCurrency: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MonthlyHistoryBuilder.MonthEntry] {
        let lookback: Int = {
            switch timeframe {
            case .weekly: 12
            case .monthly: 12
            case .quarterly: 8
            case .yearly: 5
            }
        }()
        return (0 ..< lookback).compactMap { back in
            let offset = -back
            let p = period(for: timeframe, offset: offset, now: now, calendar: calendar)
            var total = Decimal.zero
            var count = 0
            for tx in transactions where tx.isCountedInSpending && tx.occurredAt >= p.start && tx.occurredAt < p.end {
                total += tx.signedSpendingAmount(in: homeCurrency) ?? .zero
                count += 1
            }
            guard count > 0 || offset == 0 else { return nil }
            return MonthlyHistoryBuilder.MonthEntry(
                monthStart: p.start,
                monthKey: p.key,
                monthOffset: offset,
                totalSpent: total,
                transactionCount: count,
                isCurrentMonth: offset == 0
            )
        }
    }

    /// Builds a day-by-day cumulative spend curve across `period` (up to `today` for the current month),
    /// along with linear budget pace, prior-month cumulative curve, and 6-month average cumulative curve.
    static func cumulativeMonthlySeries(
        transactions: [Transaction],
        period: BudgetCalculations.BudgetPeriod,
        priorPeriod: BudgetCalculations.BudgetPeriod,
        overallBudget: Decimal,
        homeCurrency: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyCumulativePoint] {
        let totalDays = max(1, calendar.range(of: .day, in: .month, for: period.start)?.count ?? 30)
        let cutoffDay = period.isCurrent ? min(totalDays, max(1, calendar.component(.day, from: now))) : totalDays

        var currentByDay: [Int: Decimal] = [:]
        var priorByDay: [Int: Decimal] = [:]

        // Prepare up to 6 prior months relative to `period.start` for average monthly pace.
        let historyPeriods: [BudgetCalculations.BudgetPeriod] = (-6 ... -1).compactMap { offset in
            guard let start = calendar.date(byAdding: .month, value: offset, to: period.start),
                  let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
            return BudgetCalculations.BudgetPeriod(
                start: start,
                end: end,
                label: "",
                key: BudgetCalculations.monthKey(from: start, calendar: calendar),
                isCurrent: false,
                paceFraction: nil,
                daysRemaining: nil
            )
        }
        var historyByMonthDay: [String: [Int: Decimal]] = [:]

        for tx in transactions where tx.isCountedInSpending {
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            if tx.occurredAt >= period.start && tx.occurredAt < period.end {
                let d = calendar.component(.day, from: tx.occurredAt)
                currentByDay[d, default: .zero] += amount
            } else if tx.occurredAt >= priorPeriod.start && tx.occurredAt < priorPeriod.end {
                let d = calendar.component(.day, from: tx.occurredAt)
                priorByDay[d, default: .zero] += amount
            }
            for hp in historyPeriods where tx.occurredAt >= hp.start && tx.occurredAt < hp.end {
                let d = calendar.component(.day, from: tx.occurredAt)
                historyByMonthDay[hp.key, default: [:]][d, default: .zero] += amount
            }
        }

        let activeHistoryKeys = historyByMonthDay.keys.sorted()
        let hasHistory = !activeHistoryKeys.isEmpty
        var historyRunning: [String: Decimal] = [:]

        let hasPrior = !priorByDay.isEmpty
        var running = Decimal.zero
        var priorRunning = Decimal.zero
        var points: [DailyCumulativePoint] = []

        for day in 1...totalDays {
            let dayDate = calendar.date(byAdding: .day, value: day - 1, to: period.start) ?? period.start
            let todaySpend = currentByDay[day] ?? .zero
            if day <= cutoffDay {
                running += todaySpend
            }
            if hasPrior {
                priorRunning += priorByDay[day] ?? .zero
            }

            let avgCumulative: Decimal? = {
                guard hasHistory else { return nil }
                var sum = Decimal.zero
                for key in activeHistoryKeys {
                    let prev = historyRunning[key] ?? .zero
                    let next = prev + (historyByMonthDay[key]?[day] ?? .zero)
                    historyRunning[key] = next
                    sum += next
                }
                var raw = sum / Decimal(activeHistoryKeys.count)
                var rounded = Decimal()
                NSDecimalRound(&rounded, &raw, 2, .plain)
                return max(.zero, rounded)
            }()

            let target: Decimal? = {
                guard overallBudget > 0 else { return nil }
                var raw = overallBudget * Decimal(day) / Decimal(totalDays)
                var rounded = Decimal()
                NSDecimalRound(&rounded, &raw, 2, .plain)
                return rounded
            }()

            points.append(DailyCumulativePoint(
                day: day,
                date: dayDate,
                cumulativeSpent: max(.zero, running),
                daySpent: day <= cutoffDay ? todaySpend : .zero,
                priorCumulative: hasPrior ? max(.zero, priorRunning) : nil,
                averageCumulative: avgCumulative,
                paceTarget: target
            ))
        }

        return points
    }

    // MARK: - Top Merchants

    struct MerchantStat: Identifiable, Codable, Sendable {
        let id: String
        let name: String
        let symbolName: String
        let totalSpent: Decimal
        let visitCount: Int
        let averageTicket: Decimal
    }

    static func topMerchants(
        transactions: [Transaction],
        period: BudgetCalculations.BudgetPeriod,
        homeCurrency: String,
        sortByVisits: Bool = false,
        limit: Int = 5
    ) -> [MerchantStat] {
        struct Acc {
            var name: String
            var symbol: String
            var total: Decimal = .zero
            var count: Int = 0
        }

        var map: [String: Acc] = [:]
        for tx in transactions where tx.isCountedInSpending && tx.direction == .purchase {
            guard tx.occurredAt >= period.start && tx.occurredAt < period.end else { continue }
            guard let amount = tx.signedSpendingAmount(in: homeCurrency), amount > 0 else { continue }
            let trimmed = tx.cleanMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = trimmed.isEmpty ? "Unknown Merchant" : trimmed
            let key = displayName.lowercased()
            var acc = map[key] ?? Acc(name: displayName, symbol: tx.category?.symbolName ?? "bag")
            acc.total += amount
            acc.count += 1
            map[key] = acc
        }

        let stats = map.map { key, acc -> MerchantStat in
            var rawAvg = acc.total / Decimal(max(1, acc.count))
            var roundedAvg = Decimal()
            NSDecimalRound(&roundedAvg, &rawAvg, 2, .plain)
            return MerchantStat(
                id: key,
                name: acc.name,
                symbolName: acc.symbol,
                totalSpent: acc.total,
                visitCount: acc.count,
                averageTicket: roundedAvg
            )
        }

        let sorted = stats.sorted { lhs, rhs in
            if sortByVisits {
                if lhs.visitCount != rhs.visitCount { return lhs.visitCount > rhs.visitCount }
                return lhs.totalSpent > rhs.totalSpent
            }
            if lhs.totalSpent != rhs.totalSpent { return lhs.totalSpent > rhs.totalSpent }
            return lhs.visitCount > rhs.visitCount
        }
        return Array(sorted.prefix(max(1, limit)))
    }

    // MARK: - Recurring & Subscription Radar

    struct RadarItem: Identifiable, Codable, Sendable {
        let id: String
        let name: String
        let symbolName: String
        let amount: Decimal
        let currencyCode: String
        let cadenceLabel: String
        let subtitle: String
        let isAutoDetected: Bool
        let priceIncrease: Decimal?
    }

    /// Combines manual active `RecurringExpense` rows with auto-detected repeating merchants
    /// over the past 180 days (monthly or weekly cadence) and flags any price hikes.
    static func recurringRadar(
        manualExpenses: [RecurringExpense],
        transactions: [Transaction],
        homeCurrency: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> (items: [RadarItem], monthlyEstimate: Decimal) {
        var items: [RadarItem] = []
        var knownNames: Set<String> = []
        var monthlyTotal = Decimal.zero
        let targetCurrency = homeCurrency.uppercased()

        for expense in manualExpenses where expense.isActive && expense.amount > 0 {
            let key = expense.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            knownNames.insert(key)

            let dueText = expense.nextDueDate.formatted(.dateTime.month(.abbreviated).day())
            items.append(RadarItem(
                id: "manual-\(expense.id.uuidString)",
                name: expense.name,
                symbolName: expense.category?.symbolName ?? "repeat",
                amount: expense.amount,
                currencyCode: expense.currencyCode,
                cadenceLabel: expense.frequency.displayName,
                subtitle: "\(expense.frequency.displayName) · Next \(dueText)",
                isAutoDetected: false,
                priceIncrease: nil
            ))

            if expense.currencyCode.uppercased() == targetCurrency {
                monthlyTotal += monthlyEquivalent(expense.amount, frequency: expense.frequency)
            }
        }

        // Auto-detect repeating charges not already tracked manually.
        let cutoff = calendar.date(byAdding: .day, value: -180, to: now) ?? now
        var grouped: [String: [Transaction]] = [:]
        for tx in transactions where tx.isCountedInSpending && tx.direction == .purchase && tx.occurredAt >= cutoff {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency), amt > 0 else { continue }
            let name = tx.cleanMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let key = name.lowercased()
            if knownNames.contains(key) { continue }
            grouped[key, default: []].append(tx)
        }

        for (key, txs) in grouped where txs.count >= 2 {
            let ordered = txs.sorted { $0.occurredAt > $1.occurredAt }
            guard let latestAmt = ordered[0].signedSpendingAmount(in: homeCurrency),
                  let prevAmt = ordered[1].signedSpendingAmount(in: homeCurrency),
                  latestAmt > 0, prevAmt > 0 else { continue }

            let gapDays = calendar.dateComponents([.day], from: ordered[1].occurredAt, to: ordered[0].occurredAt).day ?? 0
            let cadence: RecurrenceFrequency? = {
                if (25...35).contains(gapDays) { return .monthly }
                if (6...8).contains(gapDays) { return .weekly }
                if (12...16).contains(gapDays) { return .biweekly }
                return nil
            }()
            guard let detectedCadence = cadence else { continue }

            let diff = abs(latestAmt - prevAmt)
            let tolerance = max(Decimal(2), prevAmt * Decimal(string: "0.25")!)
            guard diff <= tolerance else { continue }

            let increase: Decimal? = (latestAmt - prevAmt) >= Decimal(string: "0.50")! ? (latestAmt - prevAmt) : nil
            let lastDateText = ordered[0].occurredAt.formatted(.dateTime.month(.abbreviated).day())

            items.append(RadarItem(
                id: "detected-\(key)",
                name: ordered[0].cleanMerchant,
                symbolName: ordered[0].category?.symbolName ?? "repeat",
                amount: latestAmt,
                currencyCode: homeCurrency,
                cadenceLabel: detectedCadence.displayName,
                subtitle: "\(detectedCadence.displayName) · Last \(lastDateText)",
                isAutoDetected: true,
                priceIncrease: increase
            ))

            monthlyTotal += monthlyEquivalent(latestAmt, frequency: detectedCadence)
        }

        var roundedTotal = Decimal()
        NSDecimalRound(&roundedTotal, &monthlyTotal, 0, .plain)

        let sorted = items.sorted { lhs, rhs in
            if lhs.priceIncrease != nil && rhs.priceIncrease == nil { return true }
            if lhs.priceIncrease == nil && rhs.priceIncrease != nil { return false }
            return lhs.amount > rhs.amount
        }

        return (sorted, roundedTotal)
    }

    private static func monthlyEquivalent(_ amount: Decimal, frequency: RecurrenceFrequency) -> Decimal {
        switch frequency {
        case .weekly: amount * Decimal(52) / Decimal(12)
        case .biweekly: amount * Decimal(26) / Decimal(12)
        case .monthly: amount
        case .quarterly: amount / Decimal(3)
        case .yearly: amount / Decimal(12)
        }
    }
}
