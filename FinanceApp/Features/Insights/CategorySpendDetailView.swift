import Foundation
import SwiftData
import SwiftUI

/// Subpage opened when tapping the compact Spending by category donut on Insights.
/// Shares the persisted `InsightsTimeframePicker` (`Weekly · Monthly · Quarterly · Yearly`)
/// and shows the full-width expanded donut chart with the Category Breakdown guide underneath.
struct CategorySpendDetailView: View {
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.insightsTimeframeKey) private var timeframeRaw: String = InsightsCalculations.Timeframe.monthly.rawValue

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query private var budgetRules: [BudgetRule]

    @State private var periodOffset: Int

    init(initialPeriodOffset: Int = 0) {
        _periodOffset = State(initialValue: min(0, initialPeriodOffset))
    }

    private var timeframe: InsightsCalculations.Timeframe {
        InsightsCalculations.Timeframe(rawValue: timeframeRaw) ?? .monthly
    }

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        InsightsCalculations.period(for: timeframe, offset: periodOffset)
    }

    private var monthlyBudget: Decimal {
        budgetRules.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
    }

    private var overallBudget: Decimal {
        InsightsCalculations.periodBudget(monthlyBudget: monthlyBudget, timeframe: timeframe)
    }

    private var slices: [InsightsCalculations.CategorySlice] {
        let base = InsightsCalculations.categorySlices(
            transactions: allTransactions,
            rules: budgetRules,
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

    private var totalSpent: Decimal {
        slices.reduce(Decimal.zero) { $0 + $1.spent }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    InlineMonthSwitcher(
                        label: activePeriod.label,
                        canGoNext: !activePeriod.isCurrent,
                        onPrevious: { periodOffset -= 1 },
                        onNext: { periodOffset = min(0, periodOffset + 1) }
                    )

                    Spacer()
                }

                InsightsTimeframePicker(selectionRaw: $timeframeRaw)

                CategoryPieChartCard(
                    slices: slices,
                    totalSpent: totalSpent,
                    overallBudget: overallBudget,
                    homeCurrency: homeCurrency,
                    style: .expanded,
                    transactions: allTransactions,
                    period: activePeriod
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Spending by Category")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: timeframeRaw) { _, _ in
            periodOffset = 0
        }
    }
}

#Preview("Light") {
    NavigationStack {
        CategorySpendDetailView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        CategorySpendDetailView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
