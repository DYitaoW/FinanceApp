import Foundation
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Insights tab combining the shared timeframe picker (`Weekly · Monthly · Quarterly · Yearly`,
/// defaulting to last used or `Monthly`), hero summary (with Quick Insight recap),
/// Monthly/Period Pace drill-in, compact Spending Mix donut drill-in, Top Merchants,
/// and Subscriptions & Recurring Radar.
/// Uses cached on-demand fetches instead of live `@Query` arrays so tab switching stays instant.
struct InsightsView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.insightsPaceReferenceKey) private var paceReferenceRaw: String = InsightsCalculations.PaceReference.budgetPace.rawValue
    @AppStorage(AppPreferences.insightsTimeframeKey) private var timeframeRaw: String = InsightsCalculations.Timeframe.monthly.rawValue
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true
    @AppStorage(AppPreferences.cardTrackingEnabledKey) private var cardTrackingEnabled: Bool = false
    @AppStorage(AppPreferences.monthlyIncomeAmountKey) private var monthlyIncomeRaw: String = ""

    @State private var periodOffset: Int
    @State private var activeDestination: InsightsDestination?
    @State private var cached: InsightsSnapshot = .empty
    @State private var hasLoadedOnce: Bool = false
    @State private var isLoading: Bool = true
    @State private var loadedDataVersion: Int = -1
    @State private var refreshNonce: Int = 0
    @State private var showingBudgetSettings: Bool = false
    @State private var isAIAvailable: Bool = AIModelRuntime.cachedIsAvailable
    @State private var scrollViewportWidth: CGFloat = InsightsView.initialWindowWidth()

    private static func initialWindowWidth() -> CGFloat {
        #if canImport(UIKit)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow)
            ?? scenes.flatMap(\.windows).first
        return window?.bounds.width ?? 0
        #else
        return 0
        #endif
    }

    private let isPushedSnapshot: Bool

    private enum InsightsDestination: Hashable {
        case assistant
        case settings
    }

    private struct InsightsSnapshot {
        let summary: InsightsCalculations.PeriodSummary
        let overallBudget: Decimal
        let cumulativeSeries: [InsightsCalculations.DailyCumulativePoint]
        let cutoffBucket: Int
        let categorySlices: [InsightsCalculations.CategorySlice]
        let topMerchantsBySpend: [InsightsCalculations.MerchantStat]
        let topMerchantsByVisits: [InsightsCalculations.MerchantStat]
        let radarItems: [InsightsCalculations.RadarItem]
        let radarMonthlyEstimate: Decimal
        let cardRows: [CardAccountDetector.CardSpendRow]
        let cards: [CardAccount]
        let cashFlow: InsightsFlowCalculations.CashFlowBreakdown
        let streakSummary: InsightsFlowCalculations.StreakSummary

        static let empty = InsightsSnapshot(
            summary: InsightsCalculations.PeriodSummary(
                totalSpent: .zero,
                priorTotal: .zero,
                deltaAmount: .zero,
                deltaPercent: nil,
                dailyAverage: .zero,
                purchaseCount: 0,
                recapLine: "Loading insights…"
            ),
            overallBudget: .zero,
            cumulativeSeries: [],
            cutoffBucket: 1,
            categorySlices: [],
            topMerchantsBySpend: [],
            topMerchantsByVisits: [],
            radarItems: [],
            radarMonthlyEstimate: .zero,
            cardRows: [],
            cards: [],
            cashFlow: .empty,
            streakSummary: .empty
        )
    }

    init(initialPeriodOffset: Int = 0, isPushedSnapshot: Bool = false) {
        _periodOffset = State(initialValue: min(0, initialPeriodOffset))
        self.isPushedSnapshot = isPushedSnapshot
    }

    private var showAssistantMenuItem: Bool {
        aiFeaturesEnabled && isAIAvailable
    }

    private var timeframe: InsightsCalculations.Timeframe {
        if isPushedSnapshot {
            return .monthly
        }
        return InsightsCalculations.Timeframe(rawValue: timeframeRaw) ?? .monthly
    }

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        InsightsCalculations.period(for: timeframe, offset: periodOffset)
    }

    private var paceReference: InsightsCalculations.PaceReference {
        InsightsCalculations.PaceReference(rawValue: paceReferenceRaw) ?? .budgetPace
    }

    private var diskCacheKey: String {
        "\(timeframe.rawValue)|\(periodOffset)|\(homeCurrency)|\(paceReferenceRaw)|\(cardTrackingEnabled)"
    }

    private var cacheKey: String {
        "\(diskCacheKey)|\(monthlyIncomeRaw)|\(refreshNonce)"
    }

    var body: some View {
        if isPushedSnapshot {
            mainScrollContent
                .navigationTitle(activePeriod.label)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
                .task(id: cacheKey) {
                    Task.detached(priority: .utility) {
                        let liveAI = AIModelRuntime.refreshAvailabilityCache()
                        await MainActor.run {
                            if liveAI != isAIAvailable { isAIAvailable = liveAI }
                        }
                    }
                    await loadInsights()
                }
        } else {
            NavigationStack {
                mainScrollContent
                .safeAreaInset(edge: .top, spacing: 0) {
                    TabHeaderView("Insights") {
                        NavigationLink {
                            HistoryView(mode: .insights)
                        } label: {
                            TabHeaderIcon(systemName: "clock.arrow.circlepath")
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .buttonStyle(.plain)
                        .accessibilityLabel("Insights history")

                        Menu {
                            Section("Pace Reference") {
                                ForEach(InsightsCalculations.PaceReference.allCases) { option in
                                    Button {
                                        paceReferenceRaw = option.rawValue
                                    } label: {
                                        if paceReferenceRaw == option.rawValue {
                                            Label(option.displayName, systemImage: "checkmark")
                                        } else {
                                            Text(option.displayName)
                                        }
                                    }
                                }
                            }

                            Section {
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
                        .accessibilityLabel("Insights controls and settings")
                    }
                }
                .background(AppColor.canvas)
                .toolbar(.hidden, for: .navigationBar)
                .onAppear {
                    if loadedDataVersion != AppSummaryCache.currentDataVersion {
                        refreshNonce &+= 1
                    }
                }
                .onChange(of: timeframeRaw) { _, _ in
                    periodOffset = 0
                }
                .task(id: cacheKey) {
                    Task.detached(priority: .utility) {
                        let liveAI = AIModelRuntime.refreshAvailabilityCache()
                        await MainActor.run {
                            if liveAI != isAIAvailable { isAIAvailable = liveAI }
                        }
                    }
                    await loadInsights()
                }
                .navigationDestination(item: $activeDestination) { destination in
                    switch destination {
                    case .assistant:
                        AssistantView(isPushed: true)
                    case .settings:
                        SettingsView()
                    }
                }
                .sheet(isPresented: $showingBudgetSettings, onDismiss: { refreshNonce &+= 1 }) {
                    BudgetSettingsSheet()
                }
            }
        }
    }

    private var mainScrollContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if isLoading && !hasLoadedOnce {
                    InsightsSkeletonContent()
                        .frame(
                            width: scrollViewportWidth > 200 ? max(0, scrollViewportWidth - AppMetrics.screenMargin * 2) : nil,
                            alignment: .leading
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                } else {
                InsightsHeroCard(
                    summary: cached.summary,
                    monthLabel: activePeriod.label,
                    canGoNextMonth: !activePeriod.isCurrent,
                    homeCurrency: homeCurrency,
                    onPreviousMonth: { periodOffset -= 1 },
                    onNextMonth: { periodOffset = min(0, periodOffset + 1) },
                    firstPeriodLabel: timeframe.firstPeriodLabel
                )

                if !isPushedSnapshot {
                    InsightsTimeframePicker(selectionRaw: $timeframeRaw)
                }

                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle(timeframe.paceNavTitle.uppercased())
                    NavigationLink {
                        MonthlyPaceDetailView(initialPeriodOffset: periodOffset)
                    } label: {
                        CumulativeSpendChartCard(
                            points: cached.cumulativeSeries,
                            isCurrentMonth: activePeriod.isCurrent,
                            overallBudget: cached.overallBudget,
                            homeCurrency: homeCurrency,
                            paceReference: paceReference,
                            timeframe: timeframe,
                            cutoffBucketOverride: cached.cutoffBucket,
                            showChevron: true,
                            allowScrubbing: false
                        )
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("SPENDING MIX")
                    NavigationLink {
                        CategorySpendDetailView(initialPeriodOffset: periodOffset)
                    } label: {
                        CategoryPieChartCard(
                            slices: cached.categorySlices,
                            totalSpent: cached.summary.totalSpent,
                            overallBudget: cached.overallBudget,
                            homeCurrency: homeCurrency,
                            style: .compact,
                            showChevron: true
                        )
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
                    .buttonStyle(.plain)
                }

                if cardTrackingEnabled && !cached.cardRows.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle("SPENDING BY CARD")
                        CardBreakdownCard(
                            rows: cached.cardRows,
                            cards: cached.cards,
                            homeCurrency: homeCurrency
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("TOP MERCHANTS")
                    TopMerchantsCard(
                        bySpend: cached.topMerchantsBySpend,
                        byVisits: cached.topMerchantsByVisits,
                        homeCurrency: homeCurrency
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("CASH FLOW")
                    NavigationLink {
                        CashFlowDetailView(initialPeriodOffset: periodOffset)
                    } label: {
                        if cached.cashFlow.periodLabel == activePeriod.label {
                            CashFlowSankeyCard(
                                flow: cached.cashFlow,
                                homeCurrency: homeCurrency,
                                style: .compact,
                                showChevron: true,
                                showIncomeHint: false
                            )
                        } else {
                            SkeletonCard(chartHeight: 190, rows: 0)
                        }
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
                    .buttonStyle(.plain)

                    if cached.cashFlow.periodLabel == activePeriod.label && !cached.cashFlow.hasIncome {
                        Button {
                            showingBudgetSettings = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.caption)
                                Text("Add monthly income in Budget Settings")
                                    .font(.caption.weight(.medium))
                                Spacer()
                            }
                            .foregroundStyle(AppColor.sage)
                            .padding(.horizontal, 6)
                            .padding(.top, 2)
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("STREAKS & MILESTONES")
                    if cached.cashFlow.periodLabel == activePeriod.label {
                        StreaksMilestonesCard(summary: cached.streakSummary)
                    } else {
                        SkeletonCard(chartHeight: nil, rows: 1)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("SUBSCRIPTIONS & RECURRING")
                    InsightsRecurringCard(
                        items: cached.radarItems,
                        monthlyEstimate: cached.radarMonthlyEstimate,
                        homeCurrency: homeCurrency
                    )
                }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
            .animation(.easeOut(duration: 0.2), value: isLoading)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if newWidth > 200 && abs(newWidth - scrollViewportWidth) > 0.5 {
                scrollViewportWidth = newWidth
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
    }

    private func loadInsights() async {
        let tf = timeframe
        let period = activePeriod
        let priorPeriod = InsightsCalculations.period(for: tf, offset: periodOffset - 1)
        let currency = homeCurrency
        let currentVersion = AppSummaryCache.currentDataVersion
        let key = diskCacheKey

        // Hydrate immediately from on-device cache so frame 1 shows real numbers and charts.
        if let stored = AppSummaryCache.loadInsights(key: key) {
            let loadedCards: [CardAccount] = (cardTrackingEnabled && cached.cards.isEmpty)
                ? ((try? modelContext.fetch(FetchDescriptor<CardAccount>(sortBy: [SortDescriptor(\.displayName)]))) ?? [])
                : cached.cards
            cached = InsightsSnapshot(
                summary: stored.summary,
                overallBudget: stored.overallBudget,
                cumulativeSeries: stored.cumulativeSeries,
                cutoffBucket: stored.cutoffBucket,
                categorySlices: stored.categorySlices,
                topMerchantsBySpend: stored.topMerchantsBySpend,
                topMerchantsByVisits: stored.topMerchantsByVisits,
                radarItems: stored.radarItems,
                radarMonthlyEstimate: stored.radarMonthlyEstimate,
                cardRows: stored.cardRows,
                cards: loadedCards,
                cashFlow: cached.cashFlow,
                streakSummary: cached.streakSummary
            )
            hasLoadedOnce = true
            isLoading = false
            if stored.dataVersion == currentVersion && cached.cashFlow.periodLabel == period.label {
                loadedDataVersion = currentVersion
                return
            }
        } else if !hasLoadedOnce {
            isLoading = true
        }

        // Yield briefly so tab switch / push renders the moving skeleton loader immediately
        // before running SwiftData fetch & aggregation.
        try? await Task.sleep(for: .milliseconds(35))
        guard !Task.isCancelled else { return }

        // One-shot fetch avoids live SwiftData observation overhead during tab switches.
        // Scope transactions to the widest window needed (active/prior period, 180-day radar,
        // and 6-month historical pace) instead of scanning the entire database forever.
        let cal = Calendar.current
        let earliestRadar = cal.date(byAdding: .day, value: -190, to: Date()) ?? priorPeriod.start
        let earliestHist = cal.date(byAdding: .month, value: -7, to: period.start) ?? priorPeriod.start
        let lowerBound = min(priorPeriod.start, min(earliestRadar, earliestHist))

        var txDescriptor = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.occurredAt >= lowerBound },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        txDescriptor.fetchLimit = 2500

        let scopedTransactions = (try? modelContext.fetch(txDescriptor)) ?? []
        let budgetRules = (try? modelContext.fetch(FetchDescriptor<BudgetRule>())) ?? []
        let recurringExpenses = (try? modelContext.fetch(FetchDescriptor<RecurringExpense>(sortBy: [SortDescriptor(\.nextDueDate)]))) ?? []

        guard !Task.isCancelled else { return }

        let monthlyBudget = budgetRules.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
        let overallBudget = InsightsCalculations.periodBudget(monthlyBudget: monthlyBudget, timeframe: tf)

        let summary = InsightsCalculations.periodSummary(
            transactions: scopedTransactions,
            period: period,
            priorPeriod: priorPeriod,
            homeCurrency: currency
        )

        let cumulativeSeries = InsightsCalculations.cumulativeSeries(
            transactions: scopedTransactions,
            timeframe: tf,
            periodOffset: periodOffset,
            monthlyBudget: monthlyBudget,
            homeCurrency: currency
        )

        let cutoffBucket = InsightsCalculations.currentBucketNumber(
            timeframe: tf,
            period: period,
            bucketCount: cumulativeSeries.count
        )

        let baseSlices = InsightsCalculations.categorySlices(
            transactions: scopedTransactions,
            rules: budgetRules,
            period: period,
            homeCurrency: currency
        )
        let categorySlices: [InsightsCalculations.CategorySlice] = tf == .monthly ? baseSlices : baseSlices.map { slice in
            let scaledLimit = InsightsCalculations.periodBudget(monthlyBudget: slice.budgetLimit, timeframe: tf)
            return InsightsCalculations.CategorySlice(
                id: slice.id,
                categoryID: slice.categoryID,
                name: slice.name,
                symbolName: slice.symbolName,
                spent: slice.spent,
                budgetLimit: scaledLimit,
                share: slice.share,
                budgetFraction: BudgetCalculations.rawFraction(slice.spent, of: scaledLimit),
                colorIndex: slice.colorIndex
            )
        }

        let topBySpend = InsightsCalculations.topMerchants(
            transactions: scopedTransactions,
            period: period,
            homeCurrency: currency,
            sortByVisits: false,
            limit: 5
        )
        let topByVisits = InsightsCalculations.topMerchants(
            transactions: scopedTransactions,
            period: period,
            homeCurrency: currency,
            sortByVisits: true,
            limit: 5
        )
        let radar = InsightsCalculations.recurringRadar(
            manualExpenses: recurringExpenses,
            transactions: scopedTransactions,
            homeCurrency: currency
        )
        let cards: [CardAccount] = cardTrackingEnabled
            ? ((try? modelContext.fetch(FetchDescriptor<CardAccount>(sortBy: [SortDescriptor(\.displayName)]))) ?? [])
            : []
        let cardRows: [CardAccountDetector.CardSpendRow] = cardTrackingEnabled
            ? CardAccountDetector.spendingRows(
                cards: cards,
                transactions: scopedTransactions,
                period: period,
                homeCurrency: currency,
                includeUnassigned: true
            )
            : []

        let contributions = (try? modelContext.fetch(FetchDescriptor<SavingsContribution>())) ?? []
        let openReviews = ReviewItem.visibleOpenItems(
            from: (try? modelContext.fetch(FetchDescriptor<ReviewItem>(predicate: #Predicate { $0.statusRaw == "open" }))) ?? []
        )
        let configuredIncome = DecimalParser.parseExactDecimal(monthlyIncomeRaw) ?? .zero
        let cashFlow = InsightsFlowCalculations.cashFlow(
            transactions: scopedTransactions,
            recurringExpenses: recurringExpenses,
            contributions: contributions,
            monthlyIncome: configuredIncome,
            period: period,
            timeframe: tf,
            homeCurrency: currency
        )
        let streakSummary = InsightsFlowCalculations.streakSummary(
            transactions: scopedTransactions,
            recurringExpenses: recurringExpenses,
            period: period,
            overallBudget: overallBudget,
            totalSpent: summary.totalSpent,
            savingsAdded: cashFlow.savingsAdded,
            openReviewCount: openReviews.count,
            homeCurrency: currency
        )

        guard !Task.isCancelled else { return }

        cached = InsightsSnapshot(
            summary: summary,
            overallBudget: overallBudget,
            cumulativeSeries: cumulativeSeries,
            cutoffBucket: cutoffBucket,
            categorySlices: categorySlices,
            topMerchantsBySpend: topBySpend,
            topMerchantsByVisits: topByVisits,
            radarItems: radar.items,
            radarMonthlyEstimate: radar.monthlyEstimate,
            cardRows: cardRows,
            cards: cards,
            cashFlow: cashFlow,
            streakSummary: streakSummary
        )
        hasLoadedOnce = true
        isLoading = false
        loadedDataVersion = currentVersion
        AppSummaryCache.saveInsights(
            .init(
                dataVersion: currentVersion,
                cachedAt: Date(),
                summary: summary,
                overallBudget: overallBudget,
                cumulativeSeries: cumulativeSeries,
                cutoffBucket: cutoffBucket,
                categorySlices: categorySlices,
                topMerchantsBySpend: topBySpend,
                topMerchantsByVisits: topByVisits,
                radarItems: radar.items,
                radarMonthlyEstimate: radar.monthlyEstimate,
                cardRows: cardRows
            ),
            for: key
        )
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.appSectionHeader)
            .tracking(0.8)
            .foregroundStyle(AppColor.inkTertiary)
            .padding(.leading, 4)
    }
}

#Preview("Light") {
    InsightsView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    InsightsView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
