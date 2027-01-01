import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

#if canImport(FoundationModels)

// MARK: - 1. Spending Summary

nonisolated struct GetSpendingSummaryTool: Tool {
    let name = "getSpendingSummary"
    let description = "Exact spending totals (purchases, refunds, net, count, daily avg) for a period and optional category."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Period: today, this_week, this_month, last_month, this_year, a month name (e.g. november), or YYYY-MM.")
        let period: String?

        @Guide(description: "Optional category name like Dining, Groceries, Coffee & Drinks.")
        let category: String?
    }

    func call(arguments: Arguments) async throws -> String {
        let range = snapshot.resolvePeriod(arguments.period)
        let matchedCat = snapshot.matchCategoryName(arguments.category)
        let breakdown = snapshot.spendingBreakdown(in: range, categoryName: matchedCat)
        var dailyAvg: Decimal? = nil
        if range.daysElapsed > 0 && breakdown.net > 0 {
            var raw = breakdown.net / Decimal(range.daysElapsed)
            var rounded = Decimal()
            NSDecimalRound(&rounded, &raw, 2, .plain)
            dailyAvg = rounded
        }

        let title = matchedCat ?? "Total Spending"
        await collector.append(.spendingSummary(.init(
            id: UUID(),
            title: title,
            periodLabel: range.label,
            netSpent: breakdown.net,
            purchases: breakdown.purchases,
            refunds: breakdown.refunds,
            transactionCount: breakdown.count,
            dailyAverage: dailyAvg,
            currencyCode: snapshot.homeCurrency
        )))

        var extraParts: [String] = []
        if breakdown.refunds > 0 {
            extraParts.append("refunds \(BudgetCalculations.compactCurrency(breakdown.refunds, code: snapshot.homeCurrency))")
        }
        if let avg = dailyAvg {
            extraParts.append("avg \(BudgetCalculations.compactCurrency(avg, code: snapshot.homeCurrency))/day")
        }

        // Add top driver (category or merchant) and largest single purchase so the model can explain what drove the total.
        let periodTxs = snapshot.transactions.filter { tx in
            tx.isCountedInSpending && tx.occurredAt >= range.start && tx.occurredAt < range.end &&
            (matchedCat == nil || tx.categoryName.lowercased() == matchedCat!.lowercased())
        }
        if let biggest = periodTxs.filter({ $0.direction == .purchase }).max(by: { $0.absoluteAmount < $1.absoluteAmount }) {
            extraParts.append("largest: \(biggest.merchant) \(BudgetCalculations.compactCurrency(biggest.absoluteAmount, code: biggest.currencyCode)) (\(biggest.occurredAt.formatted(.dateTime.month(.abbreviated).day())))")
        }
        if matchedCat == nil {
            var byCat: [String: Decimal] = [:]
            for tx in periodTxs { byCat[tx.categoryName, default: .zero] += tx.signedAmount }
            let topCats = byCat.sorted { $0.value > $1.value }.prefix(2)
                .map { "\($0.key) \(BudgetCalculations.compactCurrency($0.value, code: snapshot.homeCurrency))" }
                .joined(separator: ", ")
            if !topCats.isEmpty { extraParts.append("top categories: \(topCats)") }
        }

        if range.isCurrentMonth, let daysLeft = range.daysRemainingInMonth {
            let totalDays = range.daysElapsed + daysLeft - 1
            extraParts.append("day \(range.daysElapsed) of \(totalDays), \(daysLeft) \(daysLeft == 1 ? "day" : "days") left incl. today")
        }
        let netText = BudgetCalculations.compactCurrency(breakdown.net, code: snapshot.homeCurrency)
        let detailsText = extraParts.isEmpty ? "" : " | " + extraParts.joined(separator: " | ")
        let txWord = breakdown.count == 1 ? "transaction" : "transactions"
        return "\(title) (\(range.label)): \(netText) net across \(breakdown.count) \(txWord)\(detailsText)."
    }
}

// MARK: - 2. Compare Periods

