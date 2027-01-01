import Foundation
import SwiftData
import SwiftUI

/// Locked hybrid Budget tab:
/// - Hero: Bills Reserve segmented bar (Design 3) + `Today` pacing tick (Design 1)
/// - Grid: 2×2 category mini-cards with `Today` pacing ticks (Design 2 + 1)
/// - Savings Goals: full-width slim cards underneath (Design 2)
struct BudgetView: View {
    var onOpenTransactionsDay: ((Date) -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.pacingEnabledKey) private var pacingEnabled: Bool = true
    @AppStorage(AppPreferences.pacingModeKey) private var pacingModeRaw: String = PacingMode.linear.rawValue
    @AppStorage(AppPreferences.paydayEnabledKey) private var paydayEnabled: Bool = false
    @AppStorage(AppPreferences.paydayFrequencyKey) private var paydayFrequencyRaw: String = PaydayFrequency.biweekly.rawValue
    @AppStorage(AppPreferences.paydayAnchorDateKey) private var paydayAnchorTimestamp: Double = Date().timeIntervalSince1970
    @AppStorage(AppPreferences.paydayBudgetAmountKey) private var paydayBudgetRaw: String = ""
    @AppStorage(AppPreferences.pinnedCategoryIDsKey) private var pinnedCategoryIDsRaw: String = ""
    @AppStorage(AppPreferences.surplusAutoSaveEnabledKey) private var surplusAutoSaveEnabled: Bool = false
    @AppStorage(AppPreferences.homeHeroDisplayModeKey) private var heroDisplayMode: String = "remaining"
    @AppStorage(AppPreferences.cardTrackingEnabledKey) private var cardTrackingEnabled: Bool = false

    @Query private var budgetRules: [BudgetRule]

    @Query(sort: \SavingsGoal.sortOrder)
    private var savingsGoals: [SavingsGoal]

    @Query(sort: \RecurringExpense.nextDueDate)
    private var recurringExpenses: [RecurringExpense]

