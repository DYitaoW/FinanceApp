import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

#if canImport(FoundationModels)

// MARK: - 9. Trip Summary

nonisolated struct GetTripSummaryTool: Tool {
    let name = "getTripSummary"
    let description = "Spending, budget, remaining, and daily pace for the active or named trip."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Optional trip name. Leave empty for active or latest trip.")
        let tripName: String?
    }

    func call(arguments: Arguments) async throws -> String {
        guard !snapshot.trips.isEmpty else {
            return "No trips have been created yet."
        }

        let target: AssistantDataSnapshot.TripItem?
        if let query = arguments.tripName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !query.isEmpty {
            target = snapshot.trips.first { $0.name.lowercased().contains(query) }
        } else {
            target = snapshot.trips.first(where: \.isActive) ?? snapshot.trips.first
        }

        guard let trip = target else {
            return "No matching trip found."
        }

        let recurringNames = Set(
            snapshot.recurring
                .filter(\.isActive)
                .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { $0.count >= 3 }
        )
        let tripTxs = snapshot.transactions.filter {
            $0.isCountedInSpending
                && $0.occurredAt >= trip.startDate
                && $0.occurredAt < trip.endDateExclusive
                && !Trip.isExcludedNonTripItem(
                    categoryName: $0.categoryName,
                    merchantName: $0.merchant,
                    recurringNames: recurringNames
                )
        }
        let spent = tripTxs.reduce(Decimal.zero) { $0 + $1.signedAmount }
        let remaining = trip.budgetAmount > 0 ? trip.budgetAmount - spent : .zero
        let perDay = (trip.budgetAmount > 0 && trip.isActive)
            ? BudgetCalculations.estimatedPerDayLeft(flexibleLeft: remaining, daysRemaining: trip.daysRemaining)
            : nil

        await collector.append(.tripSummary(.init(
            id: UUID(),
            name: trip.name,
            dateRangeLabel: trip.dateRangeLabel,
            statusLabel: trip.statusLabel,
            spent: spent,
            budget: trip.budgetAmount,
            remaining: remaining,
            perDayLeft: perDay,
            transactionCount: tripTxs.count,
            currencyCode: snapshot.homeCurrency
        )))

        var byCat: [String: Decimal] = [:]
        for tx in tripTxs { byCat[tx.categoryName, default: .zero] += tx.signedAmount }
        let topCats = byCat.sorted { $0.value > $1.value }.prefix(2)
            .map { "\($0.key) \(BudgetCalculations.compactCurrency($0.value, code: snapshot.homeCurrency))" }
            .joined(separator: ", ")
        let catNote = topCats.isEmpty ? "" : " | top: \(topCats)"
        let spentText = formatCurrency(spent, code: snapshot.homeCurrency)
        if trip.budgetAmount > 0 {
            let budgetText = formatCurrency(trip.budgetAmount, code: snapshot.homeCurrency)
            let leftText = formatCurrency(abs(remaining), code: snapshot.homeCurrency)
            let daysText = trip.daysRemaining.map { ", \($0) days left" } ?? ""
            if remaining < 0 {
                let zeroText = formatCurrency(.zero, code: snapshot.homeCurrency)
                return "\(trip.name) (\(trip.dateRangeLabel), \(trip.statusLabel)): OVER BUDGET. Spent \(spentText) of \(budgetText) — \(leftText) OVER budget (\(zeroText) remaining)\(daysText) across \(tripTxs.count) purchases\(catNote)."
            }
            let perDayText = perDay.map { ", \(formatCurrency($0, code: snapshot.homeCurrency))/day left" } ?? ""
            return "\(trip.name) (\(trip.dateRangeLabel), \(trip.statusLabel)): \(spentText) of \(budgetText) spent, \(leftText) remaining\(perDayText)\(daysText) across \(tripTxs.count) purchases\(catNote)."
        }
        return "\(trip.name) (\(trip.dateRangeLabel), \(trip.statusLabel)): \(spentText) spent across \(tripTxs.count) purchases\(catNote)."
    }
}

// MARK: - 10. Unusual Charges / Spike Detector