nonisolated struct ComparePeriodsTool: Tool {
    let name = "comparePeriods"
    let description = "Compare spending between two periods (default this_month vs last_month) and optional category."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Current period: this_month, last_month, this_week, this_year, a month name (e.g. november), or YYYY-MM.")
        let currentPeriod: String?

        @Guide(description: "Previous period to compare against (default last_month).")
        let previousPeriod: String?

        @Guide(description: "Optional category name.")
        let category: String?
    }

    func call(arguments: Arguments) async throws -> String {
        let currentRange = snapshot.resolvePeriod(arguments.currentPeriod ?? "this_month")
        let previousRange = snapshot.resolvePeriod(arguments.previousPeriod ?? "last_month")
        let matchedCat = snapshot.matchCategoryName(arguments.category)

        let cur = snapshot.spendingBreakdown(in: currentRange, categoryName: matchedCat).net
        let prev = snapshot.spendingBreakdown(in: previousRange, categoryName: matchedCat).net
        let delta = cur - prev
        let percent: Double? = prev > 0 ? NSDecimalNumber(decimal: (delta / prev) * 100).doubleValue : nil

        let title = matchedCat ?? "Spending Comparison"
        await collector.append(.comparison(.init(
            id: UUID(),
            title: title,
            currentLabel: currentRange.label,
            currentAmount: cur,
            previousLabel: previousRange.label,
            previousAmount: prev,
            delta: delta,
            percentChange: percent,
            currencyCode: snapshot.homeCurrency
        )))

        // Compute biggest category driver when comparing overall spending.
        var driverText = ""
        if matchedCat == nil {
            var diffs: [String: Decimal] = [:]
            for tx in snapshot.transactions where tx.isCountedInSpending {
                if tx.occurredAt >= currentRange.start && tx.occurredAt < currentRange.end {
                    diffs[tx.categoryName, default: .zero] += tx.signedAmount
                } else if tx.occurredAt >= previousRange.start && tx.occurredAt < previousRange.end {
                    diffs[tx.categoryName, default: .zero] -= tx.signedAmount
                }
            }
            let topDrivers = diffs.sorted { abs($0.value) > abs($1.value) }.prefix(2).compactMap { name, d -> String? in
                guard d != 0 else { return nil }
                let sign = d > 0 ? "+" : "-"
                return "\(name) \(sign)\(BudgetCalculations.compactCurrency(abs(d), code: snapshot.homeCurrency))"
            }
            if !topDrivers.isEmpty {
                driverText = " | biggest drivers: \(topDrivers.joined(separator: ", "))"
            }
        }

        let curText = BudgetCalculations.compactCurrency(cur, code: snapshot.homeCurrency)
        let prevText = BudgetCalculations.compactCurrency(prev, code: snapshot.homeCurrency)
        let absDelta = BudgetCalculations.compactCurrency(abs(delta), code: snapshot.homeCurrency)
        let dir = delta > 0 ? "up" : (delta < 0 ? "down" : "flat")
        let pctText = percent.map { String(format: " (%.0f%%)", abs($0)) } ?? ""
        return "\(title): \(currentRange.label) \(curText) vs \(previousRange.label) \(prevText) — \(dir) \(absDelta)\(pctText)\(driverText)."
    }
}

// MARK: - 3. Top Merchants

