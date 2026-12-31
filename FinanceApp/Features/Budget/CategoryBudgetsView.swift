import Foundation
import SwiftData
import SwiftUI

/// Submenu screen opened by tapping the main Budget hero card.
/// Combines Concept C (top-right `···` menu, `Sort` + `Edit` header controls, subtle pencil glyphs)
/// with Concept A (floating bottom thumb dock for `Edit Cap` and `+ Add`),
/// and hides the global tab bar until returning to the main Budget screen.
struct CategoryBudgetsView: View {
    enum SortMode: String, CaseIterable, Identifiable {
        case defaultOrder = "Default"
        case mostSpent = "Most spent"
        case highestPercent = "Highest %"
        case name = "Name"

        var id: String { rawValue }
    }

    private enum ActiveSheet: Identifiable {
        case addExpense
        case newCategory
        case budgetSettings

        var id: String {
            switch self {
            case .addExpense: "expense"
            case .newCategory: "category"
            case .budgetSettings: "settings"
            }
        }
    }

    @Environment(\.modelContext) private var modelContext

    let period: BudgetCalculations.BudgetPeriod
    let homeCurrency: String

    @AppStorage(AppPreferences.pacingEnabledKey) private var pacingEnabled: Bool = true
    @AppStorage(AppPreferences.pacingModeKey) private var pacingModeRaw: String = PacingMode.linear.rawValue
    @AppStorage(AppPreferences.paydayEnabledKey) private var paydayEnabled: Bool = false
    @AppStorage(AppPreferences.paydayFrequencyKey) private var paydayFrequencyRaw: String = PaydayFrequency.biweekly.rawValue
    @AppStorage(AppPreferences.paydayAnchorDateKey) private var paydayAnchorTimestamp: Double = Date().timeIntervalSince1970
    @AppStorage(AppPreferences.paydayBudgetAmountKey) private var paydayBudgetRaw: String = ""
    @AppStorage(AppPreferences.homeHeroDisplayModeKey) private var heroDisplayMode: String = "remaining"

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query private var budgetRules: [BudgetRule]

    @Query(sort: \RecurringExpense.nextDueDate)
    private var recurringExpenses: [RecurringExpense]

    @State private var sortMode: SortMode = .defaultOrder
    @State private var isEditing: Bool = false
    @State private var editingRule: BudgetRule?
    @State private var activeSheet: ActiveSheet?

    private var overallRule: BudgetRule? {
        budgetRules.first(where: \.isOverallCap)
    }

    private var nonOtherAllocated: Decimal {
        BudgetCalculations.nonOtherAllocatedTotal(rules: budgetRules)
    }

    private var allocationOverage: Decimal {
        guard let cap = overallRule?.monthlyLimit, cap > 0, nonOtherAllocated > cap else { return .zero }
        return nonOtherAllocated - cap
    }

    private var billsRule: BudgetRule? {
        budgetRules.first { !$0.isOverallCap && $0.category?.name == "Bills & Utilities" }
    }

    private var spentByCategoryID: [UUID: Decimal] {
        var totals: [UUID: Decimal] = [:]
        for tx in allTransactions where tx.isCountedInSpending {
            guard tx.occurredAt >= period.start && tx.occurredAt < period.end else { continue }
            guard let catID = tx.category?.id,
                  let amount = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            totals[catID, default: .zero] += amount
        }
        return totals
    }

    private var sortedCategoryRules: [BudgetRule] {
        let spentMap = spentByCategoryID
        let filtered = budgetRules.filter { !$0.isOverallCap && $0.category != nil }

        return filtered.sorted { lhs, rhs in
            let lID = lhs.category?.id
            let rID = rhs.category?.id
            let lSpent = lID.flatMap { spentMap[$0] } ?? .zero
            let rSpent = rID.flatMap { spentMap[$0] } ?? .zero

            switch sortMode {
            case .defaultOrder:
                let lhsHasCap = lhs.monthlyLimit > 0
                let rhsHasCap = rhs.monthlyLimit > 0
                if lhsHasCap != rhsHasCap {
                    return lhsHasCap
                }
                return (lhs.category?.sortOrder ?? 99) < (rhs.category?.sortOrder ?? 99)

            case .mostSpent:
                if lSpent != rSpent {
                    return lSpent > rSpent
                }
                return (lhs.category?.name ?? "") < (rhs.category?.name ?? "")

            case .highestPercent:
                let lFrac = lhs.monthlyLimit > 0 ? BudgetCalculations.rawFraction(lSpent, of: lhs.monthlyLimit) : -1
                let rFrac = rhs.monthlyLimit > 0 ? BudgetCalculations.rawFraction(rSpent, of: rhs.monthlyLimit) : -1
                if lFrac != rFrac {
                    return lFrac > rFrac
                }
                return lSpent > rSpent

            case .name:
                return (lhs.category?.name ?? "") < (rhs.category?.name ?? "")
            }
        }
    }

