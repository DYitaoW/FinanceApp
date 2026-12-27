import Foundation
import SwiftData
import SwiftUI

/// Locked hybrid Budget tab:
/// - Hero: Bills Reserve segmented bar (Design 3) + `Today` pacing tick (Design 1)
/// - Grid: 2×2 category mini-cards with `Today` pacing ticks (Design 2 + 1)
/// - Savings Goals: full-width slim cards underneath (Design 2)
struct BudgetView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.paydayEnabledKey) private var paydayEnabled: Bool = false
    @AppStorage(AppPreferences.paydayFrequencyKey) private var paydayFrequencyRaw: String = PaydayFrequency.biweekly.rawValue
    @AppStorage(AppPreferences.paydayAnchorDateKey) private var paydayAnchorTimestamp: Double = Date().timeIntervalSince1970
    @AppStorage(AppPreferences.paydayBudgetAmountKey) private var paydayBudgetRaw: String = ""
    @AppStorage(AppPreferences.pinnedCategoryIDsKey) private var pinnedCategoryIDsRaw: String = ""
    @AppStorage(AppPreferences.surplusAutoSaveEnabledKey) private var surplusAutoSaveEnabled: Bool = false

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query private var budgetRules: [BudgetRule]

    @Query(sort: \SavingsGoal.sortOrder)
    private var savingsGoals: [SavingsGoal]

    @Query(sort: \RecurringExpense.nextDueDate)
    private var recurringExpenses: [RecurringExpense]

    @State private var periodOffset: Int = 0
    @State private var unlockedMonths: Set<String> = AppPreferences.unlockedMonthKeys()
    @State private var activeSheet: ActiveSheet?
    @State private var editingRule: BudgetRule?
    @State private var contributingGoal: SavingsGoal?
    @State private var selectedGoal: SavingsGoal?
    @State private var showingCategories: Bool = false

    private enum ActiveSheet: Identifiable {
        case addExpense(defaultDate: Date)
        case newCategory
        case pinCategories
        case newGoal
        case surplusSplit

        var id: String {
            switch self {
            case .addExpense(let d): "expense-\(d.timeIntervalSince1970)"
            case .newCategory: "category"
            case .pinCategories: "pin"
            case .newGoal: "goal"
            case .surplusSplit: "surplus"
            }
        }
    }

    private var pinnedCategoryRules: [BudgetRule] {
        let pinnedIDs = Set(pinnedCategoryIDsRaw.split(separator: ",").map(String.init).filter { !$0.isEmpty })
        guard !pinnedIDs.isEmpty else { return [] }
        return budgetRules
            .filter { rule in
                guard !rule.isOverallCap, let cat = rule.category else { return false }
                return pinnedIDs.contains(cat.id.uuidString)
            }
            .sorted { ($0.category?.sortOrder ?? 99) < ($1.category?.sortOrder ?? 99) }
    }

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: periodOffset)
    }

    private var paydayMarkers: [Double] {
        guard paydayEnabled else { return [] }
        let freq = PaydayFrequency(rawValue: paydayFrequencyRaw) ?? .biweekly
        return BudgetCalculations.paydayFractions(
            in: activePeriod,
            frequency: freq,
            anchorDate: Date(timeIntervalSince1970: paydayAnchorTimestamp)
        )
    }

    private var nextPaydayDate: Date? {
        guard paydayEnabled, activePeriod.isCurrent else { return nil }
        let freq = PaydayFrequency(rawValue: paydayFrequencyRaw) ?? .biweekly
        return BudgetCalculations.nextPayday(
            frequency: freq,
            anchorDate: Date(timeIntervalSince1970: paydayAnchorTimestamp)
        )
    }

    private var isCurrentPeriod: Bool {
        activePeriod.isCurrent
    }

    private var selectedPeriodTransactionCount: Int {
        allTransactions.reduce(0) { count, tx in
            guard tx.isCountedInSpending,
                  tx.occurredAt >= activePeriod.start && tx.occurredAt < activePeriod.end else {
                return count
            }
            return count + 1
        }
    }

    private var isUntrackedPeriod: Bool {
        !isCurrentPeriod
            && selectedPeriodTransactionCount == 0
            && !unlockedMonths.contains(activePeriod.key)
    }

    private var paceFraction: Double? {
        activePeriod.paceFraction
    }

    private var overallRule: BudgetRule? {
        budgetRules.first(where: \.isOverallCap)
    }

    private var totalSpentSelectedPeriod: Decimal {
        BudgetCalculations.spendingTotal(
            transactions: allTransactions,
            in: activePeriod,
            homeCurrency: homeCurrency
        )
    }

    private var billsRule: BudgetRule? {
        budgetRules.first { !$0.isOverallCap && $0.category?.name == "Bills & Utilities" }
    }

    private var upcomingBillsTotal: Decimal {
        let billsSpent = BudgetCalculations.spendingTotal(
            transactions: allTransactions,
            in: activePeriod,
            homeCurrency: homeCurrency,
            categoryID: billsRule?.category?.id
        )
        let billsBudget = billsRule?.monthlyLimit ?? .zero
        let now = Date()
        let recurringUpcoming: Decimal = isCurrentPeriod
            ? recurringExpenses
                .filter {
                    $0.isActive
                        && $0.currencyCode.uppercased() == homeCurrency.uppercased()
                        && $0.nextDueDate >= activePeriod.start
                        && $0.nextDueDate < activePeriod.end
                        && $0.nextDueDate > now
                }
                .reduce(Decimal.zero) { $0 + $1.amount }
            : .zero

        return BudgetCalculations.remainingBillsReserve(
            billsSpent: billsSpent,
            billsBudget: billsBudget,
            upcomingRecurringBills: recurringUpcoming
        )
    }

    private var paydaySnapshot: BudgetCalculations.PaydaySnapshot? {
        guard paydayEnabled, activePeriod.isCurrent else { return nil }
        let freq = PaydayFrequency(rawValue: paydayFrequencyRaw) ?? .biweekly
        let custom = DecimalParser.parseExactDecimal(paydayBudgetRaw)
        return BudgetCalculations.paydaySnapshot(
            transactions: allTransactions,
            monthlyCap: overallRule?.monthlyLimit ?? .zero,
            customPaydayBudget: custom,
            frequency: freq,
            anchorDate: Date(timeIntervalSince1970: paydayAnchorTimestamp),
            homeCurrency: homeCurrency
        )
    }

    private var heroHeadlineOverride: String? {
        guard let snap = paydaySnapshot else { return nil }
        if snap.remaining < 0 {
            return "\(BudgetCalculations.compactCurrency(-snap.remaining, code: homeCurrency)) over"
        }
        return "\(BudgetCalculations.compactCurrency(snap.remaining, code: homeCurrency)) left"
    }

    private var heroSubtext: String? {
        guard paydaySnapshot != nil else { return nil }
        let cap = overallRule?.monthlyLimit ?? .zero
        guard cap > 0 else {
            return "Monthly: \(BudgetCalculations.compactCurrency(totalSpentSelectedPeriod, code: homeCurrency)) spent"
        }
        let monthlyLeft = cap - totalSpentSelectedPeriod - upcomingBillsTotal
        if monthlyLeft < 0 {
            return "Monthly: \(BudgetCalculations.compactCurrency(-monthlyLeft, code: homeCurrency)) over \(BudgetCalculations.compactCurrency(cap, code: homeCurrency))"
        }
        return "Monthly: \(BudgetCalculations.compactCurrency(monthlyLeft, code: homeCurrency)) of \(BudgetCalculations.compactCurrency(cap, code: homeCurrency))"
    }

    private var monthlyPerDayLeft: Decimal? {
        guard let cap = overallRule?.monthlyLimit, cap > 0 else { return nil }
        return BudgetCalculations.estimatedPerDayLeft(
            flexibleLeft: cap - totalSpentSelectedPeriod - upcomingBillsTotal,
            daysRemaining: activePeriod.daysRemaining
        )
    }

    private var effectivePerDayLeft: Decimal? {
        paydaySnapshot?.perDayLeft ?? monthlyPerDayLeft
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
                        BudgetHeroCard(
                            spent: totalSpentSelectedPeriod,
                            upcomingBills: upcomingBillsTotal,
                            cap: overallRule?.monthlyLimit ?? .zero,
                            homeCurrency: homeCurrency,
                            paceFraction: paceFraction,
                            paydayFractions: paydayMarkers,
                            nextPayday: nextPaydayDate,
                            isCurrentMonth: isCurrentPeriod,
                            perDayLeft: effectivePerDayLeft,
                            showCategoriesHint: true,
                            monthLabel: activePeriod.label,
                            canGoNextMonth: !isCurrentPeriod,
                            onPreviousMonth: { periodOffset -= 1 },
                            onNextMonth: { periodOffset = min(0, periodOffset + 1) },
                            onOpenCategories: {
                                if !isUntrackedPeriod {
                                    showingCategories = true
                                }
                            },
                            headlineOverride: heroHeadlineOverride,
                            isHeadlineOver: paydaySnapshot?.isOver,
                            subtext: heroSubtext
                        )
                        .opacity(isUntrackedPeriod ? 0.55 : 1.0)
                        .saturation(isUntrackedPeriod ? 0.25 : 1.0)

                        if isUntrackedPeriod {
                            noTrackingCard
                        } else if !isCurrentPeriod {
                            HStack {
                                Spacer()
                                Button {
                                    activeSheet = .addExpense(defaultDate: activePeriod.start)
                                } label: {
                                    Label("Log expense", systemImage: "plus")
                                        .font(.appPill)
                                        .foregroundStyle(AppColor.sage)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(AppColor.sageTint, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !pinnedCategoryRules.isEmpty {
                            LazyVGrid(
                                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                spacing: 10
                            ) {
                                ForEach(pinnedCategoryRules) { rule in
                                    let spent: Decimal = rule.category.map { cat in
                                        BudgetCalculations.spendingTotal(
                                            transactions: allTransactions,
                                            in: activePeriod,
                                            homeCurrency: homeCurrency,
                                            categoryID: cat.id
                                        )
                                    } ?? .zero

                                    Button {
                                        editingRule = rule
                                    } label: {
                                        CategoryBudgetCard(
                                            name: rule.category?.name ?? "Other",
                                            symbolName: rule.category?.symbolName ?? "tag",
                                            spent: spent,
                                            limit: rule.monthlyLimit,
                                            homeCurrency: homeCurrency,
                                            paceFraction: paceFraction,
                                            paydayFractions: paydayMarkers
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .opacity(isUntrackedPeriod ? 0.42 : 1.0)
                            .saturation(isUntrackedPeriod ? 0.2 : 1.0)
                            .allowsHitTesting(!isUntrackedPeriod)
                        }

                        // Savings Goals Section (constant across every month until reached)
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("SAVINGS GOALS")
                                    .font(.appSectionHeader)
                                    .tracking(0.8)
                                    .foregroundStyle(AppColor.inkTertiary)

                                Spacer()

                                if !savingsGoals.isEmpty {
                                    Button {
                                        activeSheet = .surplusSplit
                                    } label: {
                                        let total = savingsGoals.filter { !$0.isReached }.reduce(0) { $0 + $1.surplusSharePercent }
                                        Text(surplusAutoSaveEnabled ? "Surplus · \(min(100, total))%" : "Surplus")
                                            .font(.appPill)
                                            .foregroundStyle(surplusAutoSaveEnabled ? AppColor.sage : AppColor.inkSecondary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(surplusAutoSaveEnabled ? AppColor.sageTint : AppColor.inset, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 4)

                            if savingsGoals.isEmpty {
                                emptyRow("No savings goals yet") {
                                    activeSheet = .newGoal
                                }
                            } else {
                                ForEach(savingsGoals) { goal in
                                    SavingsGoalCard(
                                        name: goal.name,
                                        currentAmount: goal.currentAmount,
                                        targetAmount: goal.targetAmount,
                                        targetDate: goal.targetDate,
                                        autoAllocateAmount: goal.autoAllocateAmount,
                                        surplusSharePercent: surplusAutoSaveEnabled ? goal.surplusSharePercent : 0,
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

                        if !recurringExpenses.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("RECURRING")
                                    .font(.appSectionHeader)
                                    .tracking(0.8)
                                    .foregroundStyle(AppColor.inkTertiary)
                                    .padding(.horizontal, 4)

                                ForEach(recurringExpenses) { expense in
                                    RecurringExpenseRow(
                                        expense: expense,
                                        homeCurrency: homeCurrency,
                                        onToggleActive: {
                                            expense.isActive.toggle()
                                            expense.updatedAt = Date()
                                            try? modelContext.save()
                                        },
                                        onDelete: {
                                            modelContext.delete(expense)
                                            try? modelContext.save()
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
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .addExpense(let defaultDate):
                    AddExpenseSheet(defaultDate: defaultDate, homeCurrency: homeCurrency)
                case .newCategory:
                    NewCategorySheet(homeCurrency: homeCurrency)
                case .pinCategories:
                    PinCategoriesSheet()
                case .newGoal:
                    AddGoalSheet(homeCurrency: homeCurrency)
                case .surplusSplit:
                    SurplusSplitSheet()
                }
            }
            .sheet(item: $editingRule) { rule in
                let catID = rule.category?.id
                let spent = BudgetCalculations.spendingTotal(
                    transactions: allTransactions,
                    in: activePeriod,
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
            .navigationDestination(isPresented: $showingCategories) {
                CategoryBudgetsView(
                    period: activePeriod,
                    homeCurrency: homeCurrency
                )
            }
        }
    }

    private func recentTransactions(for categoryID: UUID?) -> [Transaction] {
        guard let categoryID else { return [] }
        return allTransactions.filter {
            $0.isCountedInSpending
                && $0.category?.id == categoryID
                && $0.occurredAt >= activePeriod.start
                && $0.occurredAt < activePeriod.end
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Budget")
                .font(.appScreenTitle)
                .foregroundStyle(AppColor.inkPrimary)

            Spacer()

            Menu {
                Button("Add Expense", systemImage: "plus.circle") {
                    activeSheet = .addExpense(defaultDate: Date())
                }
                Button("New Category", systemImage: "square.grid.2x2") {
                    activeSheet = .newCategory
                }
                Button("Pin Categories", systemImage: "pin") {
                    activeSheet = .pinCategories
                }
                Button("New Goal", systemImage: "target") {
                    activeSheet = .newGoal
                }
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
            .accessibilityLabel("Add expense, category, pin, or goal")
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
                let key = activePeriod.key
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
