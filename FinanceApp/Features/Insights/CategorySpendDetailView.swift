import Foundation
import SwiftData
import SwiftUI

/// Subpage opened when tapping the compact Spending by category donut on Insights.
/// Enters immediately with a moving skeleton shimmer and computes category slices asynchronously
/// scoped to the active period (no blocking `@Query` during navigation push).
struct CategorySpendDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.insightsTimeframeKey) private var timeframeRaw: String = InsightsCalculations.Timeframe.monthly.rawValue

    @State private var periodOffset: Int
    @State private var isLoading: Bool = true
    @State private var loadedTransactions: [Transaction] = []
    @State private var slices: [InsightsCalculations.CategorySlice] = []
    @State private var overallBudget: Decimal = .zero
    @State private var totalSpent: Decimal = .zero

    init(initialPeriodOffset: Int = 0) {
        _periodOffset = State(initialValue: min(0, initialPeriodOffset))
    }

    private var timeframe: InsightsCalculations.Timeframe {
        InsightsCalculations.Timeframe(rawValue: timeframeRaw) ?? .monthly
    }

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        InsightsCalculations.period(for: timeframe, offset: periodOffset)
    }

    private var loadKey: String {
        "\(timeframeRaw)|\(periodOffset)|\(homeCurrency)"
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

                if isLoading {
                    SkeletonCard(chartHeight: 220, rows: 4)
                        .transition(.opacity)
                } else {
                    CategoryPieChartCard(
                        slices: slices,
                        totalSpent: totalSpent,
                        overallBudget: overallBudget,
                        homeCurrency: homeCurrency,
                        style: .expanded,
                        transactions: loadedTransactions,
                        period: activePeriod
                    )
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
            .animation(.easeOut(duration: 0.2), value: isLoading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Spending by Category")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: timeframeRaw) { _, _ in
            periodOffset = 0
        }
        .task(id: loadKey) {
            await loadData()
        }
    }

    private func loadData() async {
        isLoading = true
        try? await Task.sleep(for: .milliseconds(35))
        guard !Task.isCancelled else { return }

        let tf = timeframe
        let period = activePeriod
        let start = period.start
        let end = period.end
        let currency = homeCurrency

        let txDesc = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.occurredAt >= start && $0.occurredAt < end },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        let scoped = (try? modelContext.fetch(txDesc)) ?? []
        let rules = (try? modelContext.fetch(FetchDescriptor<BudgetRule>())) ?? []
        guard !Task.isCancelled else { return }

        let monthlyBudget = rules.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
        let resolvedBudget = InsightsCalculations.periodBudget(monthlyBudget: monthlyBudget, timeframe: tf)
        let base = InsightsCalculations.categorySlices(
            transactions: scoped,
            rules: rules,
            period: period,
            homeCurrency: currency
        )
        let resolvedSlices: [InsightsCalculations.CategorySlice] = tf == .monthly ? base : base.map { slice in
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

        loadedTransactions = scoped
        slices = resolvedSlices
        overallBudget = resolvedBudget
        totalSpent = resolvedSlices.reduce(Decimal.zero) { $0 + $1.spent }
        isLoading = false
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
