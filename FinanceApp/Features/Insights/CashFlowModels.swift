import Foundation

/// Exact `Decimal` models for the Cash-Flow Sankey breakdown and No-Spend Streaks / Milestones.
nonisolated enum InsightsFlowCalculations {
    struct CategoryFlow: Identifiable, Sendable, Equatable {
        let id: String
        let name: String
        let amount: Decimal
        let shareOfOutflows: Double
    }

    struct CashFlowBreakdown: Sendable, Equatable {
        let periodLabel: String
        let hasIncome: Bool
        let isConfiguredIncome: Bool
        let incomeTotal: Decimal
        let loggedIncome: Decimal
        let configuredIncome: Decimal
        let refunds: Decimal
        let totalOutflows: Decimal
        let fixedBills: Decimal
        let fixedCategories: [CategoryFlow]
        let flexibleTotal: Decimal
        let flexibleCategories: [CategoryFlow]
        let savingsAdded: Decimal
        let savingsGoals: [CategoryFlow]
        let surplus: Decimal
        let unallocatedSurplus: Decimal
        let deficit: Decimal

        var outflowShareOfIncome: Double {
            guard hasIncome, incomeTotal > 0 else { return 0 }
            return NSDecimalNumber(decimal: totalOutflows / incomeTotal).doubleValue
        }

        var surplusShareOfIncome: Double {
            guard hasIncome, incomeTotal > 0, surplus > 0 else { return 0 }
            return NSDecimalNumber(decimal: surplus / incomeTotal).doubleValue
        }

        static let empty = CashFlowBreakdown(
            periodLabel: "",
            hasIncome: false,
            isConfiguredIncome: false,
            incomeTotal: .zero,
            loggedIncome: .zero,
            configuredIncome: .zero,
            refunds: .zero,
            totalOutflows: .zero,
            fixedBills: .zero,
            fixedCategories: [],
            flexibleTotal: .zero,
            flexibleCategories: [],
            savingsAdded: .zero,
            savingsGoals: [],
            surplus: .zero,
            unallocatedSurplus: .zero,
            deficit: .zero
        )
    }

    struct MilestoneBadge: Identifiable, Sendable, Equatable {
        let id: String
        let title: String
        let symbolName: String
        let isHighlight: Bool
    }

    struct StreakSummary: Sendable, Equatable {
        let currentStreakDays: Int
        let bestStreakDays: Int
        let noSpendDaysCount: Int
        let elapsedDays: Int
        let milestones: [MilestoneBadge]

        static let empty = StreakSummary(
            currentStreakDays: 0,
            bestStreakDays: 0,
            noSpendDaysCount: 0,
            elapsedDays: 0,
            milestones: []
        )
    }

    /// Scales a monthly income figure to the active Insights timeframe.
    static func scaledIncome(monthlyIncome: Decimal, timeframe: InsightsCalculations.Timeframe) -> Decimal {
        guard monthlyIncome > 0 else { return .zero }
        var raw: Decimal
        switch timeframe {
        case .weekly:
            raw = monthlyIncome * Decimal(7) / Decimal(30)
        case .monthly:
            raw = monthlyIncome
        case .quarterly:
            raw = monthlyIncome * Decimal(3)
        case .yearly:
            raw = monthlyIncome * Decimal(12)
        }
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 2, .plain)
        return max(.zero, rounded)
    }

    static func cashFlow(
        transactions: [Transaction],
        recurringExpenses: [RecurringExpense],
        contributions: [SavingsContribution],
        monthlyIncome: Decimal,
        period: BudgetCalculations.BudgetPeriod,
        timeframe: InsightsCalculations.Timeframe,
        homeCurrency: String
    ) -> CashFlowBreakdown {
        let recurringNames = Trip.normalizedRecurringNames(from: recurringExpenses)
        let configuredIncome = scaledIncome(monthlyIncome: monthlyIncome, timeframe: timeframe)

        var loggedIncome = Decimal.zero
        var refunds = Decimal.zero
        var purchases = Decimal.zero
        var fixedBills = Decimal.zero
        var fixedByCategory: [String: Decimal] = [:]
        var flexibleByCategory: [String: Decimal] = [:]

        for tx in transactions {
            guard tx.verificationState != .mergedArchive,
                  tx.verificationState != .discarded,
                  tx.occurredAt >= period.start,
                  tx.occurredAt < period.end else { continue }

            if tx.direction == .income {
                loggedIncome += tx.amountInCurrency(homeCurrency) ?? .zero
                continue
            }

            guard tx.isCountedInSpending, let signedAmt = tx.signedSpendingAmount(in: homeCurrency) else {
                continue
            }

            if tx.direction == .refund {
                refunds += abs(signedAmt)
            } else {
                purchases += max(.zero, signedAmt)
            }

            for alloc in tx.categoryAllocations(in: homeCurrency) {
                let isFixed = Trip.isExcludedNonTripItem(
                    categoryName: alloc.categoryName,
                    merchantName: tx.cleanMerchant,
                    rawMerchant: tx.rawMerchant,
                    note: tx.note,
                    recurringNames: recurringNames
                )
                if isFixed {
                    fixedBills += alloc.amount
                    fixedByCategory[alloc.categoryName, default: .zero] += alloc.amount
                } else {
                    flexibleByCategory[alloc.categoryName, default: .zero] += alloc.amount
                }
            }
        }

        let clampedFixed = max(.zero, fixedBills)
        let totalOutflows = max(.zero, purchases - refunds)
        let flexibleTotal = max(.zero, totalOutflows - clampedFixed)

        func bucketFlows(
            from map: [String: Decimal],
            denominator: Decimal,
            limit: Int,
            otherID: String,
            otherName: String
        ) -> [CategoryFlow] {
            let positive = map.filter { $0.value > 0 }.sorted { $0.value > $1.value }
            var result: [CategoryFlow] = []
            for item in positive.prefix(limit) {
                let share = denominator > 0 ? NSDecimalNumber(decimal: item.value / denominator).doubleValue : 0
                result.append(CategoryFlow(id: "\(otherID)-\(item.key.lowercased())", name: item.key, amount: item.value, shareOfOutflows: share))
            }
            if positive.count > limit {
                let tailSum = positive.dropFirst(limit).reduce(Decimal.zero) { $0 + $1.value }
                if tailSum > 0 {
                    let share = denominator > 0 ? NSDecimalNumber(decimal: tailSum / denominator).doubleValue : 0
                    result.append(CategoryFlow(id: otherID, name: otherName, amount: tailSum, shareOfOutflows: share))
                }
            }
            return result
        }

        let fixedFlows = bucketFlows(
            from: fixedByCategory,
            denominator: totalOutflows,
            limit: 2,
            otherID: "other-fixed",
            otherName: "Other bills"
        )
        let flexFlows = bucketFlows(
            from: flexibleByCategory,
            denominator: totalOutflows,
            limit: 3,
            otherID: "other-flex",
            otherName: "Other"
        )

        var savingsAdded = Decimal.zero
        var savingsByGoal: [String: Decimal] = [:]
        for entry in contributions {
            guard entry.date >= period.start,
                  entry.date < period.end,
                  entry.amount > 0 else { continue }
            savingsAdded += entry.amount
            let rawName = entry.goal?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let goalName = rawName.isEmpty ? "Savings goal" : rawName
            savingsByGoal[goalName, default: .zero] += entry.amount
        }

        let incomeTotal = max(configuredIncome, loggedIncome)
        let hasIncome = incomeTotal > 0
        let surplus = hasIncome ? max(.zero, incomeTotal - totalOutflows) : .zero
        let deficit = hasIncome ? max(.zero, totalOutflows - incomeTotal) : .zero
        let unallocatedSurplus = max(.zero, surplus - savingsAdded)
        let goalFlows = bucketFlows(
            from: savingsByGoal,
            denominator: max(surplus, savingsAdded),
            limit: 2,
            otherID: "other-goals",
            otherName: "Other goals"
        )

        return CashFlowBreakdown(
            periodLabel: period.label,
            hasIncome: hasIncome,
            isConfiguredIncome: configuredIncome > 0 && configuredIncome >= loggedIncome,
            incomeTotal: incomeTotal,
            loggedIncome: loggedIncome,
            configuredIncome: configuredIncome,
            refunds: refunds,
            totalOutflows: totalOutflows,
            fixedBills: clampedFixed,
            fixedCategories: fixedFlows,
            flexibleTotal: flexibleTotal,
            flexibleCategories: flexFlows,
            savingsAdded: savingsAdded,
            savingsGoals: goalFlows,
            surplus: surplus,
            unallocatedSurplus: unallocatedSurplus,
            deficit: deficit
        )
    }

    static func streakSummary(
        transactions: [Transaction],
        recurringExpenses: [RecurringExpense],
        period: BudgetCalculations.BudgetPeriod,
        overallBudget: Decimal,
        totalSpent: Decimal,
        savingsAdded: Decimal,
        openReviewCount: Int,
        homeCurrency: String,
        now: Date = Date()
    ) -> StreakSummary {
        let cal = Calendar.current
        let recurringNames = Trip.normalizedRecurringNames(from: recurringExpenses)
        let todayStart = cal.startOfDay(for: now)
        let periodStartDay = cal.startOfDay(for: period.start)
        let periodEndInclusive = cal.date(byAdding: .day, value: -1, to: period.end) ?? todayStart
        let endDay = min(todayStart, cal.startOfDay(for: periodEndInclusive))

        guard endDay >= periodStartDay else { return .empty }

        let totalDays = max(1, (cal.dateComponents([.day], from: periodStartDay, to: endDay).day ?? 0) + 1)
        var discretionaryDays: Set<Date> = []

        for tx in transactions {
            guard tx.isCountedInSpending,
                  tx.direction == .purchase,
                  tx.occurredAt >= period.start,
                  tx.occurredAt < period.end else { continue }
            guard (tx.signedSpendingAmount(in: homeCurrency) ?? .zero) > 0 else { continue }
            let isFixed = Trip.isExcludedNonTripItem(
                categoryName: tx.category?.name,
                merchantName: tx.cleanMerchant,
                rawMerchant: tx.rawMerchant,
                note: tx.note,
                recurringNames: recurringNames
            )
            if !isFixed {
                discretionaryDays.insert(cal.startOfDay(for: tx.occurredAt))
            }
        }

        var noSpendCount = 0
        var bestStreak = 0
        var runningStreak = 0

        for offset in 0..<totalDays {
            guard let day = cal.date(byAdding: .day, value: offset, to: periodStartDay) else { continue }
            if !discretionaryDays.contains(day) {
                noSpendCount += 1
                runningStreak += 1
                if runningStreak > bestStreak { bestStreak = runningStreak }
            } else {
                runningStreak = 0
            }
        }

        // Current streak ends at `endDay` (today for current period, or final day of past period).
        let currentStreak = runningStreak

        var badges: [MilestoneBadge] = []
        if bestStreak >= 7 {
            badges.append(MilestoneBadge(id: "streak-7", title: "7-day streak", symbolName: "flame.fill", isHighlight: true))
        } else if bestStreak >= 3 {
            badges.append(MilestoneBadge(id: "streak-3", title: "\(bestStreak)-day streak", symbolName: "flame", isHighlight: true))
        }
        if overallBudget > 0 {
            let expectedFrac = period.paceFraction ?? 1.0
            let actualFrac = BudgetCalculations.rawFraction(totalSpent, of: overallBudget)
            if actualFrac <= expectedFrac {
                badges.append(MilestoneBadge(id: "under-pace", title: "Under pace", symbolName: "checkmark.seal.fill", isHighlight: true))
            }
        }
        if savingsAdded > 0 {
            badges.append(MilestoneBadge(id: "saved", title: "Saved this period", symbolName: "target", isHighlight: false))
        }
        if openReviewCount == 0 {
            badges.append(MilestoneBadge(id: "inbox-clear", title: "Review clear", symbolName: "tray.fill", isHighlight: false))
        }

        return StreakSummary(
            currentStreakDays: currentStreak,
            bestStreakDays: bestStreak,
            noSpendDaysCount: noSpendCount,
            elapsedDays: totalDays,
            milestones: badges
        )
    }
}