nonisolated struct FindUnusualChargesTool: Tool {
    let name = "findUnusualCharges"
    let description = "Find purchases significantly above the user's typical median for that category."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Period: this_month, last_month, or this_year.")
        let period: String?
    }

    func call(arguments: Arguments) async throws -> String {
        let range = snapshot.resolvePeriod(arguments.period ?? "this_month")
        let allPurchases = snapshot.transactions.filter { $0.isCountedInSpending && $0.direction == .purchase && $0.absoluteAmount > 0 }

        var byCategory: [String: [Decimal]] = [:]
        for tx in allPurchases {
            byCategory[tx.categoryName, default: []].append(tx.absoluteAmount)
        }

        var medians: [String: Decimal] = [:]
        for (cat, values) in byCategory where values.count >= 3 {
            let sorted = values.sorted()
            medians[cat] = sorted[sorted.count / 2]
        }

        var spikes: [(tx: AssistantDataSnapshot.TransactionItem, median: Decimal)] = []
        for tx in allPurchases where tx.occurredAt >= range.start && tx.occurredAt < range.end {
            guard let median = medians[tx.categoryName], median > 0 else { continue }
            if tx.absoluteAmount >= median * Decimal(2) && (tx.absoluteAmount - median) >= Decimal(15) {
                spikes.append((tx, median))
            }
        }
        spikes.sort { $0.tx.absoluteAmount > $1.tx.absoluteAmount }
        let top = Array(spikes.prefix(5))

        guard !top.isEmpty else {
            return "No unusually high charges detected for \(range.label)."
        }

        await collector.append(.unusualCharges(.init(
            id: UUID(),
            periodLabel: range.label,
            items: top.map { entry in
                .init(
                    id: entry.tx.id,
                    merchant: entry.tx.merchant,
                    categoryName: entry.tx.categoryName,
                    amount: entry.tx.absoluteAmount,
                    medianAmount: entry.median,
                    dateLabel: entry.tx.occurredAt.formatted(.dateTime.month(.abbreviated).day()),
                    currencyCode: entry.tx.currencyCode
                )
            }
        )))

        let details = top.prefix(4).map { entry -> String in
            let amt = BudgetCalculations.compactCurrency(entry.tx.absoluteAmount, code: entry.tx.currencyCode)
            let med = BudgetCalculations.compactCurrency(entry.median, code: entry.tx.currencyCode)
            let diff = BudgetCalculations.compactCurrency(entry.tx.absoluteAmount - entry.median, code: entry.tx.currencyCode)
            let ratio = NSDecimalNumber(decimal: entry.tx.absoluteAmount / entry.median).doubleValue
            let dateStr = entry.tx.occurredAt.formatted(.dateTime.month(.abbreviated).day())
            return String(format: "%@ %@ on %@ (%@, %.1fx your %@ median, %@ above normal)", entry.tx.merchant, amt, dateStr, entry.tx.categoryName, ratio, med, diff)
        }.joined(separator: "; ")
        return "Flagged \(top.count) unusual charge(s) in \(range.label) because each is at least 2x and $15+ above the category median: \(details)."
    }
}

// MARK: - 11. What-If Goal Date Projection

nonisolated struct ProjectGoalDateTool: Tool {
    let name = "projectGoalDate"
    let description = "Calculate when a savings goal will be reached at a given monthly contribution."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Savings goal name.")
        let goalName: String

        @Guide(description: "Monthly contribution amount (e.g. 200).")
        let monthlyAmount: Double
    }

    func call(arguments: Arguments) async throws -> String {
        guard arguments.monthlyAmount > 0 else {
            return "Monthly contribution must be greater than zero."
        }
        let query = arguments.goalName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let goal = snapshot.goals.first(where: { $0.name.lowercased().contains(query) }) ?? snapshot.goals.first else {
            return "No savings goals found."
        }

        let remaining = max(.zero, goal.targetAmount - goal.currentAmount)
        guard remaining > 0 else {
            return "\(goal.name) has already reached its target."
        }

        let monthly = Decimal(string: String(format: "%.2f", arguments.monthlyAmount)) ?? Decimal(arguments.monthlyAmount)
        let exactMonths = NSDecimalNumber(decimal: remaining / monthly).doubleValue
        let monthsNeeded = max(1, Int(ceil(exactMonths)))
        let projectedDate = Calendar.current.date(byAdding: .month, value: monthsNeeded, to: snapshot.now) ?? snapshot.now
        let dateLabel = projectedDate.formatted(.dateTime.month(.abbreviated).year())

        await collector.append(.goalProjection(.init(
            id: UUID(),
            goalName: goal.name,
            remaining: remaining,
            monthlyContribution: monthly,
            monthsToGoal: monthsNeeded,
            projectedDateLabel: dateLabel,
            currencyCode: snapshot.homeCurrency
        )))

        let boosted = monthly + Decimal(50)
        let boostedMonths = max(1, Int(ceil(NSDecimalNumber(decimal: remaining / boosted).doubleValue)))
        let savedMonths = monthsNeeded - boostedMonths
        let boostHint = savedMonths > 0 ? " Adding $50/mo more finishes \(savedMonths) mo sooner." : ""
        return "At \(BudgetCalculations.compactCurrency(monthly, code: snapshot.homeCurrency))/mo, \(goal.name) (\(BudgetCalculations.compactCurrency(remaining, code: snapshot.homeCurrency)) remaining) reaches its target in ~\(monthsNeeded) mo (\(dateLabel)).\(boostHint)"
    }
}