nonisolated struct TopMerchantsTool: Tool {
    let name = "topMerchants"
    let description = "Top merchants ranked by total spend or visit count."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Period: this_week, this_month, last_month, this_year, or YYYY-MM.")
        let period: String?

        @Guide(description: "Optional category name filter.")
        let category: String?

        @Guide(description: "Sort by spend or visits.")
        let sortBy: String?
    }

    func call(arguments: Arguments) async throws -> String {
        let range = snapshot.resolvePeriod(arguments.period)
        let matchedCat = snapshot.matchCategoryName(arguments.category)
        let byVisits = (arguments.sortBy ?? "").lowercased().contains("visit")

        var buckets: [String: (total: Decimal, visits: Int)] = [:]
        for tx in snapshot.transactions where tx.isCountedInSpending {
            guard tx.occurredAt >= range.start && tx.occurredAt < range.end else { continue }
            if let matchedCat, tx.categoryName.lowercased() != matchedCat.lowercased() { continue }
            var current = buckets[tx.merchant] ?? (.zero, 0)
            current.total += tx.signedAmount
            current.visits += 1
            buckets[tx.merchant] = current
        }

        let sorted = buckets.map { (name: $0.key, total: $0.value.total, visits: $0.value.visits) }
            .sorted { lhs, rhs in
                if byVisits && lhs.visits != rhs.visits {
                    return lhs.visits > rhs.visits
                }
                if lhs.total != rhs.total {
                    return lhs.total > rhs.total
                }
                return lhs.visits > rhs.visits
            }
        let top = Array(sorted.prefix(5))

        guard !top.isEmpty else {
            return "No matching spending found for \(range.label)."
        }

        await collector.append(.topMerchants(.init(
            id: UUID(),
            title: matchedCat.map { "Top \($0) Merchants" } ?? "Top Merchants",
            periodLabel: range.label,
            currencyCode: snapshot.homeCurrency,
            items: top.map { .init(id: UUID(), name: $0.name, total: $0.total, visits: $0.visits) }
        )))

        let totalAll = buckets.values.reduce(Decimal.zero) { $0 + $1.total }
        let summary = top.map { item -> String in
            let amt = BudgetCalculations.compactCurrency(item.total, code: snapshot.homeCurrency)
            var avgVisit = item.visits > 0 ? item.total / Decimal(item.visits) : .zero
            var rounded = Decimal()
            NSDecimalRound(&rounded, &avgVisit, 0, .plain)
            let share = totalAll > 0 ? Int(NSDecimalNumber(decimal: (item.total / totalAll) * 100).doubleValue.rounded()) : 0
            return "\(item.name) \(amt) (\(item.visits)x, avg \(BudgetCalculations.compactCurrency(rounded, code: snapshot.homeCurrency)), \(share)%)"
        }.joined(separator: "; ")
        return "Top merchants (\(range.label)): \(summary)."
    }
}

// MARK: - 4. Budget Status

