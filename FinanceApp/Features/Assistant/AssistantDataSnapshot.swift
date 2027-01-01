import Foundation

/// Thread-safe collector that gathers exact-math result cards emitted by Swift `Tool` calls
/// during a single Assistant turn.
actor AssistantCardCollector {
    private var cards: [AssistantResultCard] = []

    func append(_ card: AssistantResultCard) {
        cards.append(card)
    }

    func drain() -> [AssistantResultCard] {
        let output = cards
        cards.removeAll()
        return output
    }
}

/// Immutable, `Sendable` snapshot of live SwiftData records built on `@MainActor` right before
/// an Assistant turn. Guarantees thread safety and exact `Decimal` math inside `nonisolated` tools.
nonisolated struct AssistantDataSnapshot: Sendable {
    struct TransactionItem: Sendable {
        let id: UUID
        let merchant: String
        let rawMerchant: String
        let signedAmount: Decimal
        let absoluteAmount: Decimal
        let direction: TransactionDirection
        let categoryID: UUID?
        let categoryName: String
        let occurredAt: Date
        let currencyCode: String
        let note: String?
        let isCountedInSpending: Bool
    }

    struct BudgetItem: Sendable {
        let categoryID: UUID?
        let categoryName: String
        let isOverallCap: Bool
        let monthlyLimit: Decimal
    }

    struct GoalItem: Sendable {
        let id: UUID
        let name: String
        let currentAmount: Decimal
        let targetAmount: Decimal
        let targetDate: Date?
        let surplusSharePercent: Int
        let progressFraction: Double
    }

    struct RecurringItem: Sendable {
        let id: UUID
        let name: String
        let amount: Decimal
        let currencyCode: String
        let frequency: RecurrenceFrequency
        let nextDueDate: Date
        let categoryName: String?
        let isActive: Bool
    }

    struct CategoryItem: Sendable {
        let id: UUID
        let name: String
    }

    struct TripItem: Sendable {
        let id: UUID
        let name: String
        let dateRangeLabel: String
        let statusLabel: String
        let startDate: Date
        let endDateExclusive: Date
        let dayCount: Int
        let budgetAmount: Decimal
        let isActive: Bool
        let daysRemaining: Int?
    }

    let homeCurrency: String
    let now: Date
    let transactions: [TransactionItem]
    let budgets: [BudgetItem]
    let goals: [GoalItem]
    let recurring: [RecurringItem]
    let categories: [CategoryItem]
    let trips: [TripItem]
    let activeTripSummary: String?
    let openReviewCount: Int

    @MainActor
    static func build(
        transactions: [Transaction],
        budgetRules: [BudgetRule],
        savingsGoals: [SavingsGoal],
        recurringExpenses: [RecurringExpense],
        categories: [Category],
        homeCurrency: String,
        trips: [Trip] = [],
        openReviewCount: Int = 0,
        now: Date = Date()
    ) -> AssistantDataSnapshot {
        let txItems = transactions.compactMap { tx -> TransactionItem? in
            guard tx.verificationState != .mergedArchive && tx.verificationState != .discarded else {
                return nil
            }
            let signed = tx.signedSpendingAmount(in: homeCurrency) ?? tx.signedSpendingAmount
            let converted = tx.amountInCurrency(homeCurrency)
            let absAmt = converted ?? tx.amount
            let currency = converted != nil ? homeCurrency.uppercased() : tx.currencyCode.uppercased()
            return TransactionItem(
                id: tx.id,
                merchant: tx.cleanMerchant,
                rawMerchant: tx.rawMerchant,
                signedAmount: signed,
                absoluteAmount: absAmt,
                direction: tx.direction,
                categoryID: tx.category?.id,
                categoryName: tx.category?.name ?? "Other",
                occurredAt: tx.occurredAt,
                currencyCode: currency,
                note: tx.note,
                isCountedInSpending: tx.isCountedInSpending && tx.signedSpendingAmount(in: homeCurrency) != nil
            )
        }

        let budgetItems = budgetRules.map { rule in
            BudgetItem(
                categoryID: rule.category?.id,
                categoryName: rule.isOverallCap ? "Overall" : (rule.category?.name ?? "Other"),
                isOverallCap: rule.isOverallCap,
                monthlyLimit: rule.monthlyLimit
            )
        }

        let goalItems = savingsGoals.map { goal in
            GoalItem(
                id: goal.id,
                name: goal.name,
                currentAmount: goal.currentAmount,
                targetAmount: goal.targetAmount,
                targetDate: goal.targetDate,
                surplusSharePercent: goal.surplusSharePercent,
                progressFraction: goal.progressFraction
            )
        }

        let recurringItems = recurringExpenses.map { rec in
            RecurringItem(
                id: rec.id,
                name: rec.name,
                amount: rec.amount,
                currencyCode: rec.currencyCode.uppercased(),
                frequency: rec.frequency,
                nextDueDate: rec.nextDueDate,
                categoryName: rec.category?.name,
                isActive: rec.isActive
            )
        }

        let categoryItems = categories.map { CategoryItem(id: $0.id, name: $0.name) }

        let cal = Calendar.current
        let tripItems = trips.map { trip -> TripItem in
            let active = trip.isActive(on: now)
            let daysLeft: Int? = active
                ? max(1, cal.dateComponents([.day], from: cal.startOfDay(for: now), to: trip.rangeEndExclusive).day ?? 1)
                : nil
            return TripItem(
                id: trip.id,
                name: trip.name,
                dateRangeLabel: trip.dateRangeLabel,
                statusLabel: trip.statusLabel(on: now),
                startDate: trip.rangeStart,
                endDateExclusive: trip.rangeEndExclusive,
                dayCount: trip.dayCount,
                budgetAmount: trip.budgetAmount,
                isActive: active,
                daysRemaining: daysLeft
            )
        }

        let activeRecurringNames = Trip.normalizedRecurringNames(from: recurringExpenses)
        let activeTripSummary: String? = trips.first(where: { $0.isActive(on: now) }).map { trip in
            let spent = txItems
                .filter {
                    $0.isCountedInSpending
                        && trip.contains($0.occurredAt)
                        && !Trip.isExcludedNonTripItem(
                            categoryName: $0.categoryName,
                            merchantName: $0.merchant,
                            recurringNames: activeRecurringNames
                        )
                }
                .reduce(Decimal.zero) { $0 + $1.signedAmount }
            if trip.budgetAmount > 0 {
                let left = trip.budgetAmount - spent
                return "\(trip.name) (\(trip.dateRangeLabel)): \(BudgetCalculations.compactCurrency(spent, code: homeCurrency)) / \(BudgetCalculations.compactCurrency(trip.budgetAmount, code: homeCurrency)) (\(BudgetCalculations.compactCurrency(abs(left), code: homeCurrency)) \(left < 0 ? "over" : "left"))"
            }
            return "\(trip.name) (\(trip.dateRangeLabel)): \(BudgetCalculations.compactCurrency(spent, code: homeCurrency)) spent"
        }

        return AssistantDataSnapshot(
            homeCurrency: homeCurrency.uppercased(),
            now: now,
            transactions: txItems,
            budgets: budgetItems,
            goals: goalItems,
            recurring: recurringItems,
            categories: categoryItems,
            trips: tripItems,
            activeTripSummary: activeTripSummary,
            openReviewCount: openReviewCount
        )
    }

    // MARK: - Period Resolution

    struct DateRange: Sendable {
        let start: Date
        let end: Date
        let label: String
        let isCurrentMonth: Bool
        let daysElapsed: Int
        let daysRemainingInMonth: Int?
    }

    func resolvePeriod(_ raw: String?) -> DateRange {
        let cal = Calendar.current
        let key = (raw ?? "this_month")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")

        if key == "last_month" || key == "previous_month" {
            let p = BudgetCalculations.currentCalendarPeriod(monthOffset: -1, now: now, calendar: cal)
            let days = cal.range(of: .day, in: .month, for: p.start)?.count ?? 30
            return DateRange(start: p.start, end: p.end, label: p.label, isCurrentMonth: false, daysElapsed: days, daysRemainingInMonth: nil)
        }

        if key == "this_week" || key == "week" {
            var weekCal = cal
            weekCal.firstWeekday = 2 // Monday
            let start = weekCal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
            let end = weekCal.date(byAdding: .day, value: 7, to: start) ?? now
            let elapsed = max(1, (weekCal.dateComponents([.day], from: start, to: now).day ?? 0) + 1)
            return DateRange(start: start, end: end, label: "This Week", isCurrentMonth: false, daysElapsed: elapsed, daysRemainingInMonth: nil)
        }

        if key == "this_year" || key == "year" || key == "ytd" {
            let year = cal.component(.year, from: now)
            let start = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
            let end = cal.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? now
            let elapsed = max(1, (cal.dateComponents([.day], from: start, to: now).day ?? 0) + 1)
            return DateRange(start: start, end: end, label: "\(year) YTD", isCurrentMonth: false, daysElapsed: elapsed, daysRemainingInMonth: nil)
        }

        if key == "today" {
            let start = cal.startOfDay(for: now)
            let end = cal.date(byAdding: .day, value: 1, to: start) ?? now
            return DateRange(start: start, end: end, label: "Today", isCurrentMonth: false, daysElapsed: 1, daysRemainingInMonth: nil)
        }

        // Support YYYY-MM explicit month keys
        if key.count == 7, key.contains("-") {
            let parts = key.split(separator: "-")
            if parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]), (1...12).contains(month),
               let start = cal.date(from: DateComponents(year: year, month: month, day: 1)),
               let end = cal.date(byAdding: .month, value: 1, to: start) {
                let isCurrent = cal.isDate(start, equalTo: now, toGranularity: .month)
                let label = start.formatted(.dateTime.month(.wide).year())
                let days = isCurrent
                    ? max(1, cal.component(.day, from: now))
                    : (cal.range(of: .day, in: .month, for: start)?.count ?? 30)
                let daysLeft = isCurrent ? cal.range(of: .day, in: .month, for: start).map { max(1, $0.count - days + 1) } : nil
                return DateRange(start: start, end: end, label: label, isCurrentMonth: isCurrent, daysElapsed: days, daysRemainingInMonth: daysLeft)
            }
        }

        // Support full or abbreviated month names (e.g., "november", "nov", "december_2026", "last_november").
        let monthLookup: [(tokens: [String], month: Int)] = [
            (["january", "jan"], 1), (["february", "feb"], 2), (["march", "mar"], 3),
            (["april", "apr"], 4), (["may"], 5), (["june", "jun"], 6),
            (["july", "jul"], 7), (["august", "aug"], 8), (["september", "sept", "sep"], 9),
            (["october", "oct"], 10), (["november", "nov"], 11), (["december", "dec"], 12)
        ]
        let keyParts = key.split(separator: "_").map(String.init)
        if let matched = monthLookup.first(where: { entry in
            entry.tokens.contains(where: { token in keyParts.contains(token) || key == token })
        }) {
            let currentYear = cal.component(.year, from: now)
            let currentMonth = cal.component(.month, from: now)
            let explicitYear = keyParts.compactMap { Int($0) }.first(where: { (2000...2100).contains($0) })
            let targetYear: Int
            if let explicitYear {
                targetYear = explicitYear
            } else if matched.month > currentMonth {
                targetYear = currentYear - 1
            } else {
                targetYear = currentYear
            }
            if let start = cal.date(from: DateComponents(year: targetYear, month: matched.month, day: 1)),
               let end = cal.date(byAdding: .month, value: 1, to: start) {
                let isCurrent = cal.isDate(start, equalTo: now, toGranularity: .month)
                let label = start.formatted(.dateTime.month(.wide).year())
                let days = isCurrent
                    ? max(1, cal.component(.day, from: now))
                    : (cal.range(of: .day, in: .month, for: start)?.count ?? 30)
                let daysLeft = isCurrent ? cal.range(of: .day, in: .month, for: start).map { max(1, $0.count - days + 1) } : nil
                return DateRange(start: start, end: end, label: label, isCurrentMonth: isCurrent, daysElapsed: days, daysRemainingInMonth: daysLeft)
            }
        }

        let p = BudgetCalculations.currentCalendarPeriod(monthOffset: 0, now: now, calendar: cal)
        let day = max(1, cal.component(.day, from: now))
        return DateRange(start: p.start, end: p.end, label: p.label, isCurrentMonth: true, daysElapsed: day, daysRemainingInMonth: p.daysRemaining)
    }

    func matchCategoryName(_ query: String?) -> String? {
        guard let raw = query?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let lower = raw.lowercased()
        if let exact = categories.first(where: { $0.name.lowercased() == lower }) {
            return exact.name
        }
        if let contains = categories.first(where: { $0.name.lowercased().contains(lower) || lower.contains($0.name.lowercased()) }) {
            return contains.name
        }
        return nil
    }

    func upcomingBillsEstimate(in range: DateRange) -> Decimal {
        guard range.isCurrentMonth else { return .zero }
        let billsBudget = budgets.first { !$0.isOverallCap && $0.categoryName == "Bills & Utilities" }?.monthlyLimit ?? .zero
        let billsSpent = transactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending, tx.occurredAt >= range.start && tx.occurredAt < range.end,
                  tx.categoryName == "Bills & Utilities" else { return partial }
            return partial + tx.signedAmount
        }
        var billsUpcoming = Decimal.zero
        var otherUpcoming = Decimal.zero
        let cal = Calendar.current
        for rec in recurring where rec.isActive && rec.amount > 0 && rec.currencyCode == homeCurrency {
            var due = rec.nextDueDate
            var count = 0
            while due < range.end && count < 12 {
                if due >= range.start && due > now {
                    if rec.categoryName == "Bills & Utilities" {
                        billsUpcoming += rec.amount
                    } else {
                        otherUpcoming += rec.amount
                    }
                }
                let next = rec.frequency.nextDate(after: due, calendar: cal)
                if next <= due { break }
                due = next
                count += 1
            }
        }
        return BudgetCalculations.remainingBillsReserve(
            billsSpent: billsSpent,
            billsBudget: billsBudget,
            upcomingRecurringBills: billsUpcoming,
            upcomingOtherRecurring: otherUpcoming
        )
    }

    func spendingBreakdown(in range: DateRange, categoryName: String? = nil) -> (net: Decimal, purchases: Decimal, refunds: Decimal, count: Int) {
        var purchases = Decimal.zero
        var refunds = Decimal.zero
        var count = 0
        for tx in transactions where tx.isCountedInSpending {
            guard tx.occurredAt >= range.start && tx.occurredAt < range.end else { continue }
            if let categoryName, tx.categoryName.lowercased() != categoryName.lowercased() { continue }
            if tx.direction == .purchase {
                purchases += tx.absoluteAmount
            } else if tx.direction == .refund {
                refunds += tx.absoluteAmount
            }
            count += 1
        }
        return (purchases - refunds, purchases, refunds, count)
    }

    /// Exact, pre-computed calendar facts so the small on-device model never has to do date math.
    func dateContextLine() -> String {
        let cal = Calendar.current
        let fullToday = now.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
        let monthRange = resolvePeriod("this_month")
        let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let dayOfMonth = cal.component(.day, from: now)
        let daysLeftInclToday = monthRange.daysRemainingInMonth ?? max(1, daysInMonth - dayOfMonth + 1)
        let daysAfterToday = max(0, daysLeftInclToday - 1)
        let lastDayOfMonth = cal.date(byAdding: .day, value: -1, to: monthRange.end) ?? now
        let monthEndText = lastDayOfMonth.formatted(.dateTime.month(.abbreviated).day().year())

        var weekCal = cal
        weekCal.firstWeekday = 2 // Monday
        let weekInterval = weekCal.dateInterval(of: .weekOfYear, for: now)
        let weekEndInclusive = weekInterval.flatMap { weekCal.date(byAdding: .day, value: -1, to: $0.end) } ?? now
        let weekDaysLeft = max(1, (weekCal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: weekEndInclusive)).day ?? 0) + 1)

        let leftWord = daysLeftInclToday == 1 ? "day" : "days"
        let afterWord = daysAfterToday == 1 ? "day" : "days"
        let weekWord = weekDaysLeft == 1 ? "day" : "days"
        return "Today is \(fullToday) (day \(dayOfMonth) of \(daysInMonth) in \(monthRange.label)). Exactly \(daysLeftInclToday) \(leftWord) left in \(monthRange.label) including today (\(daysAfterToday) full \(afterWord) after today; month ends \(monthEndText)). \(weekDaysLeft) \(weekWord) left in this week (Mon–Sun, incl. today)."
    }

    /// Concise live context digest injected into the Assistant's system instructions
    /// so the small on-device model starts grounded in the user's real state before tool calls.
    func compactContextSummary() -> String {
        let monthRange = resolvePeriod("this_month")
        let monthTotals = spendingBreakdown(in: monthRange)
        let cap = budgets.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
        let upcoming = upcomingBillsEstimate(in: monthRange)

        var catTotals: [String: Decimal] = [:]
        for tx in transactions where tx.isCountedInSpending && tx.occurredAt >= monthRange.start && tx.occurredAt < monthRange.end {
            catTotals[tx.categoryName, default: .zero] += tx.signedAmount
        }
        let topCats = catTotals
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map { "\($0.key): \(BudgetCalculations.compactCurrency($0.value, code: homeCurrency))" }
            .joined(separator: ", ")

        let recentMerchants = transactions
            .prefix(6)
            .map { $0.merchant }
            .reduce(into: [String]()) { arr, name in
                if !arr.contains(name) { arr.append(name) }
            }
            .joined(separator: ", ")

        let daysLeft = monthRange.daysRemainingInMonth
        let budgetLine: String
        if cap > 0 {
            let left = cap - monthTotals.net - upcoming
            let daysText = daysLeft.map { " (\($0) \($0 == 1 ? "day" : "days") left incl. today)" } ?? ""
            let spentText = formatCurrency(monthTotals.net, code: homeCurrency)
            let capText = formatCurrency(cap, code: homeCurrency)
            let billsText = upcoming > 0 ? ", est bills \(formatCurrency(upcoming, code: homeCurrency))" : ""
            if left < 0 {
                let overText = formatCurrency(-left, code: homeCurrency)
                let zeroText = formatCurrency(.zero, code: homeCurrency)
                budgetLine = "OVER BUDGET: \(spentText) spent of \(capText) budget\(billsText) — \(overText) OVER budget (\(zeroText) remaining, \(zeroText)/day left)\(daysText)"
            } else {
                let perDay = BudgetCalculations.estimatedPerDayLeft(flexibleLeft: left, daysRemaining: daysLeft)
                let perDayText = perDay.map { ", \(formatCurrency($0, code: homeCurrency))/day remaining" } ?? ""
                budgetLine = "\(spentText) spent of \(capText) budget\(billsText), \(formatCurrency(left, code: homeCurrency)) remaining\(perDayText)\(daysText)"
            }
        } else {
            budgetLine = "\(formatCurrency(monthTotals.net, code: homeCurrency)) spent (no overall cap set)"
        }

        let activeBills = recurring.filter(\.isActive).count
        var lines = [
            "This month (\(monthRange.label)): \(budgetLine), \(monthTotals.count) txs.",
            "Tracked total: \(transactions.count) transactions, \(goals.count) savings goals, \(activeBills) active recurring bills."
        ]
        if !topCats.isEmpty { lines.append("Top categories: \(topCats).") }
        if !recentMerchants.isEmpty { lines.append("Recent merchants: \(recentMerchants).") }
        if let activeTripSummary { lines.append("Active trip: \(activeTripSummary).") }
        if openReviewCount > 0 { lines.append("Needs review queue: \(openReviewCount) item(s).") }
        return lines.joined(separator: "\n")
    }
}