// MARK: - 12. Draft Merchant Rule (Requires Confirmation)

nonisolated struct CreateMerchantRuleTool: Tool {
    let name = "createMerchantRule"
    let description = "Prepare a rule card to always categorize a merchant under a category. Requires user Save."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Merchant name, e.g. Blue Bottle.")
        let merchant: String

        @Guide(description: "Category name from the user's categories.")
        let category: String
    }

    func call(arguments: Arguments) async throws -> String {
        let clean = arguments.merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return "Please specify a merchant name." }
        let matchedCat = snapshot.matchCategoryName(arguments.category) ?? "Other"
        let pattern = MerchantNormalizer.normalizedPattern(for: clean)
        guard !pattern.isEmpty else { return "Merchant name could not be normalized." }

        await collector.append(.draftMerchantRule(.init(
            id: UUID(),
            merchantPattern: pattern,
            displayName: clean,
            categoryName: matchedCat,
            isSaved: false,
            isDismissed: false
        )))

        return "Prepared rule: always assign \(clean) to \(matchedCat). Tell the user to tap Save Rule to confirm."
    }
}

// MARK: - 13. Draft Savings Contribution (Requires Confirmation)

nonisolated struct AddSavingsContributionTool: Tool {
    let name = "addSavingsContribution"
    let description = "Prepare a card to add money toward a savings goal. Requires user confirmation."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Savings goal name.")
        let goalName: String

        @Guide(description: "Positive amount to add.")
        let amount: Double
    }

    func call(arguments: Arguments) async throws -> String {
        guard arguments.amount > 0 else { return "Contribution amount must be greater than zero." }
        let query = arguments.goalName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let goal = snapshot.goals.first(where: { $0.name.lowercased().contains(query) }) ?? snapshot.goals.first else {
            return "No matching savings goal found."
        }
        let dec = Decimal(string: String(format: "%.2f", arguments.amount)) ?? Decimal(arguments.amount)

        await collector.append(.draftSavingsContribution(.init(
            id: UUID(),
            goalID: goal.id,
            goalName: goal.name,
            amount: dec,
            currencyCode: snapshot.homeCurrency,
            isSaved: false,
            isDismissed: false
        )))

        return "Prepared +\(BudgetCalculations.compactCurrency(dec, code: snapshot.homeCurrency)) contribution to \(goal.name). Tell the user to tap Add to confirm."
    }
}

// MARK: - 14. Draft Category Budget Update (Requires Confirmation)

nonisolated struct UpdateCategoryBudgetTool: Tool {
    let name = "updateCategoryBudget"
    let description = "Prepare a card to update a category's monthly budget limit. Requires user confirmation."

    let snapshot: AssistantDataSnapshot
    let collector: AssistantCardCollector

    @Generable
    struct Arguments {
        @Guide(description: "Category name (or Overall for monthly cap).")
        let category: String

        @Guide(description: "New positive monthly budget limit.")
        let newLimit: Double
    }

    func call(arguments: Arguments) async throws -> String {
        guard arguments.newLimit >= 0 else { return "Budget limit cannot be negative." }
        let newDec = Decimal(string: String(format: "%.2f", arguments.newLimit)) ?? Decimal(arguments.newLimit)
        let lower = arguments.category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isOverall = lower.contains("overall") || lower.contains("total") || lower.contains("monthly")

        let targetName: String
        let currentLimit: Decimal
        if isOverall {
            targetName = "Overall"
            currentLimit = snapshot.budgets.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
        } else if let matched = snapshot.matchCategoryName(arguments.category) {
            targetName = matched
            currentLimit = snapshot.budgets.first { !$0.isOverallCap && $0.categoryName.lowercased() == matched.lowercased() }?.monthlyLimit ?? .zero
        } else {
            return "Could not find a matching category named \(arguments.category)."
        }

        await collector.append(.draftBudgetUpdate(.init(
            id: UUID(),
            categoryName: targetName,
            currentLimit: currentLimit,
            newLimit: newDec,
            currencyCode: snapshot.homeCurrency,
            isSaved: false,
            isDismissed: false
        )))

        return "Prepared budget change for \(targetName) to \(BudgetCalculations.compactCurrency(newDec, code: snapshot.homeCurrency))/mo. Tell the user to tap Update to confirm."
    }
}

#endif
