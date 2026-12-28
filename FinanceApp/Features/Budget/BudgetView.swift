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
    @AppStorage(AppPreferences.pacingEnabledKey) private var pacingEnabled: Bool = true
    @AppStorage(AppPreferences.pacingModeKey) private var pacingModeRaw: String = PacingMode.linear.rawValue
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

    @Query(filter: #Predicate<ReviewItem> { $0.statusRaw == "open" })
    private var openReviews: [ReviewItem]

    @State private var periodOffset: Int = 0
    @State private var unlockedMonths: Set<String> = AppPreferences.unlockedMonthKeys()
    @State private var activeSheet: ActiveSheet?
    @State private var editingRule: BudgetRule?
    @State private var showingCategories: Bool = false
    @State private var showingHistory: Bool = false
    @State private var showingReview: Bool = false
    @State private var showingSavings: Bool = false
    @State private var showingRecurring: Bool = false

    private enum ActiveSheet: Identifiable {
        case addExpense(defaultDate: Date)
        case newCategory
        case pinCategories
        case newGoal
        case surplusSplit
        case budgetSettings

        var id: String {
            switch self {
            case .addExpense(let d): "expense-\(d.timeIntervalSince1970)"
            case .newCategory: "category"
            case .pinCategories: "pin"
            case .newGoal: "goal"
            case .surplusSplit: "surplus"
            case .budgetSettings: "settings"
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

    private var activePacingMode: PacingMode {
        if let explicit = PacingMode(rawValue: pacingModeRaw) {
            if paydayEnabled && UserDefaults.standard.string(forKey: AppPreferences.pacingModeKey) == nil {
                return .payday
            }
            return explicit
        }
        return paydayEnabled ? .payday : .linear
    }

    private var isPaydayModeActive: Bool {
        pacingEnabled && activePacingMode == .payday
    }

    private var paydayMarkers: [Double] {
        guard isPaydayModeActive else { return [] }
        let freq = PaydayFrequency(rawValue: paydayFrequencyRaw) ?? .biweekly
        return BudgetCalculations.paydayFractions(
            in: activePeriod,
            frequency: freq,
            anchorDate: Date(timeIntervalSince1970: paydayAnchorTimestamp)
        )
    }

    private var nextPaydayDate: Date? {
        guard isPaydayModeActive, activePeriod.isCurrent else { return nil }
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

    private var paceResult: BudgetCalculations.PaceResult {
        let billsSpent = BudgetCalculations.spendingTotal(
            transactions: allTransactions,
            in: activePeriod,
            homeCurrency: homeCurrency,
            categoryID: billsRule?.category?.id
        )
        return BudgetCalculations.paceResult(
            enabled: pacingEnabled,
            mode: activePacingMode,
            period: activePeriod,
            transactions: allTransactions,
            cap: overallRule?.monthlyLimit ?? .zero,
            billsTotal: billsSpent + upcomingBillsTotal,
            homeCurrency: homeCurrency
        )
    }

    private var paceFraction: Double? {
        paceResult.fraction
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

    private var spentToday: Decimal {
        guard isCurrentPeriod else { return .zero }
        let calendar = Calendar.current
        let now = Date()
        return allTransactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending, calendar.isDate(tx.occurredAt, inSameDayAs: now) else { return partial }
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
            return partial + amount
        }
    }

    private var totalSaved: Decimal {
        savingsGoals.reduce(Decimal.zero) { $0 + $1.currentAmount }
    }

    private var activeRecurringMonthlyEstimate: Decimal {
        let target = homeCurrency.uppercased()
        var total = recurringExpenses.filter(\.isActive).reduce(Decimal.zero) { partial, expense in
            guard expense.currencyCode.uppercased() == target else { return partial }
            switch expense.frequency {
            case .weekly: return partial + expense.amount * Decimal(52) / Decimal(12)
            case .biweekly: return partial + expense.amount * Decimal(26) / Decimal(12)
            case .monthly: return partial + expense.amount
            case .quarterly: return partial + expense.amount / Decimal(3)
            case .yearly: return partial + expense.amount / Decimal(12)
            }
        }
        var rounded = Decimal()
        NSDecimalRound(&rounded, &total, 0, .plain)
        return rounded
    }

    private var weeklyWinText: String? {
        guard isCurrentPeriod else { return nil }
        let calendar = Calendar.current
        let now = Date()
        guard let weekAgo = calendar.date(byAdding: .day, value: -7, to: now),
              let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: now) else {
            return nil
        }
        var thisWeek = Decimal.zero
        var lastWeek = Decimal.zero
        for tx in allTransactions where tx.isCountedInSpending {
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
        let recurringSplit = BudgetCalculations.upcomingRecurringSplit(
            expenses: recurringExpenses,
            in: activePeriod,
            homeCurrency: homeCurrency,
            billsCategoryID: billsRule?.category?.id
        )

        return BudgetCalculations.remainingBillsReserve(
            billsSpent: billsSpent,
            billsBudget: billsBudget,
            upcomingRecurringBills: recurringSplit.billsUpcoming,
            upcomingOtherRecurring: recurringSplit.otherUpcoming
        )
    }

    private var paydaySnapshot: BudgetCalculations.PaydaySnapshot? {
        guard isPaydayModeActive, activePeriod.isCurrent else { return nil }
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
                            todaySpent: spentToday,
                            upcomingBills: upcomingBillsTotal,
                            cap: overallRule?.monthlyLimit ?? .zero,
                            homeCurrency: homeCurrency,
                            paceFraction: paceFraction,
                            paceLabel: paceResult.label,
                            paydayFractions: paydayMarkers,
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
                            subtext: heroSubtext,
                            openReviewsCount: openReviews.count,
                            onOpenReview: { showingReview = true }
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

                        // Weekly Win line slot between hero and pinned categories
                        weeklyWinRow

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
                                            paceFraction: rule.showPacingTick ? paceFraction : nil,
                                            paydayFractions: rule.showPacingTick ? paydayMarkers : []
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .opacity(isUntrackedPeriod ? 0.42 : 1.0)
                            .saturation(isUntrackedPeriod ? 0.2 : 1.0)
                            .allowsHitTesting(!isUntrackedPeriod)
                        }

                        // Compact Savings & Recurring shortcut buttons
                        HStack(spacing: 10) {
                            compactShortcutButton(
                                icon: "target",
                                title: "Savings",
                                value: BudgetCalculations.compactCurrency(totalSaved, code: homeCurrency),
                                subtitle: savingsGoals.count == 1 ? "1 goal" : "\(savingsGoals.count) goals",
                                tint: AppColor.sage
                            ) {
                                showingSavings = true
                            }

                            compactShortcutButton(
                                icon: "arrow.triangle.2.circlepath",
                                title: "Recurring",
                                value: "\(BudgetCalculations.compactCurrency(activeRecurringMonthlyEstimate, code: homeCurrency))/mo",
                                subtitle: "\(recurringExpenses.filter(\.isActive).count) active",
                                tint: AppColor.inkPrimary
                            ) {
                                showingRecurring = true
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
                case .budgetSettings:
                    BudgetSettingsSheet()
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
            .navigationDestination(isPresented: $showingCategories) {
                CategoryBudgetsView(
                    period: activePeriod,
                    homeCurrency: homeCurrency
                )
            }
            .navigationDestination(isPresented: $showingHistory) {
                BudgetHistoryView { selectedOffset in
                    periodOffset = min(0, selectedOffset)
                }
            }
            .navigationDestination(isPresented: $showingReview) {
                ReviewInboxView()
            }
            .navigationDestination(isPresented: $showingSavings) {
                SavingsGoalsView()
            }
            .navigationDestination(isPresented: $showingRecurring) {
                RecurringExpensesView()
            }
        }
    }

    private var weeklyWinRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColor.sage)

            Text(weeklyWinText ?? "Weekly win")
                .font(.footnote.weight(.medium))
                .foregroundStyle(weeklyWinText != nil ? AppColor.inkPrimary : AppColor.inkTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func compactShortcutButton(
        icon: String,
        title: String,
        value: String,
        subtitle: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(AppColor.inset)
                            .frame(width: 32, height: 32)
                        Image(systemName: icon)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(tint)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)
                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkSecondary)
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
        .buttonStyle(.plain)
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
            Text("Home")
                .font(.appScreenTitle)
                .foregroundStyle(AppColor.inkPrimary)

            Spacer()

            Button {
                showingHistory = true
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.body.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                    .frame(width: 42, height: 42)
                    .background(AppColor.surface, in: Circle())
                    .overlay(
                        Circle()
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Budget history")

            Button {
                activeSheet = .budgetSettings
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.body.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                    .frame(width: 42, height: 42)
                    .background(AppColor.surface, in: Circle())
                    .overlay(
                        Circle()
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Budget settings")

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