nonisolated struct GetBudgetStatusTool: Tool {
    let name = "getBudgetStatus"
    let description = "Overall monthly budget status or a specific category's budget vs spend."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Optional category name. Leave empty for overall monthly budget.")
        let category: String?

        @Guide(description: "Optional month: this_month, last_month, or YYYY-MM.")
        let period: String?
    }

    func call(arguments: Arguments) async throws -> String {
        let range = snapshot.resolvePeriod(arguments.period ?? "this_month")
        let matchedCat = snapshot.matchCategoryName(arguments.category)

        if let matchedCat {
            let limit = snapshot.budgets.first { !$0.isOverallCap && $0.categoryName.lowercased() == matchedCat.lowercased() }?.monthlyLimit ?? .zero
            let spent = snapshot.spendingBreakdown(in: range, categoryName: matchedCat).net
            let remaining = limit > 0 ? limit - spent : .zero
            let perDay = (limit > 0 && range.isCurrentMonth) ? BudgetCalculations.estimatedPerDayLeft(flexibleLeft: remaining, daysRemaining: range.daysRemainingInMonth) : nil

            await collector.append(.budgetStatus(.init(
                id: UUID(),
                title: matchedCat,
                periodLabel: range.label,
                spent: spent,
                upcomingBills: .zero,
                limit: limit,
                remaining: remaining,
                perDayLeft: perDay,
                currencyCode: snapshot.homeCurrency,
                isOverall: false
            )))

            let sText = formatCurrency(spent, code: snapshot.homeCurrency)
            if limit <= 0 {
                return "\(matchedCat) (\(range.label)): \(sText) spent (no budget limit set)."
            }
            let lText = formatCurrency(limit, code: snapshot.homeCurrency)
            let rText = formatCurrency(abs(remaining), code: snapshot.homeCurrency)
            let zeroText = formatCurrency(.zero, code: snapshot.homeCurrency)
            let daysLeftText = range.daysRemainingInMonth.map { ", \($0) \($0 == 1 ? "day" : "days") left in \(range.label) incl. today" } ?? ""
            if remaining < 0 {
                return "\(matchedCat) (\(range.label)): OVER BUDGET. Spent \(sText) of \(lText) budget — \(rText) OVER budget (\(zeroText) remaining, \(zeroText)/day left)\(daysLeftText)."
            }
            let perDayText = perDay.map { ", \(formatCurrency($0, code: snapshot.homeCurrency))/day left" } ?? ""
            return "\(matchedCat) (\(range.label)): \(sText) of \(lText) spent, \(rText) remaining\(perDayText)\(daysLeftText)."
        }

        let cap = snapshot.budgets.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
        let spent = snapshot.spendingBreakdown(in: range).net
        let upcoming = snapshot.upcomingBillsEstimate(in: range)
        let remaining = cap > 0 ? cap - spent - upcoming : .zero
        let perDay = (cap > 0 && range.isCurrentMonth) ? BudgetCalculations.estimatedPerDayLeft(flexibleLeft: remaining, daysRemaining: range.daysRemainingInMonth) : nil

        await collector.append(.budgetStatus(.init(
            id: UUID(),
            title: "Overall Budget",
            periodLabel: range.label,
            spent: spent,
            upcomingBills: upcoming,
            limit: cap,
            remaining: remaining,
            perDayLeft: perDay,
            currencyCode: snapshot.homeCurrency,
            isOverall: true
        )))

        let sText = formatCurrency(spent, code: snapshot.homeCurrency)
        if cap <= 0 {
            return "Overall (\(range.label)): \(sText) spent (no monthly budget set)."
        }
        let lText = formatCurrency(cap, code: snapshot.homeCurrency)
        let rText = formatCurrency(abs(remaining), code: snapshot.homeCurrency)
        let zeroText = formatCurrency(.zero, code: snapshot.homeCurrency)
        let billsText = upcoming > 0 ? ", est. upcoming bills \(formatCurrency(upcoming, code: snapshot.homeCurrency))" : ""
        let daysLeftText = range.daysRemainingInMonth.map { ", \($0) \($0 == 1 ? "day" : "days") left in \(range.label) incl. today" } ?? ""
        let usedPct = cap > 0 ? NSDecimalNumber(decimal: ((spent + upcoming) / cap) * 100).doubleValue : 0
        let elapsedPct = range.isCurrentMonth
            ? (Double(range.daysElapsed) / Double(max(1, range.daysElapsed + (range.daysRemainingInMonth ?? 1) - 1))) * 100
            : 100
        let paceStatus: String = !range.isCurrentMonth ? "" : (usedPct > elapsedPct + 8 ? " | ahead of pace" : (usedPct < elapsedPct - 8 ? " | under pace" : " | on pace"))
        var catTotals: [String: Decimal] = [:]
        for tx in snapshot.transactions where tx.isCountedInSpending && tx.occurredAt >= range.start && tx.occurredAt < range.end {
            catTotals[tx.categoryName, default: .zero] += tx.signedAmount
        }
        let topCats = catTotals.sorted { $0.value > $1.value }.prefix(3)
            .map { "\($0.key) \(formatCurrency($0.value, code: snapshot.homeCurrency))" }
            .joined(separator: ", ")
        let driverText = topCats.isEmpty ? "" : " | top categories: \(topCats)"
        if remaining < 0 {
            return "Overall (\(range.label)): OVER BUDGET. Spent \(sText) of \(lText) budget\(billsText) — \(rText) OVER budget (\(zeroText) remaining, \(zeroText)/day left)\(daysLeftText) (\(Int(usedPct.rounded()))% used)\(paceStatus)\(driverText)."
        }
        let perDayText = perDay.map { ", \(formatCurrency($0, code: snapshot.homeCurrency))/day left" } ?? ""
        return "Overall (\(range.label)): \(sText) of \(lText) spent\(billsText), \(rText) remaining\(perDayText)\(daysLeftText) (\(Int(usedPct.rounded()))% used)\(paceStatus)\(driverText)."
    }
}

// MARK: - 5. Savings Goals

nonisolated struct GetSavingsGoalsTool: Tool {
    let name = "getSavingsGoals"
    let description = "Progress and remaining amounts for all savings goals."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        guard !snapshot.goals.isEmpty else {
            return "No savings goals have been created yet."
        }

        let items = snapshot.goals.map { goal in
            AssistantResultCard.SavingsGoalItemData(
                id: goal.id,
                name: goal.name,
                current: goal.currentAmount,
                target: goal.targetAmount,
                remaining: max(.zero, goal.targetAmount - goal.currentAmount),
                progressFraction: goal.progressFraction,
                targetDateLabel: goal.targetDate?.formatted(.dateTime.month(.abbreviated).year()),
                currencyCode: snapshot.homeCurrency
            )
        }
        await collector.append(.savingsGoals(items))

        let summary = items.prefix(5).map {
            let pct = Int(($0.progressFraction * 100).rounded())
            let rem = BudgetCalculations.compactCurrency($0.remaining, code: $0.currencyCode)
            let due = $0.targetDateLabel.map { ", target \($0)" } ?? ""
            return "\($0.name): \(BudgetCalculations.compactCurrency($0.current, code: $0.currencyCode))/\(BudgetCalculations.compactCurrency($0.target, code: $0.currencyCode)) (\(pct)%, \(rem) left\(due))"
        }.joined(separator: "; ")
        return "Savings goals (\(items.count)): \(summary)."
    }
}