    private var totalSpent: Decimal {
        BudgetCalculations.spendingTotal(
            transactions: allTransactions,
            in: period,
            homeCurrency: homeCurrency
        )
    }

    private var spentToday: Decimal {
        guard period.isCurrent else { return .zero }
        let calendar = Calendar.current
        let now = Date()
        return allTransactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending, calendar.isDate(tx.occurredAt, inSameDayAs: now) else { return partial }
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
            return partial + amount
        }
    }

    private var upcomingBillsTotal: Decimal {
        let billsSpent: Decimal
        if let billsID = billsRule?.category?.id {
            billsSpent = spentByCategoryID[billsID] ?? .zero
        } else {
            billsSpent = .zero
        }
        let billsBudget = billsRule?.monthlyLimit ?? .zero
        let recurringSplit = BudgetCalculations.upcomingRecurringSplit(
            expenses: recurringExpenses,
            in: period,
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

    private var perDayLeft: Decimal? {
        guard let cap = overallRule?.monthlyLimit, cap > 0 else { return nil }
        return BudgetCalculations.estimatedPerDayLeft(
            flexibleLeft: cap - totalSpent - upcomingBillsTotal,
            daysRemaining: period.daysRemaining
        )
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

    private var paceResult: BudgetCalculations.PaceResult {
        let billsSpent: Decimal = billsRule?.category.map { spentByCategoryID[$0.id] ?? .zero } ?? .zero
        return BudgetCalculations.paceResult(
            enabled: pacingEnabled,
            mode: activePacingMode,
            period: period,
            transactions: allTransactions,
            cap: overallRule?.monthlyLimit ?? .zero,
            billsTotal: billsSpent + upcomingBillsTotal,
            homeCurrency: homeCurrency
        )
    }

    private var paydayMarkers: [Double] {
        guard isPaydayModeActive else { return [] }
        let freq = PaydayFrequency(rawValue: paydayFrequencyRaw) ?? .biweekly
        return BudgetCalculations.paydayFractions(
            in: period,
            frequency: freq,
            anchorDate: Date(timeIntervalSince1970: paydayAnchorTimestamp)
        )
    }

    private var nextPaydayDate: Date? {
        guard isPaydayModeActive, period.isCurrent else { return nil }
        let freq = PaydayFrequency(rawValue: paydayFrequencyRaw) ?? .biweekly
        return BudgetCalculations.nextPayday(
            frequency: freq,
            anchorDate: Date(timeIntervalSince1970: paydayAnchorTimestamp)
        )
    }

    private var paydaySnapshot: BudgetCalculations.PaydaySnapshot? {
        guard isPaydayModeActive, period.isCurrent else { return nil }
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
            return "Monthly: \(BudgetCalculations.compactCurrency(totalSpent, code: homeCurrency)) spent"
        }
        let monthlyLeft = cap - totalSpent - upcomingBillsTotal
        if monthlyLeft < 0 {
            return "Monthly: \(BudgetCalculations.compactCurrency(-monthlyLeft, code: homeCurrency)) over \(BudgetCalculations.compactCurrency(cap, code: homeCurrency))"
        }
        return "Monthly: \(BudgetCalculations.compactCurrency(monthlyLeft, code: homeCurrency)) of \(BudgetCalculations.compactCurrency(cap, code: homeCurrency))"
    }

    var body: some View {
        let spentMap = spentByCategoryID

        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    BudgetHeroCard(
                        spent: totalSpent,
                        todaySpent: spentToday,
                        upcomingBills: upcomingBillsTotal,
                        cap: overallRule?.monthlyLimit ?? .zero,
                        homeCurrency: homeCurrency,
                        paceFraction: paceResult.fraction,
                        paceLabel: paceResult.label,
                        paydayFractions: paydayMarkers,
                        isCurrentMonth: period.isCurrent,
                        perDayLeft: paydaySnapshot?.perDayLeft ?? perDayLeft,
                        headlineOverride: heroHeadlineOverride,
                        isHeadlineOver: paydaySnapshot?.isOver,
                        subtext: heroSubtext,
                        displaySpent: heroDisplayMode == "spent"
                    )

                    if allocationOverage > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Categories total \(BudgetCalculations.compactCurrency(nonOtherAllocated, code: homeCurrency)) (\(BudgetCalculations.compactCurrency(allocationOverage, code: homeCurrency)) over budget). Lower a category or raise your overall budget.")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkPrimary)

                            Button("Set Budget to \(BudgetCalculations.compactCurrency(nonOtherAllocated, code: homeCurrency))") {
                                if let overallRule {
                                    overallRule.monthlyLimit = nonOtherAllocated
                                    overallRule.updatedAt = Date()
                                    BudgetCalculations.reconcileOtherBudget(overallCap: nonOtherAllocated, rules: budgetRules)
                                    try? modelContext.save()
                                }
                            }
                            .font(.appPill)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(AppColor.budgetOrange, in: Capsule())
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColor.budgetOrangeTint, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text("CATEGORIES")
                                .font(.appSectionHeader)
                                .tracking(0.8)
                                .foregroundStyle(AppColor.inkTertiary)

                            Spacer()

                            Menu {
                                ForEach(SortMode.allCases) { option in
                                    Button {
                                        sortMode = option
                                    } label: {
                                        if sortMode == option {
                                            Label(option.rawValue, systemImage: "checkmark")
                                        } else {
                                            Text(option.rawValue)
                                        }
                                    }
                                }
                            } label: {
                                Label(sortMode == .defaultOrder ? "Sort" : sortMode.rawValue, systemImage: "arrow.up.arrow.down")
                                    .font(.appPill)
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(AppColor.surface, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                                    )
                            }

                            Button {
                                isEditing.toggle()
                            } label: {
                                Text(isEditing ? "Done" : "Edit")
                                    .font(.appPill)
                                    .foregroundStyle(isEditing ? .white : AppColor.sage)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5)
                                    .background(isEditing ? AppColor.sage : AppColor.sageTint, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 2)

                        if sortedCategoryRules.isEmpty {
                            Text("No category limits yet")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(AppMetrics.cardPadding)
                                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                                )
                        } else {
                            LazyVGrid(
                                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                spacing: 10
                            ) {
                                ForEach(sortedCategoryRules) { rule in
                                    let spent: Decimal = rule.category.map { spentMap[$0.id] ?? .zero } ?? .zero
                                    Button {
                                        editingRule = rule
                                    } label: {
                                        CategoryBudgetCard(
                                            name: rule.category?.name ?? "Other",
                                            symbolName: rule.category?.symbolName ?? "tag",
                                            spent: spent,
                                            limit: rule.monthlyLimit,
                                            homeCurrency: homeCurrency,
                                            paceFraction: rule.showPacingTick ? paceResult.fraction : nil,
                                            paydayFractions: rule.showPacingTick ? paydayMarkers : [],
                                            showEditGlyph: false,
                                            isEditing: isEditing
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, AppMetrics.screenMargin)
                .padding(.top, AppMetrics.screenMargin)
                .padding(.bottom, 96)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppColor.canvas)

            thumbDock
                .padding(.bottom, 21)
        }
        .ignoresSafeArea(edges: .bottom)
        .background(AppColor.canvas)
        .navigationTitle(period.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("New category", systemImage: "square.grid.2x2") {
                        activeSheet = .newCategory
                    }
                    if let billsRule {
                        Button("Edit bills estimate", systemImage: "bolt") {
                            editingRule = billsRule
                        }
                    }
                    Button("Budget settings", systemImage: "slider.horizontal.3") {
                        activeSheet = .budgetSettings
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.inkPrimary)
                        .frame(width: 30, height: 30)
                }
                .accessibilityLabel("Budget settings")
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .addExpense:
                AddExpenseSheet(defaultDate: Date(), homeCurrency: homeCurrency)
            case .newCategory:
                NewCategorySheet(homeCurrency: homeCurrency)
            case .budgetSettings:
                BudgetSettingsSheet()
            }
        }
        .sheet(item: $editingRule) { rule in
            let catID = rule.category?.id
            let spent = catID.flatMap { spentMap[$0] } ?? .zero
            EditCategoryBudgetSheet(
                rule: rule,
                spent: spent,
                recentTransactions: recentTransactions(for: catID),
                homeCurrency: homeCurrency,
                paceFraction: paceResult.fraction
            )
        }
    }

    private var thumbDock: some View {
        HStack(spacing: 8) {
            Button {
                activeSheet = .budgetSettings
            } label: {
                Label("Edit Cap", systemImage: "pencil")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                    .padding(.horizontal, 24)
                    .frame(height: 50)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                activeSheet = .addExpense
            } label: {
                Label("Add", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 30)
                    .frame(height: 50)
                    .background(AppColor.sage, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(6)
        .frame(height: 62)
        .glassEffect(.regular.interactive(), in: Capsule())
        .shadow(color: Color.black.opacity(0.08), radius: 16, x: 0, y: 8)
    }

    private func recentTransactions(for categoryID: UUID?) -> [Transaction] {
        guard let categoryID else { return [] }
        return allTransactions.filter {
            $0.isCountedInSpending
                && $0.category?.id == categoryID
                && $0.occurredAt >= period.start
                && $0.occurredAt < period.end
        }
    }
}

#Preview("Light") {
    NavigationStack {
        CategoryBudgetsView(
            period: BudgetCalculations.currentCalendarPeriod(),
            homeCurrency: "USD"
        )
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        CategoryBudgetsView(
            period: BudgetCalculations.currentCalendarPeriod(),
            homeCurrency: "USD"
        )
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
