import SwiftUI

/// Renders compact Warm Editorial Finance cards carrying verified `Decimal` tool results
/// underneath an Assistant message.
struct AssistantResultCardView: View {
    let card: AssistantResultCard
    var onSaveDraft: ((AssistantResultCard.DraftExpenseCardData) -> Void)?
    var onSaveRule: ((AssistantResultCard.DraftMerchantRuleCardData) -> Void)?
    var onSaveContribution: ((AssistantResultCard.DraftSavingsContributionCardData) -> Void)?
    var onSaveBudgetUpdate: ((AssistantResultCard.DraftBudgetUpdateCardData) -> Void)?
    var onDismissDraft: ((UUID) -> Void)?
    var onOpenTransaction: ((UUID) -> Void)?
    var onOpenMerchant: ((String) -> Void)?

    var body: some View {
        Group {
            switch card {
            case .spendingSummary(let data):
                spendingSummaryCard(data)
            case .comparison(let data):
                comparisonCard(data)
            case .topMerchants(let data):
                topMerchantsCard(data)
            case .budgetStatus(let data):
                budgetStatusCard(data)
            case .savingsGoals(let items):
                savingsGoalsCard(items)
            case .recurringBills(let data):
                recurringBillsCard(data)
            case .transactionMatches(let data):
                transactionMatchesCard(data)
            case .draftExpense(let data):
                draftExpenseCard(data)
            case .tripSummary(let data):
                tripSummaryCard(data)
            case .unusualCharges(let data):
                unusualChargesCard(data)
            case .goalProjection(let data):
                goalProjectionCard(data)
            case .draftMerchantRule(let data):
                draftMerchantRuleCard(data)
            case .draftSavingsContribution(let data):
                draftContributionCard(data)
            case .draftBudgetUpdate(let data):
                draftBudgetUpdateCard(data)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    // MARK: - Spending Summary

    private func spendingSummaryCard(_ data: AssistantResultCard.SpendingSummaryCardData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(data.title.uppercased())
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text(data.periodLabel)
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            HStack(alignment: .firstTextBaseline) {
                Text(BudgetCalculations.compactCurrency(data.netSpent, code: data.currencyCode))
                    .font(.appCardAmount)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkPrimary)

                Spacer()

                Text(data.transactionCount == 1 ? "1 transaction" : "\(data.transactionCount) transactions")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkSecondary)
            }

            HStack(spacing: 12) {
                if let avg = data.dailyAverage {
                    Text("\(BudgetCalculations.compactCurrency(avg, code: data.currencyCode))/day avg")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                }
                if data.refunds > 0 {
                    Text("Refunds: \(BudgetCalculations.compactCurrency(data.refunds, code: data.currencyCode))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.refund)
                }
            }
        }
    }

    // MARK: - Comparison

    private func comparisonCard(_ data: AssistantResultCard.ComparisonCardData) -> some View {
        let isUp = data.delta > 0
        let isFlat = data.delta == 0
        let tint = isFlat ? AppColor.inset : (isUp ? AppColor.budgetOrangeTint : AppColor.sageTint)
        let fg = isFlat ? AppColor.inkSecondary : (isUp ? AppColor.budgetOrange : AppColor.sage)
        let arrow = isFlat ? "" : (isUp ? "↑ " : "↓ ")
        let pct = data.percentChange.map { String(format: " (%.0f%%)", abs($0)) } ?? ""

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(data.title.uppercased())
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text("\(arrow)\(BudgetCalculations.compactCurrency(abs(data.delta), code: data.currencyCode))\(pct)")
                    .font(.appPill)
                    .monospacedDigit()
                    .foregroundStyle(fg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(tint, in: Capsule())
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.currentLabel)
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkSecondary)
                    Text(BudgetCalculations.compactCurrency(data.currentAmount, code: data.currencyCode))
                        .font(.appCardAmount)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(data.previousLabel)
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkSecondary)
                    Text(BudgetCalculations.compactCurrency(data.previousAmount, code: data.currencyCode))
                        .font(.appMerchant)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }
        }
    }

    // MARK: - Top Merchants

    private func topMerchantsCard(_ data: AssistantResultCard.TopMerchantsCardData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(data.title.uppercased())
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text(data.periodLabel)
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            ForEach(Array(data.items.enumerated()), id: \.element.id) { index, item in
                Button {
                    onOpenMerchant?(item.name)
                } label: {
                    HStack {
                        Text(item.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                            .lineLimit(1)
                        Spacer()
                        Text("\(item.visits)x")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkTertiary)
                        Text(BudgetCalculations.compactCurrency(item.total, code: data.currencyCode))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                        if onOpenMerchant != nil {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if index < data.items.count - 1 {
                    Divider().overlay(AppColor.hairline)
                }
            }
        }
    }

    // MARK: - Budget Status

    private func budgetStatusCard(_ data: AssistantResultCard.BudgetStatusCardData) -> some View {
        let committed = data.spent + data.upcomingBills
        let rawFrac = BudgetCalculations.rawFraction(committed, of: data.limit)
        let isOver = data.limit > 0 && committed > data.limit
        let statusColor = data.limit > 0 ? AppColor.budgetStatusColor(forFraction: rawFrac) : AppColor.inkSecondary

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(data.title.uppercased())
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text(data.periodLabel)
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            HStack(alignment: .firstTextBaseline) {
                if data.limit > 0 {
                    Text("\(BudgetCalculations.compactCurrency(abs(data.remaining), code: data.currencyCode)) \(isOver ? "over" : "left")")
                        .font(.appCardAmount)
                        .monospacedDigit()
                        .foregroundStyle(isOver ? AppColor.budgetRed : AppColor.inkPrimary)
                } else {
                    Text("\(BudgetCalculations.compactCurrency(data.spent, code: data.currencyCode)) spent")
                        .font(.appCardAmount)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }

                Spacer()

                if let perDay = data.perDayLeft, !isOver {
                    Text("\(BudgetCalculations.compactCurrency(perDay, code: data.currencyCode))/day")
                        .font(.appPill)
                        .monospacedDigit()
                        .foregroundStyle(statusColor)
                }
            }

            if data.limit > 0 {
                PacingBarView(
                    spentFraction: BudgetCalculations.ratio(data.spent, of: data.limit),
                    reserveFraction: BudgetCalculations.ratio(data.upcomingBills, of: data.limit),
                    paceFraction: nil,
                    rawFraction: rawFrac,
                    useThresholds: true,
                    showTodayLabel: false,
                    barHeight: 9
                )

                Text("\(BudgetCalculations.compactCurrency(data.spent, code: data.currencyCode)) spent / \(BudgetCalculations.compactCurrency(data.limit, code: data.currencyCode)) budget")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkSecondary)
            }
        }
    }

    // MARK: - Savings Goals

    private func savingsGoalsCard(_ items: [AssistantResultCard.SavingsGoalItemData]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SAVINGS GOALS")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(item.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                        Spacer()
                        Text("\(BudgetCalculations.compactCurrency(item.current, code: item.currencyCode)) / \(BudgetCalculations.compactCurrency(item.target, code: item.currencyCode))")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(AppColor.inset)
                            Capsule()
                                .fill(AppColor.sage)
                                .frame(width: max(4, geo.size.width * item.progressFraction))
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
    }

    // MARK: - Recurring Bills

    private func recurringBillsCard(_ data: AssistantResultCard.RecurringBillsCardData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("RECURRING BILLS")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text("~\(BudgetCalculations.compactCurrency(data.monthlyEstimate, code: data.currencyCode))/mo")
                    .font(.appPill)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkPrimary)
            }

            ForEach(Array(data.items.enumerated()), id: \.element.id) { index, item in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                        Text("\(item.frequencyLabel) · Next \(item.nextDueLabel)")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                    Spacer()
                    Text(BudgetCalculations.compactCurrency(item.amount, code: item.currencyCode))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
                if index < data.items.count - 1 {
                    Divider().overlay(AppColor.hairline)
                }
            }
        }
    }

    // MARK: - Search Matches

    private func transactionMatchesCard(_ data: AssistantResultCard.TransactionMatchesCardData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(data.title.uppercased())
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
                    .lineLimit(1)
                Spacer()
                Text("\(data.totalCount) · \(BudgetCalculations.compactCurrency(data.totalMatched, code: data.currencyCode))")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkSecondary)
            }

            ForEach(Array(data.items.enumerated()), id: \.element.id) { index, item in
                let isCredit = item.directionRaw == TransactionDirection.refund.rawValue || item.directionRaw == TransactionDirection.income.rawValue
                Button {
                    onOpenTransaction?(item.id)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.merchant)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .lineLimit(1)
                            Text("\(item.categoryName) · \(item.dateLabel)")
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                        Spacer()
                        Text("\(isCredit ? "+" : "")\(BudgetCalculations.compactCurrency(item.amount, code: item.currencyCode))")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(isCredit ? AppColor.refund : AppColor.budgetRed)
                        if onOpenTransaction != nil {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if index < data.items.count - 1 {
                    Divider().overlay(AppColor.hairline)
                }
            }
        }
    }

    // MARK: - Draft Expense Confirmation

    private func draftExpenseCard(_ data: AssistantResultCard.DraftExpenseCardData) -> some View {
        let isRefund = data.directionRaw == TransactionDirection.refund.rawValue
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isRefund ? "DRAFT REFUND" : "DRAFT EXPENSE")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text(data.occurredAt.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.merchant)
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)
                    Text(data.categoryName)
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)
                }
                Spacer()
                Text(BudgetCalculations.compactCurrency(data.amount, code: data.currencyCode))
                    .font(.appCardAmount)
                    .monospacedDigit()
                    .foregroundStyle(isRefund ? AppColor.refund : AppColor.inkPrimary)
            }

            if data.isSaved {
                Label("Saved to Transactions", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppColor.sage)
            } else if data.isDismissed {
                Text("Dismissed")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkTertiary)
            } else {
                HStack(spacing: 8) {
                    Button {
                        onSaveDraft?(data)
                    } label: {
                        Text("Save")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(AppColor.sage, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onDismissDraft?(data.id)
                    } label: {
                        Text("Dismiss")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Trip Summary

    private func tripSummaryCard(_ data: AssistantResultCard.TripSummaryCardData) -> some View {
        let isOver = data.budget > 0 && data.spent > data.budget
        let frac = data.budget > 0 ? BudgetCalculations.ratio(data.spent, of: data.budget) : 0
        let rawFrac = data.budget > 0 ? BudgetCalculations.rawFraction(data.spent, of: data.budget) : 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(data.name.uppercased(), systemImage: "airplane")
                    .font(.appSectionHeader)
                    .tracking(0.6)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text(data.statusLabel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(AppColor.sage)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(data.budget > 0
                     ? "\(BudgetCalculations.compactCurrency(abs(data.remaining), code: data.currencyCode)) \(isOver ? "over" : "left")"
                     : "\(BudgetCalculations.compactCurrency(data.spent, code: data.currencyCode)) spent")
                    .font(.appCardAmount)
                    .monospacedDigit()
                    .foregroundStyle(isOver ? AppColor.budgetRed : AppColor.inkPrimary)
                Spacer()
                if let perDay = data.perDayLeft, !isOver {
                    Text("\(BudgetCalculations.compactCurrency(perDay, code: data.currencyCode))/day")
                        .font(.appPill)
                        .foregroundStyle(AppColor.budgetStatusColor(forFraction: rawFrac))
                }
            }
            if data.budget > 0 {
                PacingBarView(spentFraction: frac, reserveFraction: 0, paceFraction: nil, rawFraction: rawFrac, useThresholds: true, showTodayLabel: false, barHeight: 8)
            }
            Text("\(data.dateRangeLabel) · \(data.transactionCount) purchases")
                .font(.caption)
                .foregroundStyle(AppColor.inkSecondary)
        }
    }

    // MARK: - Unusual Charges

    private func unusualChargesCard(_ data: AssistantResultCard.UnusualChargesCardData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("UNUSUAL CHARGES")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.budgetOrange)
                Spacer()
                Text(data.periodLabel)
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
            }
            ForEach(Array(data.items.enumerated()), id: \.element.id) { index, item in
                Button {
                    onOpenTransaction?(item.id)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.merchant)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                            Text("\(item.categoryName) · \(item.dateLabel) (avg \(BudgetCalculations.compactCurrency(item.medianAmount, code: item.currencyCode)))")
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                        Spacer()
                        Text(BudgetCalculations.compactCurrency(item.amount, code: item.currencyCode))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.budgetOrange)
                        if onOpenTransaction != nil {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if index < data.items.count - 1 {
                    Divider().overlay(AppColor.hairline)
                }
            }
        }
    }

    // MARK: - Goal Projection

    private func goalProjectionCard(_ data: AssistantResultCard.GoalProjectionCardData) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("GOAL PROJECTION")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)
            HStack(alignment: .firstTextBaseline) {
                Text(data.projectedDateLabel)
                    .font(.appCardAmount)
                    .foregroundStyle(AppColor.sage)
                Spacer()
                Text("~\(data.monthsToGoal) mo")
                    .font(.appPill)
                    .foregroundStyle(AppColor.inkSecondary)
            }
            Text("\(data.goalName): \(BudgetCalculations.compactCurrency(data.remaining, code: data.currencyCode)) left at \(BudgetCalculations.compactCurrency(data.monthlyContribution, code: data.currencyCode))/mo")
                .font(.caption)
                .foregroundStyle(AppColor.inkSecondary)
        }
    }

    // MARK: - Draft Merchant Rule

    private func draftMerchantRuleCard(_ data: AssistantResultCard.DraftMerchantRuleCardData) -> some View {
        draftActionCard(
            title: "NEW MERCHANT RULE",
            primaryText: data.displayName,
            secondaryText: "Always categorize as \(data.categoryName)",
            buttonTitle: "Save Rule",
            savedLabel: "Rule saved",
            isSaved: data.isSaved,
            isDismissed: data.isDismissed,
            onConfirm: { onSaveRule?(data) },
            onDismiss: { onDismissDraft?(data.id) }
        )
    }

    // MARK: - Draft Savings Contribution

    private func draftContributionCard(_ data: AssistantResultCard.DraftSavingsContributionCardData) -> some View {
        draftActionCard(
            title: "ADD TO SAVINGS",
            primaryText: data.goalName,
            secondaryText: "+\(BudgetCalculations.compactCurrency(data.amount, code: data.currencyCode))",
            buttonTitle: "Add",
            savedLabel: "Added to goal",
            isSaved: data.isSaved,
            isDismissed: data.isDismissed,
            onConfirm: { onSaveContribution?(data) },
            onDismiss: { onDismissDraft?(data.id) }
        )
    }

    // MARK: - Draft Budget Update

    private func draftBudgetUpdateCard(_ data: AssistantResultCard.DraftBudgetUpdateCardData) -> some View {
        let oldText = data.currentLimit > 0 ? BudgetCalculations.compactCurrency(data.currentLimit, code: data.currencyCode) : "Unlimited"
        let newText = data.newLimit > 0 ? BudgetCalculations.compactCurrency(data.newLimit, code: data.currencyCode) : "Unlimited"
        return draftActionCard(
            title: "UPDATE BUDGET",
            primaryText: data.categoryName,
            secondaryText: "\(oldText) → \(newText)/mo",
            buttonTitle: "Update",
            savedLabel: "Budget updated",
            isSaved: data.isSaved,
            isDismissed: data.isDismissed,
            onConfirm: { onSaveBudgetUpdate?(data) },
            onDismiss: { onDismissDraft?(data.id) }
        )
    }

    private func draftActionCard(
        title: String,
        primaryText: String,
        secondaryText: String,
        buttonTitle: String,
        savedLabel: String,
        isSaved: Bool,
        isDismissed: Bool,
        onConfirm: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            VStack(alignment: .leading, spacing: 2) {
                Text(primaryText)
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                Text(secondaryText)
                    .font(.subheadline)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            if isSaved {
                Label(savedLabel, systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppColor.sage)
            } else if isDismissed {
                Text("Dismissed")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkTertiary)
            } else {
                HStack(spacing: 8) {
                    Button(action: onConfirm) {
                        Text(buttonTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(AppColor.sage, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button(action: onDismiss) {
                        Text("Dismiss")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

#Preview("Light") {
    ScrollView {
        VStack(spacing: 12) {
            AssistantResultCardView(card: .budgetStatus(.init(
                id: UUID(), title: "Overall Budget", periodLabel: "December",
                spent: 1120, upcomingBills: 180, limit: 2000, remaining: 700,
                perDayLeft: 58, currencyCode: "USD", isOverall: true
            )))
            AssistantResultCardView(card: .draftExpense(.init(
                id: UUID(), merchant: "Starbucks", amount: Decimal(string: "6.45")!,
                currencyCode: "USD", directionRaw: "purchase", categoryName: "Coffee & Drinks",
                occurredAt: Date(), note: nil, isSaved: false, isDismissed: false
            )))
        }
        .padding()
    }
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AssistantResultCardView(card: .comparison(.init(
        id: UUID(), title: "Dining", currentLabel: "December", currentAmount: 310,
        previousLabel: "November", previousAmount: 260, delta: 50,
        percentChange: 19, currencyCode: "USD"
    )))
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