// MARK: - 6. Recurring Bills

nonisolated struct ListRecurringBillsTool: Tool {
    let name = "listRecurringBills"
    let description = "Active recurring bills and subscriptions with upcoming due dates and monthly estimate."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        let active = snapshot.recurring.filter(\.isActive).sorted { $0.nextDueDate < $1.nextDueDate }
        guard !active.isEmpty else {
            return "No active recurring bills or subscriptions tracked yet."
        }

        let monthlyEstimate = active.reduce(Decimal.zero) { partial, item in
            guard item.currencyCode == snapshot.homeCurrency else { return partial }
            switch item.frequency {
            case .weekly: return partial + item.amount * Decimal(52) / Decimal(12)
            case .biweekly: return partial + item.amount * Decimal(26) / Decimal(12)
            case .monthly: return partial + item.amount
            case .quarterly: return partial + item.amount / Decimal(3)
            case .yearly: return partial + item.amount / Decimal(12)
            }
        }
        var roundedMonthly = monthlyEstimate
        var finalMonthly = Decimal()
        NSDecimalRound(&finalMonthly, &roundedMonthly, 2, .plain)

        let items = active.prefix(8).map { item in
            AssistantResultCard.RecurringBillItemData(
                id: item.id,
                name: item.name,
                amount: item.amount,
                frequencyLabel: item.frequency.displayName,
                nextDueLabel: item.nextDueDate.formatted(.dateTime.month(.abbreviated).day()),
                currencyCode: item.currencyCode
            )
        }
        await collector.append(.recurringBills(.init(
            id: UUID(),
            monthlyEstimate: finalMonthly,
            currencyCode: snapshot.homeCurrency,
            items: Array(items)
        )))

        let estText = BudgetCalculations.compactCurrency(finalMonthly, code: snapshot.homeCurrency)
        let annualText = BudgetCalculations.compactCurrency(finalMonthly * Decimal(12), code: snapshot.homeCurrency)
        let listText = items.prefix(5).map {
            "\($0.name) \(BudgetCalculations.compactCurrency($0.amount, code: $0.currencyCode)) (\($0.frequencyLabel), due \($0.nextDueLabel))"
        }.joined(separator: "; ")
        return "\(active.count) active recurring bills (~\(estText)/mo, ~\(annualText)/yr): \(listText)."
    }
}

// MARK: - 7. Search Transactions

