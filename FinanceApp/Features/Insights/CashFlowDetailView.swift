import Foundation
import SwiftData
import SwiftUI

/// Full-width Cash-Flow Breakdown subpage opened by tapping the Sankey card on Insights.
struct CashFlowDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.insightsTimeframeKey) private var timeframeRaw: String = InsightsCalculations.Timeframe.monthly.rawValue
    @AppStorage(AppPreferences.monthlyIncomeAmountKey) private var monthlyIncomeRaw: String = ""

    @State private var periodOffset: Int
    @State private var showingBudgetSettings: Bool = false
    @State private var showingExpandedChart: Bool = false
    @State private var isLoading: Bool = true
    @State private var flow: InsightsFlowCalculations.CashFlowBreakdown = .empty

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
        "\(timeframeRaw)|\(periodOffset)|\(homeCurrency)|\(monthlyIncomeRaw)"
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
                    SkeletonCard(chartHeight: 280, rows: 0)
                    SkeletonCard(chartHeight: nil, rows: 4)
                } else {
                CashFlowSankeyCard(
                    flow: flow,
                    homeCurrency: homeCurrency,
                    style: .expanded,
                    showExpandHint: true,
                    onSetIncome: { showingBudgetSettings = true },
                    onExpand: { showingExpandedChart = true }
                )

                // Exact summary ledger below the diagram
                VStack(spacing: 0) {
                    if flow.hasIncome {
                        summaryRow(
                            title: flow.isConfiguredIncome ? "Income (configured)" : "Income (logged)",
                            amount: flow.incomeTotal,
                            color: CashFlowPalette.income,
                            dotColor: CashFlowPalette.income
                        )
                        Divider().overlay(AppColor.hairline)

                        if flow.deficit > 0 {
                            summaryRow(
                                title: "Extra spend (over income)",
                                amount: flow.deficit,
                                color: CashFlowPalette.extraSpend,
                                dotColor: CashFlowPalette.extraSpend
                            )
                            Divider().overlay(AppColor.hairline)
                        }
                    }

                    summaryRow(
                        title: "Total spend",
                        amount: flow.totalOutflows,
                        color: CashFlowPalette.spend,
                        dotColor: CashFlowPalette.spend
                    )

                    if flow.fixedBills > 0 {
                        Divider().overlay(AppColor.hairline)
                        summaryRow(
                            title: "Fixed",
                            amount: flow.fixedBills,
                            color: CashFlowPalette.fixedBills,
                            dotColor: CashFlowPalette.fixedBills,
                            indentLevel: 1
                        )
                        ForEach(Array(flow.fixedCategories.enumerated()), id: \.element.id) { idx, cat in
                            Divider().overlay(AppColor.hairline)
                            summaryRow(
                                title: cat.name,
                                amount: cat.amount,
                                color: AppColor.inkPrimary,
                                dotColor: CashFlowPalette.fixedColor(at: idx),
                                indentLevel: 2
                            )
                        }
                    }

                    if flow.flexibleTotal > 0 {
                        Divider().overlay(AppColor.hairline)
                        summaryRow(
                            title: "Flexible",
                            amount: flow.flexibleTotal,
                            color: CashFlowPalette.flexible,
                            dotColor: CashFlowPalette.flexible,
                            indentLevel: 1
                        )
                        ForEach(Array(flow.flexibleCategories.enumerated()), id: \.element.id) { idx, cat in
                            Divider().overlay(AppColor.hairline)
                            summaryRow(
                                title: cat.name,
                                amount: cat.amount,
                                color: AppColor.inkPrimary,
                                dotColor: CashFlowPalette.flexibleColor(at: idx),
                                indentLevel: 2
                            )
                        }
                    }

                    if flow.hasIncome && flow.surplus > 0 {
                        Divider().overlay(AppColor.hairline)
                        summaryRow(
                            title: "Saved",
                            amount: flow.surplus,
                            color: CashFlowPalette.saved,
                            dotColor: CashFlowPalette.saved
                        )

                        if flow.savingsAdded > 0 {
                            Divider().overlay(AppColor.hairline)
                            summaryRow(
                                title: "Goals",
                                amount: min(flow.surplus, flow.savingsAdded),
                                color: CashFlowPalette.goals,
                                dotColor: CashFlowPalette.goals,
                                indentLevel: 1
                            )
                            ForEach(Array(flow.savingsGoals.enumerated()), id: \.element.id) { idx, goal in
                                Divider().overlay(AppColor.hairline)
                                summaryRow(
                                    title: goal.name,
                                    amount: goal.amount,
                                    color: AppColor.inkPrimary,
                                    dotColor: CashFlowPalette.goalColor(at: idx),
                                    indentLevel: 2
                                )
                            }
                        }

                        if flow.unallocatedSurplus > 0 {
                            Divider().overlay(AppColor.hairline)
                            summaryRow(
                                title: "Remaining",
                                amount: flow.unallocatedSurplus,
                                color: CashFlowPalette.remaining,
                                dotColor: CashFlowPalette.remaining,
                                indentLevel: 1
                            )
                        }
                    } else if flow.savingsAdded > 0 {
                        Divider().overlay(AppColor.hairline)
                        summaryRow(
                            title: "Goals (from prior balance)",
                            amount: flow.savingsAdded,
                            color: CashFlowPalette.goals,
                            dotColor: CashFlowPalette.goals
                        )
                    }
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
                }
            }
            .padding(AppMetrics.screenMargin)
            .animation(.easeOut(duration: 0.2), value: isLoading)
        }
        .background(AppColor.canvas)
        .navigationTitle("Cash Flow")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingBudgetSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .accessibilityLabel("Edit monthly income and budget")
            }
        }
        .onChange(of: timeframeRaw) { _, _ in
            periodOffset = 0
        }
        .task(id: loadKey) {
            await loadData()
        }
        .sheet(isPresented: $showingBudgetSettings) {
            BudgetSettingsSheet()
        }
        .fullScreenCover(isPresented: $showingExpandedChart) {
            CashFlowZoomView(flow: flow, homeCurrency: homeCurrency)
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
        let monthlyIncome = DecimalParser.parseExactDecimal(monthlyIncomeRaw) ?? .zero

        let txDesc = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.occurredAt >= start && $0.occurredAt < end },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        let scoped = (try? modelContext.fetch(txDesc)) ?? []
        let recurring = (try? modelContext.fetch(FetchDescriptor<RecurringExpense>())) ?? []
        let contribs = (try? modelContext.fetch(FetchDescriptor<SavingsContribution>())) ?? []
        guard !Task.isCancelled else { return }

        flow = InsightsFlowCalculations.cashFlow(
            transactions: scoped,
            recurringExpenses: recurring,
            contributions: contribs,
            monthlyIncome: monthlyIncome,
            period: period,
            timeframe: tf,
            homeCurrency: currency
        )
        isLoading = false
    }

    private func summaryRow(
        title: String,
        amount: Decimal,
        color: Color,
        dotColor: Color? = nil,
        indentLevel: Int = 0
    ) -> some View {
        let isSub = indentLevel > 0
        let leadingPad: CGFloat = indentLevel == 0 ? 14 : (indentLevel == 1 ? 28 : 44)
        return HStack(spacing: 8) {
            if let dotColor {
                Circle()
                    .fill(dotColor)
                    .frame(width: indentLevel == 2 ? 6.5 : 8, height: indentLevel == 2 ? 6.5 : 8)
            }
            Text(title)
                .font(indentLevel == 2 ? .caption : (isSub ? .footnote.weight(.medium) : .subheadline))
                .foregroundStyle(indentLevel == 2 ? AppColor.inkTertiary : AppColor.inkSecondary)
            Spacer()
            Text(formatCurrency(amount, code: homeCurrency))
                .font((indentLevel == 2 ? Font.caption : (isSub ? Font.footnote : Font.subheadline)).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(.leading, leadingPad)
        .padding(.trailing, 14)
        .padding(.vertical, indentLevel == 2 ? 8 : (isSub ? 10 : 12))
    }
}

#Preview("Light") {
    NavigationStack {
        CashFlowDetailView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        CashFlowDetailView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
