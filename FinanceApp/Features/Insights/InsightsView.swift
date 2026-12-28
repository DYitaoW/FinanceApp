import Foundation
import SwiftData
import SwiftUI

/// Insights tab combining the shared timeframe picker (`Weekly · Monthly · Quarterly · Yearly`,
/// defaulting to last used or `Monthly`), hero summary (with Quick Insight recap),
/// Monthly/Period Pace drill-in, compact Spending Mix donut drill-in, Top Merchants,
/// and Subscriptions & Recurring Radar.
struct InsightsView: View {
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.insightsPaceReferenceKey) private var paceReferenceRaw: String = InsightsCalculations.PaceReference.budgetPace.rawValue
    @AppStorage(AppPreferences.insightsTimeframeKey) private var timeframeRaw: String = InsightsCalculations.Timeframe.monthly.rawValue

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query private var budgetRules: [BudgetRule]

    @Query(sort: \RecurringExpense.nextDueDate)
    private var recurringExpenses: [RecurringExpense]

    @State private var periodOffset: Int = 0

    private var timeframe: InsightsCalculations.Timeframe {
        InsightsCalculations.Timeframe(rawValue: timeframeRaw) ?? .monthly
    }

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        InsightsCalculations.period(for: timeframe, offset: periodOffset)
    }

    private var priorPeriod: BudgetCalculations.BudgetPeriod {
        InsightsCalculations.period(for: timeframe, offset: periodOffset - 1)
    }

    private var monthlyBudget: Decimal {
        budgetRules.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
    }

    private var overallBudget: Decimal {
        InsightsCalculations.periodBudget(monthlyBudget: monthlyBudget, timeframe: timeframe)
    }

    private var paceReference: InsightsCalculations.PaceReference {
        InsightsCalculations.PaceReference(rawValue: paceReferenceRaw) ?? .budgetPace
    }

    private var summary: InsightsCalculations.PeriodSummary {
        InsightsCalculations.periodSummary(
            transactions: allTransactions,
            period: activePeriod,
            priorPeriod: priorPeriod,
            homeCurrency: homeCurrency
        )
    }

    private var cumulativeSeries: [InsightsCalculations.DailyCumulativePoint] {
        InsightsCalculations.cumulativeSeries(
            transactions: allTransactions,
            timeframe: timeframe,
            periodOffset: periodOffset,
            monthlyBudget: monthlyBudget,
            homeCurrency: homeCurrency
        )
    }

    private var cutoffBucket: Int {
        InsightsCalculations.currentBucketNumber(
            timeframe: timeframe,
            period: activePeriod,
            bucketCount: cumulativeSeries.count
        )
    }

    private var scaledRules: [BudgetRule] {
        budgetRules
    }

    private var categorySlices: [InsightsCalculations.CategorySlice] {
        let base = InsightsCalculations.categorySlices(
            transactions: allTransactions,
            rules: scaledRules,
            period: activePeriod,
            homeCurrency: homeCurrency
        )
        guard timeframe != .monthly else { return base }
        return base.map { slice in
            let scaledLimit = InsightsCalculations.periodBudget(monthlyBudget: slice.budgetLimit, timeframe: timeframe)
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
    }

    private var topMerchantsBySpend: [InsightsCalculations.MerchantStat] {
        InsightsCalculations.topMerchants(
            transactions: allTransactions,
            period: activePeriod,
            homeCurrency: homeCurrency,
            sortByVisits: false,
            limit: 5
        )
    }

    private var topMerchantsByVisits: [InsightsCalculations.MerchantStat] {
        InsightsCalculations.topMerchants(
            transactions: allTransactions,
            period: activePeriod,
            homeCurrency: homeCurrency,
            sortByVisits: true,
            limit: 5
        )
    }

    private var radar: (items: [InsightsCalculations.RadarItem], monthlyEstimate: Decimal) {
        InsightsCalculations.recurringRadar(
            manualExpenses: recurringExpenses,
            transactions: allTransactions,
            homeCurrency: homeCurrency
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabHeaderView("Insights") {
                    TabHeaderSettingsButton()
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        InsightsHeroCard(
                            summary: summary,
                            monthLabel: activePeriod.label,
                            canGoNextMonth: !activePeriod.isCurrent,
                            homeCurrency: homeCurrency,
                            onPreviousMonth: { periodOffset -= 1 },
                            onNextMonth: { periodOffset = min(0, periodOffset + 1) },
                            firstPeriodLabel: timeframe.firstPeriodLabel
                        )

                        InsightsTimeframePicker(selectionRaw: $timeframeRaw)

                        VStack(alignment: .leading, spacing: 6) {
                            sectionTitle(timeframe.paceNavTitle.uppercased())
                            NavigationLink {
                                MonthlyPaceDetailView(initialPeriodOffset: periodOffset)
                            } label: {
                                CumulativeSpendChartCard(
                                    points: cumulativeSeries,
                                    isCurrentMonth: activePeriod.isCurrent,
                                    overallBudget: overallBudget,
                                    homeCurrency: homeCurrency,
                                    paceReference: paceReference,
                                    timeframe: timeframe,
                                    cutoffBucketOverride: cutoffBucket,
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
                                    slices: categorySlices,
                                    totalSpent: summary.totalSpent,
                                    overallBudget: overallBudget,
                                    homeCurrency: homeCurrency,
                                    style: .compact,
                                    showChevron: true
                                )
                            }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .buttonStyle(.plain)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            sectionTitle("TOP MERCHANTS")
                            TopMerchantsCard(
                                bySpend: topMerchantsBySpend,
                                byVisits: topMerchantsByVisits,
                                homeCurrency: homeCurrency
                            )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            sectionTitle("SUBSCRIPTIONS & RECURRING")
                            InsightsRecurringCard(
                                items: radar.items,
                                monthlyEstimate: radar.monthlyEstimate,
                                homeCurrency: homeCurrency
                            )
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
            .onChange(of: timeframeRaw) { _, _ in
                periodOffset = 0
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