nonisolated struct SearchTransactionsTool: Tool {
    let name = "searchTransactions"
    let description = "Search transactions by merchant keyword, note, category, or amount range."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Optional merchant or note keyword.")
        let query: String?

        @Guide(description: "Optional category name.")
        let category: String?

        @Guide(description: "Optional period: today, this_week, this_month, last_month, this_year, or all.")
        let period: String?

        @Guide(description: "Optional minimum amount.")
        let minAmount: Double?

        @Guide(description: "Optional maximum amount.")
        let maxAmount: Double?
    }

    func call(arguments: Arguments) async throws -> String {
        let keyword = arguments.query?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matchedCat = snapshot.matchCategoryName(arguments.category)
        let useAll = (arguments.period ?? "all").lowercased() == "all"
        let range = useAll ? nil : snapshot.resolvePeriod(arguments.period)
        let minDec = arguments.minAmount.map { Decimal(string: String(format: "%.2f", $0)) ?? .zero }
        let maxDec = arguments.maxAmount.map { Decimal(string: String(format: "%.2f", $0)) ?? .zero }

        let matches = snapshot.transactions.filter { tx in
            if let range, !(tx.occurredAt >= range.start && tx.occurredAt < range.end) { return false }
            if let matchedCat, tx.categoryName.lowercased() != matchedCat.lowercased() { return false }
            if let keyword, !keyword.isEmpty {
                let haystack = "\(tx.merchant) \(tx.rawMerchant) \(tx.note ?? "") \(tx.categoryName)".lowercased()
                if !haystack.contains(keyword) { return false }
            }
            if let minDec, tx.absoluteAmount < minDec { return false }
            if let maxDec, tx.absoluteAmount > maxDec { return false }
            return true
        }
        .sorted { $0.occurredAt > $1.occurredAt }

        guard !matches.isEmpty else {
            return "No transactions matched that search."
        }

        let total = matches.filter(\.isCountedInSpending).reduce(Decimal.zero) { $0 + $1.signedAmount }
        let top = matches.prefix(6).map { tx in
            AssistantResultCard.TransactionMatchItemData(
                id: tx.id,
                merchant: tx.merchant,
                amount: tx.absoluteAmount,
                directionRaw: tx.direction.rawValue,
                categoryName: tx.categoryName,
                dateLabel: tx.occurredAt.formatted(.dateTime.month(.abbreviated).day()),
                currencyCode: tx.currencyCode
            )
        }

        let label = arguments.query?.isEmpty == false ? "Matches for \"\(arguments.query!)\"" : (matchedCat ?? "Matching Transactions")
        await collector.append(.transactionMatches(.init(
            id: UUID(),
            title: label,
            totalMatched: total,
            totalCount: matches.count,
            currencyCode: snapshot.homeCurrency,
            items: Array(top)
        )))

        let sampleList = top.prefix(5).map {
            "\($0.merchant) \(BudgetCalculations.compactCurrency($0.amount, code: $0.currencyCode)) on \($0.dateLabel) (\($0.categoryName))"
        }.joined(separator: "; ")
        let txWord = matches.count == 1 ? "transaction" : "transactions"
        return "Found \(matches.count) \(txWord) totaling \(BudgetCalculations.compactCurrency(total, code: snapshot.homeCurrency)). Top matches: \(sampleList)."
    }
}

// MARK: - 8. Draft Manual Expense (Requires User Confirmation)

nonisolated struct DraftExpenseTool: Tool {
    let name = "draftExpense"
    let description = "Prepare a draft manual expense or refund card for the user to confirm and save."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Merchant or store name.")
        let merchant: String

        @Guide(description: "Positive numeric amount.")
        let amount: Double

        @Guide(description: "Optional category name.")
        let category: String?

        @Guide(description: "Optional direction: purchase or refund.")
        let direction: String?

        @Guide(description: "Optional days ago (0 = today, 1 = yesterday).")
        let daysAgo: Int?

        @Guide(description: "Optional short note.")
        let note: String?
    }

    func call(arguments: Arguments) async throws -> String {
        guard arguments.amount > 0 else {
            return "Could not create a draft because amount must be greater than zero."
        }
        let amountDecimal = Decimal(string: String(format: "%.2f", arguments.amount)) ?? Decimal(arguments.amount)
        let merchant = arguments.merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMerchant = merchant.isEmpty ? "Expense" : merchant
        let isRefund = (arguments.direction ?? "").lowercased().contains("refund")
        let directionRaw = isRefund ? TransactionDirection.refund.rawValue : TransactionDirection.purchase.rawValue
        let daysAgo = max(0, min(365, arguments.daysAgo ?? 0))
        let occurredAt = Calendar.current.date(byAdding: .day, value: -daysAgo, to: snapshot.now) ?? snapshot.now

        let matchedCategory = snapshot.matchCategoryName(arguments.category)
            ?? MerchantCategorizer.match(for: cleanMerchant).category

        await collector.append(.draftExpense(.init(
            id: UUID(),
            merchant: cleanMerchant,
            amount: amountDecimal,
            currencyCode: snapshot.homeCurrency,
            directionRaw: directionRaw,
            categoryName: matchedCategory,
            occurredAt: occurredAt,
            note: arguments.note,
            isSaved: false,
            isDismissed: false
        )))

        let amtText = BudgetCalculations.compactCurrency(amountDecimal, code: snapshot.homeCurrency)
        return "Prepared a draft \(isRefund ? "refund" : "expense"): \(cleanMerchant) for \(amtText) in \(matchedCategory). Ask the user to tap Save to confirm."
    }
}

#endif
