import Foundation
import SwiftData
import SwiftUI

/// Locked hybrid Budget tab:
/// - Hero: Bills Reserve segmented bar (Design 3) + `Today` pacing tick (Design 1)
/// - Grid: 2×2 category mini-cards with `Today` pacing ticks (Design 2 + 1)
/// - Savings Goals: full-width slim cards underneath (Design 2)
struct BudgetView: View {
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query private var budgetRules: [BudgetRule]

    @Query(sort: \SavingsGoal.sortOrder)
    private var savingsGoals: [SavingsGoal]

    @State private var selectedMonth: Date = BudgetCalculations.monthStart(for: Date())
    @State private var unlockedMonths: Set<String> = AppPreferences.unlockedMonthKeys()
    @State private var activeAddMode: AddBudgetSheet.Mode?
    @State private var editingRule: BudgetRule?
    @State private var contributingGoal: SavingsGoal?
    @State private var selectedGoal: SavingsGoal?
    @State private var showingManualLog: Bool = false

    private var isCurrentMonth: Bool {
        BudgetCalculations.isCurrentMonth(selectedMonth)
    }

    private var selectedMonthKey: String {
        BudgetCalculations.monthKey(from: selectedMonth)
    }

    private var selectedMonthTransactionCount: Int {
        let calendar = Calendar.current
        return allTransactions.reduce(0) { count, tx in
            guard tx.isCountedInSpending,
                  calendar.isDate(tx.occurredAt, equalTo: selectedMonth, toGranularity: .month) else {
                return count
            }
            return count + 1
        }
    }

    private var isUntrackedMonth: Bool {
        !isCurrentMonth
            && selectedMonthTransactionCount == 0
            && !unlockedMonths.contains(selectedMonthKey)
    }

    private var paceFraction: Double? {
        BudgetCalculations.paceFraction(for: selectedMonth)
    }

    private var overallRule: BudgetRule? {
        budgetRules.first(where: \.isOverallCap)
    }

    private var categoryRules: [BudgetRule] {
        budgetRules
            .filter { !$0.isOverallCap && $0.category != nil }
            .sorted { lhs, rhs in
                let lhsHasCap = lhs.monthlyLimit > 0
                let rhsHasCap = rhs.monthlyLimit > 0
                if lhsHasCap != rhsHasCap {
                    return lhsHasCap
                }
                return (lhs.category?.sortOrder ?? 99) < (rhs.category?.sortOrder ?? 99)
            }
    }

    private var totalSpentSelectedMonth: Decimal {
        BudgetCalculations.spendingTotal(
            transactions: allTransactions,
            in: selectedMonth,
            homeCurrency: homeCurrency
        )
    }

    private var perDayLeft: Decimal? {
        guard let cap = overallRule?.monthlyLimit, cap > 0 else { return nil }
        let reserve = overallRule?.upcomingBillsReserve ?? .zero
        return BudgetCalculations.estimatedPerDayLeft(
            flexibleLeft: cap - totalSpentSelectedMonth - reserve,
            for: selectedMonth
        )
    }