    @Query(filter: #Predicate<ReviewItem> { $0.statusRaw == "open" })
    private var openReviews: [ReviewItem]

    @Query(sort: \Trip.startDate, order: .reverse)
    private var trips: [Trip]

    @Query(sort: \CardAccount.displayName)
    private var cardAccounts: [CardAccount]

    @State private var allTransactions: [Transaction] = []
    @State private var loadedDataVersion: Int = -1
    @State private var loadedPeriodKey: String = ""
    @State private var refreshNonce: Int = 0
    @State private var periodOffset: Int = 0
    @State private var unlockedMonths: Set<String> = AppPreferences.unlockedMonthKeys()
    @State private var activeSheet: ActiveSheet?
    @State private var editingRule: BudgetRule?
    @State private var activeDestination: HomeDestination?
    @State private var isAIAvailable: Bool = AIModelRuntime.cachedIsAvailable

    private enum HomeDestination: Hashable {
        case categories
        case assistant
        case settings
    }

    private var showAssistantMenuItem: Bool {
        aiFeaturesEnabled && isAIAvailable
    }

    private enum ActiveSheet: Identifiable {
        case addExpense(defaultDate: Date)
        case scanReceipt
        case newCategory
        case pinCategories
        case newGoal
        case newTrip
        case surplusSplit
        case budgetSettings

        var id: String {
            switch self {
            case .addExpense(let d): "expense-\(d.timeIntervalSince1970)"
            case .scanReceipt: "scan-receipt"
            case .newCategory: "category"
            case .pinCategories: "pin"
            case .newGoal: "goal"
            case .newTrip: "trip"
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

    private var excludedTrips: [Trip] {
        trips.filter(\.excludeFromMonthlyBudget)
    }

    private var budgetTransactions: [Transaction] {
        guard !excludedTrips.isEmpty else { return allTransactions }
        let names = Trip.normalizedRecurringNames(from: recurringExpenses)
        return allTransactions.filter { tx in
            !excludedTrips.contains { $0.includesTransaction(tx, recurringNames: names) }
        }
    }

    private var totalSpentSelectedPeriod: Decimal {
        BudgetCalculations.spendingTotal(
            transactions: budgetTransactions,
            in: activePeriod,
            homeCurrency: homeCurrency
        )
    }

    private var spentToday: Decimal {
        guard isCurrentPeriod else { return .zero }
        let calendar = Calendar.current
        let now = Date()
        return budgetTransactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending, calendar.isDate(tx.occurredAt, inSameDayAs: now) else { return partial }
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
            return partial + amount
        }
    }

    private var totalSaved: Decimal {
        savingsGoals.reduce(Decimal.zero) { $0 + $1.currentAmount }
    }

    private var totalSavingsTarget: Decimal {
        savingsGoals.reduce(Decimal.zero) { $0 + $1.targetAmount }
    }

    private var topSavingsGoals: [SavingsGoal] {
        let prioritized = savingsGoals.sorted { lhs, rhs in
            if lhs.isReached != rhs.isReached {
                return !lhs.isReached
            }
            return lhs.sortOrder < rhs.sortOrder
        }
        return Array(prioritized.prefix(2))
    }

    private var nextRecurringSummary: String {
        let now = Date()
        if let upcoming = recurringExpenses.filter({ $0.isActive && $0.nextDueDate >= now }).first {
            return "Next: \(upcoming.name) · \(upcoming.nextDueDate.formatted(.dateTime.month(.abbreviated).day()))"
        }
        let activeCount = recurringExpenses.filter(\.isActive).count
        return activeCount == 0 ? "None Detected" : (activeCount == 1 ? "1 active" : "\(activeCount) active")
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

    private var cardSpendRows: [CardAccountDetector.CardSpendRow] {
        CardAccountDetector.spendingRows(
            cards: cardAccounts,
            transactions: allTransactions,
            period: activePeriod,
            homeCurrency: homeCurrency
        )
    }

    private var comingUpItems: [RecurringExpense] {
        BudgetCalculations.upcomingRecurringItems(expenses: recurringExpenses, limit: 3, daysAhead: 30)
    }

    private var billsEstimateRemaining: Decimal {
        let billsSpent = BudgetCalculations.spendingTotal(
            transactions: allTransactions,
            in: activePeriod,
            homeCurrency: homeCurrency,
            categoryID: billsRule?.category?.id
        )
        let billsBudget = billsRule?.monthlyLimit ?? .zero
        return billsBudget > 0 ? max(.zero, billsBudget - billsSpent) : .zero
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
            return "\(formatCurrency(-snap.remaining, code: homeCurrency)) over"
        }
        return "\(formatCurrency(snap.remaining, code: homeCurrency)) left"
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
        // Single-pass metrics for the active period so Menu opens and tab switches
        // never re-scan all 14 months of SwiftData transactions 10+ times per frame.
        let period = activePeriod
        let excluded = excludedTrips
        let periodTxs: [Transaction] = allTransactions.filter {
            $0.verificationState != .mergedArchive
                && $0.verificationState != .discarded
                && $0.occurredAt >= period.start
                && $0.occurredAt < period.end
        }
        let calendar = Calendar.current
        let now = Date()
        var spentByCategory: [UUID: Decimal] = [:]
        var periodTotal = Decimal.zero
        var todayTotal = Decimal.zero
        let recurringNames = Trip.normalizedRecurringNames(from: recurringExpenses)
        for tx in periodTxs where tx.isCountedInSpending {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            for alloc in tx.categoryAllocations(in: homeCurrency) {
                if let catID = alloc.categoryID {
                    spentByCategory[catID, default: .zero] += alloc.amount
                }
            }
            let isExcluded = !excluded.isEmpty && excluded.contains { $0.includesTransaction(tx, recurringNames: recurringNames) }
            if !isExcluded {
                periodTotal += amt
                if period.isCurrent && calendar.isDate(tx.occurredAt, inSameDayAs: now) {
                    todayTotal += amt
                }
            }
        }

        let billsCatID = billsRule?.category?.id
        let billsSpent = billsCatID.map { spentByCategory[$0] ?? .zero } ?? .zero
        let billsBudget = billsRule?.monthlyLimit ?? .zero
        let recurringSplit = BudgetCalculations.upcomingRecurringSplit(
            expenses: recurringExpenses,
            in: period,
            homeCurrency: homeCurrency,
            billsCategoryID: billsCatID
        )
        let upcomingBills = BudgetCalculations.remainingBillsReserve(
            billsSpent: billsSpent,
            billsBudget: billsBudget,
            upcomingRecurringBills: recurringSplit.billsUpcoming,
            upcomingOtherRecurring: recurringSplit.otherUpcoming
        )
        let resolvedPace = BudgetCalculations.paceResult(
            enabled: pacingEnabled,
            mode: activePacingMode,
            period: period,
            transactions: allTransactions,
            cap: overallRule?.monthlyLimit ?? .zero,
            billsTotal: billsSpent + upcomingBills,
            homeCurrency: homeCurrency
        )
        let resolvedPayday = paydaySnapshot
        let resolvedPerDayLeft: Decimal? = resolvedPayday?.perDayLeft ?? {
            guard let cap = overallRule?.monthlyLimit, cap > 0 else { return nil }
            return BudgetCalculations.estimatedPerDayLeft(
                flexibleLeft: cap - periodTotal - upcomingBills,
                daysRemaining: period.daysRemaining
            )
        }()
        let resolvedCardRows = cardTrackingEnabled
            ? CardAccountDetector.spendingRows(
                cards: cardAccounts,
                transactions: periodTxs,
                period: period,
                homeCurrency: homeCurrency
            )
            : []

        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                        BudgetHeroCard(
                            spent: periodTotal,
                            todaySpent: todayTotal,
                            upcomingBills: upcomingBills,
                            cap: overallRule?.monthlyLimit ?? .zero,
                            homeCurrency: homeCurrency,
                            paceFraction: resolvedPace.fraction,
                            paceLabel: resolvedPace.label,
                            paydayFractions: paydayMarkers,
                            isCurrentMonth: isCurrentPeriod,
                            perDayLeft: resolvedPerDayLeft,
                            showCategoriesHint: true,
                            monthLabel: period.label,
                            canGoNextMonth: !isCurrentPeriod,
                            onPreviousMonth: { periodOffset -= 1 },
                            onNextMonth: { periodOffset = min(0, periodOffset + 1) },
                            onOpenCategories: {
                                if !isUntrackedPeriod {
                                    activeDestination = .categories
                                }
                            },
                            headlineOverride: heroHeadlineOverride,
                            isHeadlineOver: resolvedPayday?.isOver,
                            subtext: heroSubtext,
                            displaySpent: heroDisplayMode == "spent"
                        )
                        .opacity(isUntrackedPeriod ? 0.55 : 1.0)
                        .saturation(isUntrackedPeriod ? 0.25 : 1.0)

                        let visibleReviewCount = ReviewItem.visibleOpenItems(from: openReviews).count
                        if visibleReviewCount > 0 {
                            NavigationLink {
                                ReviewInboxView()
                            } label: {
                                NeedsReviewBanner(count: visibleReviewCount)
                            }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .buttonStyle(.plain)
                        }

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

                        if isCurrentPeriod {
                            VStack(alignment: .leading, spacing: 6) {
                                sectionTitle("CALENDAR")

                                WeeklySpendStripView(
                                    transactions: allTransactions,
                                    homeCurrency: homeCurrency,
                                    recurringExpenses: recurringExpenses,
                                    showFullCalendarLink: true,
                                    onOpenDay: onOpenTransactionsDay
                                )
                            }
                        }

                        if !pinnedCategoryRules.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                sectionTitle("PINNED")

                                LazyVGrid(
                                    columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                    spacing: 10
                                ) {
                                    ForEach(pinnedCategoryRules) { rule in
                                        let spent: Decimal = rule.category.map { spentByCategory[$0.id] ?? .zero } ?? .zero

                                        NavigationLink {
                                            CategoryTransactionsView(
                                                category: rule.category,
                                                categoryName: rule.category?.name ?? "Other",
                                                symbolName: rule.category?.symbolName ?? "tag",
                                                budgetLimit: rule.monthlyLimit,
                                                period: period,
                                                homeCurrency: homeCurrency,
                                                rule: rule
                                            )
                                        } label: {
                                            CategoryBudgetCard(
                                                name: rule.category?.name ?? "Other",
                                                symbolName: rule.category?.symbolName ?? "tag",
                                                spent: spent,
                                                limit: rule.monthlyLimit,
                                                homeCurrency: homeCurrency,
                                                paceFraction: rule.showPacingTick ? resolvedPace.fraction : nil,
                                                paydayFractions: rule.showPacingTick ? paydayMarkers : []
                                            )
                                        }
                                        .navigationLinkIndicatorVisibility(.hidden)
                                        .buttonStyle(.plain)
                                    }
                                }
                                .opacity(isUntrackedPeriod ? 0.42 : 1.0)
                                .saturation(isUntrackedPeriod ? 0.2 : 1.0)
                                .allowsHitTesting(!isUntrackedPeriod)
                            }
                        }

                        // Compact Savings (with top 2 goals) & Recurring (with integrated Coming up) cards
                        VStack(alignment: .leading, spacing: 6) {
                            sectionTitle("SAVINGS & RECURRING")

                            HStack(alignment: .top, spacing: 10) {
                                savingsShortcutButton
                                recurringShortcutButton
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        if cardTrackingEnabled {
                            VStack(alignment: .leading, spacing: 6) {
                                sectionTitle("CARDS & ACCOUNTS")

                                NavigationLink {
                                    CardsAccountsView()
                                } label: {
                                    CardBreakdownCard(
                                        rows: resolvedCardRows,
                                        cards: cardAccounts,
                                        homeCurrency: homeCurrency,
                                        allowsRowNavigation: false,
                                        footerText: "Manage & group"
                                    )
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                                .buttonStyle(.plain)
                            }
                        }

                        if !trips.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                sectionTitle("TRIPS")

                                VStack(spacing: 10) {
                                    ForEach(trips) { trip in
                                        let stats = tripStats(for: trip)
                                        NavigationLink {
                                            TripDetailView(trip: trip)
                                        } label: {
                                            TripCard(
                                                trip: trip,
                                                spent: stats.spent,
                                                transactionCount: stats.count,
                                                homeCurrency: homeCurrency
                                            )
                                        }
                                        .navigationLinkIndicatorVisibility(.hidden)
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.screenMargin)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppColor.canvas)
                .safeAreaInset(edge: .top, spacing: 0) {
                    header
                }
            .background(AppColor.canvas)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                if loadedDataVersion != AppSummaryCache.currentDataVersion || loadedPeriodKey != activePeriod.key {
                    refreshNonce &+= 1
                }
            }
            .task(id: "\(activePeriod.key)|\(pacingModeRaw)|\(trips.count)|\(refreshNonce)") {
                let liveAI = AIModelRuntime.refreshAvailabilityCache()
                if liveAI != isAIAvailable {
                    isAIAvailable = liveAI
                }
                loadHomeTransactions()
            }
            .sheet(item: $activeSheet, onDismiss: { refreshNonce &+= 1 }) { sheet in
                switch sheet {
                case .addExpense(let defaultDate):
                    AddExpenseSheet(defaultDate: defaultDate, homeCurrency: homeCurrency)
                case .scanReceipt:
                    ReceiptScannerSheet(homeCurrency: homeCurrency)
                case .newCategory:
                    NewCategorySheet(homeCurrency: homeCurrency)
                case .pinCategories:
                    PinCategoriesSheet()
                case .newGoal:
                    AddGoalSheet(homeCurrency: homeCurrency)
                case .newTrip:
                    AddTripSheet(homeCurrency: homeCurrency)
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
            .navigationDestination(item: $activeDestination) { destination in
                switch destination {
                case .categories:
                    CategoryBudgetsView(
                        period: activePeriod,
                        homeCurrency: homeCurrency
                    )
                case .assistant:
                    AssistantView(isPushed: true)
                case .settings:
                    SettingsView()
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.appSectionHeader)
            .tracking(0.8)
            .foregroundStyle(AppColor.inkTertiary)
            .padding(.leading, 4)
    }

    private var savingsShortcutButton: some View {
        NavigationLink {
            SavingsGoalsView()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Text("Savings")
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)

                    Spacer()

                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(AppColor.inset)
                            .frame(width: 30, height: 30)
                        Image(systemName: "target")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                }

                if topSavingsGoals.isEmpty {
                    Text("No goals yet")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(topSavingsGoals) { goal in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Text(goal.name)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(AppColor.inkPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text("\(BudgetCalculations.compactCurrency(goal.currentAmount, code: homeCurrency))/\(BudgetCalculations.compactCurrency(goal.targetAmount, code: homeCurrency))")
                                        .font(.system(size: 10, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(AppColor.inkSecondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }

                                PacingBarView(
                                    spentFraction: BudgetCalculations.ratio(goal.currentAmount, of: goal.targetAmount),
                                    useThresholds: false,
                                    barHeight: 5
                                )
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                HStack {
                    if savingsGoals.count > 2 {
                        Text("+\(savingsGoals.count - 2) more")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
    }

    private var recurringShortcutButton: some View {
        NavigationLink {
            RecurringExpensesView()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Text("Recurring")
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)

                    Spacer()

                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(AppColor.inset)
                            .frame(width: 30, height: 30)
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("\(BudgetCalculations.compactCurrency(activeRecurringMonthlyEstimate, code: homeCurrency))/mo")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)

                    Divider().overlay(AppColor.hairline)

                    Text("COMING UP")
                        .font(.system(size: 8.5, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(AppColor.inkTertiary)

                    if comingUpItems.isEmpty {
                        if billsEstimateRemaining > 0 {
                            HStack(spacing: 4) {
                                Text("Bills est.")
                                    .font(.caption2)
                                    .foregroundStyle(AppColor.inkSecondary)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(BudgetCalculations.compactCurrency(billsEstimateRemaining, code: homeCurrency))
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkPrimary)
                            }
                        } else {
                            Text("None Detected")
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(comingUpItems.prefix(2)) { expense in
                                HStack(spacing: 4) {
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(expense.name)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(AppColor.inkPrimary)
                                            .lineLimit(1)
                                        Text(expense.nextDueDate.formatted(.dateTime.month(.abbreviated).day()))
                                            .font(.system(size: 9, weight: .regular))
                                            .foregroundStyle(AppColor.inkTertiary)
                                    }
                                    Spacer(minLength: 2)
                                    Text(BudgetCalculations.compactCurrency(expense.amount, code: expense.currencyCode))
                                        .font(.system(size: 10, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(AppColor.inkSecondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                HStack {
                    if comingUpItems.count > 2 {
                        Text("+\(comingUpItems.count - 2) more")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
    }

    private func loadHomeTransactions() {
        let cal = Calendar.current
        let period = activePeriod
        let earliestPace = cal.date(byAdding: .month, value: -7, to: period.start) ?? period.start
        let earliestTrip = trips.map(\.rangeStart).min()
        let lowerBound = min(earliestPace, earliestTrip ?? earliestPace)

        var desc = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.occurredAt >= lowerBound },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        desc.fetchLimit = 2500
        allTransactions = (try? modelContext.fetch(desc)) ?? []
        loadedDataVersion = AppSummaryCache.currentDataVersion
        loadedPeriodKey = period.key
    }

    private func tripStats(for trip: Trip) -> (spent: Decimal, count: Int) {
        let names = Trip.normalizedRecurringNames(from: recurringExpenses)
        var spent = Decimal.zero
        var count = 0
        for tx in allTransactions where trip.includesTransaction(tx, recurringNames: names) {
            spent += tx.signedSpendingAmount(in: homeCurrency) ?? .zero
            count += 1
        }
        return (spent, count)
    }

    private func recentTransactions(for categoryID: UUID?) -> [Transaction] {
        guard let categoryID else { return [] }
        return allTransactions.filter {
            $0.isCountedInSpending
                && $0.matchesCategory(id: categoryID)
                && $0.occurredAt >= activePeriod.start
                && $0.occurredAt < activePeriod.end
        }
    }

    private var header: some View {
        TabHeaderView("Home") {
            NavigationLink {
                HistoryView(mode: .home)
            } label: {
                TabHeaderIcon(systemName: "clock.arrow.circlepath")
            }
            .navigationLinkIndicatorVisibility(.hidden)
            .buttonStyle(.plain)
            .accessibilityLabel("Budget history")

            Menu {
                Section {
                    Button("Add Expense", systemImage: "plus.circle") {
                        activeSheet = .addExpense(defaultDate: Date())
                    }
                    Button("Scan Receipt", systemImage: "doc.text.viewfinder") {
                        activeSheet = .scanReceipt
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
                    Button("New Trip", systemImage: "airplane") {
                        activeSheet = .newTrip
                    }
                }

                Section {
                    Button("Budget Settings", systemImage: "slider.horizontal.3") {
                        activeSheet = .budgetSettings
                    }
                    if showAssistantMenuItem {
                        Button("Assistant", systemImage: "dog") {
                            activeDestination = .assistant
                        }
                    }
                    Button("Settings", systemImage: "gearshape") {
                        activeDestination = .settings
                    }
                }
            } label: {
                TabHeaderIcon(systemName: "slider.horizontal.3")
            }
            .menuOrder(.fixed)
            .accessibilityLabel("Home controls and settings")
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