    private var monthLabel: String {
        let calendar = Calendar.current
        let sameYear = calendar.component(.year, from: selectedMonth) == calendar.component(.year, from: Date())
        if sameYear {
            return selectedMonth.formatted(.dateTime.month(.wide))
        }
        return selectedMonth.formatted(.dateTime.month(.abbreviated).year())
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, AppMetrics.screenMargin)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    .background(AppColor.canvas)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if isUntrackedMonth {
                            noTrackingCard
                        } else if !isCurrentMonth {
                            HStack {
                                Spacer()
                                Button {
                                    showingManualLog = true
                                } label: {
                                    Label("Log purchase", systemImage: "plus")
                                        .font(.appPill)
                                        .foregroundStyle(AppColor.sage)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(AppColor.sageTint, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        VStack(alignment: .leading, spacing: 18) {
                            Button {
                                activeAddMode = .overall
                            } label: {
                                BudgetHeroCard(
                                    spent: totalSpentSelectedMonth,
                                    upcomingBills: overallRule?.upcomingBillsReserve ?? .zero,
                                    cap: overallRule?.monthlyLimit ?? .zero,
                                    homeCurrency: homeCurrency,
                                    paceFraction: paceFraction,
                                    isCurrentMonth: isCurrentMonth,
                                    perDayLeft: perDayLeft
                                )
                            }
                            .buttonStyle(.plain)

                            // 2×2 Category Mini-Card Grid
                            if !categoryRules.isEmpty {
                                LazyVGrid(
                                    columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                    spacing: 10
                                ) {
                                    ForEach(categoryRules) { rule in
                                        let catID = rule.category?.id
                                        let spent = BudgetCalculations.spendingTotal(
                                            transactions: allTransactions,
                                            in: selectedMonth,
                                            homeCurrency: homeCurrency,
                                            categoryID: catID
                                        )
                                        Button {
                                            editingRule = rule
                                        } label: {
                                            CategoryBudgetCard(
                                                name: rule.category?.name ?? "Other",
                                                symbolName: rule.category?.symbolName ?? "tag",
                                                spent: spent,
                                                limit: rule.monthlyLimit,
                                                homeCurrency: homeCurrency,
                                                paceFraction: paceFraction
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            } else {
                                emptyRow("No category limits yet") {
                                    activeAddMode = .category
                                }
                            }
                        }
                        .opacity(isUntrackedMonth ? 0.42 : 1.0)
                        .saturation(isUntrackedMonth ? 0.2 : 1.0)
                        .allowsHitTesting(!isUntrackedMonth)

                        // Savings Goals Section (constant across every month until reached)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("SAVINGS GOALS")
                                .font(.appSectionHeader)
                                .tracking(0.8)
                                .foregroundStyle(AppColor.inkTertiary)
                                .padding(.horizontal, 4)

                            if savingsGoals.isEmpty {
                                emptyRow("No savings goals yet") {
                                    activeAddMode = .goal
                                }
                            } else {
                                ForEach(savingsGoals) { goal in
                                    SavingsGoalCard(
                                        name: goal.name,
                                        currentAmount: goal.currentAmount,
                                        targetAmount: goal.targetAmount,
                                        targetDate: goal.targetDate,
                                        autoAllocateAmount: goal.autoAllocateAmount,
                                        isReached: goal.isReached,
                                        homeCurrency: homeCurrency,
                                        onAdd: {
                                            contributingGoal = goal
                                        },
                                        onTap: {
                                            selectedGoal = goal
                                        }
                                    )
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.screenMargin)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppColor.canvas)
            }
            .background(AppColor.canvas)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $activeAddMode) { mode in
                AddBudgetSheet(mode: mode)
            }
            .sheet(item: $editingRule) { rule in
                let catID = rule.category?.id
                let spent = BudgetCalculations.spendingTotal(
                    transactions: allTransactions,
                    in: selectedMonth,
                    homeCurrency: homeCurrency,
                    categoryID: catID
                )
                let recent = recentTransactions(for: catID)
                EditCategoryBudgetSheet(
                    rule: rule,
                    spent: spent,
                    recentTransactions: recent,
                    homeCurrency: homeCurrency,
                    paceFraction: paceFraction
                )
            }
            .sheet(item: $contributingGoal) { goal in
                AddContributionSheet(goal: goal, homeCurrency: homeCurrency)
            }
            .sheet(item: $selectedGoal) { goal in
                SavingsGoalDetailSheet(goal: goal, homeCurrency: homeCurrency)
            }
            .sheet(isPresented: $showingManualLog) {
                AddManualTransactionSheet(defaultDate: selectedMonth, homeCurrency: homeCurrency)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Budget")
                    .font(.appScreenTitle)
                    .foregroundStyle(AppColor.inkPrimary)

                Spacer()

                Button {
                    activeAddMode = .category
                } label: {
                    Image(systemName: "plus")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                        .frame(width: 42, height: 42)
                        .background(AppColor.surface, in: Circle())
                        .overlay(
                            Circle()
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add budget or goal")
            }

            HStack(spacing: 10) {
                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.inkSecondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous month")

                Text(monthLabel)
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                    .monospacedDigit()
                    .frame(minWidth: 104)

                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(isCurrentMonth ? AppColor.inkTertiary.opacity(0.35) : AppColor.inkSecondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isCurrentMonth)
                .accessibilityLabel("Next month")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(AppColor.surface, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var noTrackingCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppColor.inset)
                    .frame(width: 38, height: 38)
                Image(systemName: "calendar.badge.plus")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(AppColor.inkSecondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("No tracking")
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                Text("Unlock to log manually")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            Spacer()

            Button("Start") {
                let key = selectedMonthKey
                AppPreferences.unlockMonth(key)
                unlockedMonths.insert(key)
            }
            .font(.appPill)
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(AppColor.sage, in: Capsule())
            .buttonStyle(.plain)
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func shiftMonth(by delta: Int) {
        let calendar = Calendar.current
        let currentStart = BudgetCalculations.monthStart(for: Date(), calendar: calendar)
        guard let next = calendar.date(byAdding: .month, value: delta, to: selectedMonth) else {
            selectedMonth = currentStart
            return
        }
        let targetStart = BudgetCalculations.monthStart(for: next, calendar: calendar)
        if targetStart >= currentStart {
            selectedMonth = currentStart
        } else {
            selectedMonth = targetStart
        }
    }

    private func emptyRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                Spacer()
                Text("Add")
                    .font(.appPill)
                    .foregroundStyle(AppColor.sage)
            }
            .padding(AppMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
        }
        .buttonStyle(.plain)
    }

    private func recentTransactions(for categoryID: UUID?) -> [Transaction] {
        guard let categoryID else { return [] }
        let calendar = Calendar.current
        return allTransactions.filter {
            $0.isCountedInSpending
                && $0.category?.id == categoryID
                && calendar.isDate($0.occurredAt, equalTo: selectedMonth, toGranularity: .month)
        }
    }
}

#Preview("Light") {
    BudgetView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    BudgetView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
