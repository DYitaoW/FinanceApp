import Foundation
import SwiftData
import SwiftUI

/// Subpage opened when tapping the Pace card on Insights.
/// Shares the persisted `InsightsTimeframePicker` (`Weekly · Monthly · Quarterly · Yearly`),
/// includes both Cumulative Spend & bucketed Spend charts, pace reference settings, and prior periods.
struct MonthlyPaceDetailView: View {
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.insightsPaceReferenceKey) private var paceReferenceRaw: String = InsightsCalculations.PaceReference.budgetPace.rawValue
    @AppStorage(AppPreferences.insightsTimeframeKey) private var timeframeRaw: String = InsightsCalculations.Timeframe.monthly.rawValue

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query private var budgetRules: [BudgetRule]

    @State private var periodOffset: Int
    @State private var showingPaceSettings: Bool = false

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

    private var paceReference: InsightsCalculations.PaceReference {
        InsightsCalculations.PaceReference(rawValue: paceReferenceRaw) ?? .budgetPace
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

    private var historyEntries: [MonthlyHistoryBuilder.MonthEntry] {
        if timeframe == .monthly {
            return MonthlyHistoryBuilder.yearSections(
                transactions: allTransactions,
                homeCurrency: homeCurrency,
                includeCurrentMonth: true
            )
            .flatMap(\.months)
        }
        return InsightsCalculations.periodHistoryEntries(
            transactions: allTransactions,
            timeframe: timeframe,
            homeCurrency: homeCurrency
        )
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

                    Text(paceReference.displayName)
                        .font(.appPill)
                        .foregroundStyle(AppColor.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppColor.inset, in: Capsule())
                }

                InsightsTimeframePicker(selectionRaw: $timeframeRaw)

                VStack(alignment: .leading, spacing: 6) {
                        sectionTitle("CUMULATIVE SPEND")
                        CumulativeSpendChartCard(
                            points: cumulativeSeries,
                            isCurrentMonth: activePeriod.isCurrent,
                            overallBudget: overallBudget,
                            homeCurrency: homeCurrency,
                            paceReference: paceReference,
                            timeframe: timeframe,
                            cutoffBucketOverride: cutoffBucket
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle(timeframe.bucketTitle.uppercased())
                        DailySpendChartCard(
                            points: cumulativeSeries,
                            isCurrentMonth: activePeriod.isCurrent,
                            homeCurrency: homeCurrency,
                            timeframe: timeframe,
                            cutoffBucketOverride: cutoffBucket
                        )
                    }

                    if !historyEntries.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            sectionTitle(timeframe.previousSectionTitle)

                            VStack(spacing: 0) {
                                ForEach(Array(historyEntries.enumerated()), id: \.element.id) { idx, entry in
                                    if idx > 0 {
                                        Divider()
                                            .overlay(AppColor.hairline)
                                    }
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            periodOffset = min(0, entry.monthOffset)
                                        }
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(periodRowLabel(for: entry))
                                                    .font(.footnote.weight(entry.monthOffset == periodOffset ? .semibold : .medium))
                                                    .foregroundStyle(entry.monthOffset == periodOffset ? AppColor.sage : AppColor.inkPrimary)

                                                Text(entry.transactionCount == 1 ? "1 purchase" : "\(entry.transactionCount) purchases")
                                                    .font(.caption2)
                                                    .foregroundStyle(AppColor.inkTertiary)
                                            }

                                            Spacer()

                                            Text(BudgetCalculations.compactCurrency(entry.totalSpent, code: homeCurrency))
                                                .font(.footnote.weight(.semibold))
                                                .monospacedDigit()
                                                .foregroundStyle(AppColor.inkPrimary)

                                            if entry.monthOffset == periodOffset {
                                                Image(systemName: "checkmark")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(AppColor.sage)
                                                    .padding(.leading, 4)
                                            }
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 11)
                                        .background(entry.monthOffset == periodOffset ? AppColor.sageTint.opacity(0.45) : Color.clear)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                            .clipped()
                        }
                    }
                }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle(timeframe.paceNavTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingPaceSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .accessibilityLabel("Pace settings")
            }
        }
        .onChange(of: timeframeRaw) { _, _ in
            periodOffset = 0
        }
        .sheet(isPresented: $showingPaceSettings) {
            PaceComparisonSheet(selectionRaw: $paceReferenceRaw)
                .presentationDetents([.height(340)])
                .presentationDragIndicator(.visible)
        }
    }

    private func periodRowLabel(for entry: MonthlyHistoryBuilder.MonthEntry) -> String {
        if timeframe == .monthly {
            return entry.monthStart.formatted(.dateTime.month(.wide).year())
        }
        return InsightsCalculations.period(for: timeframe, offset: entry.monthOffset).label
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.appSectionHeader)
            .tracking(0.8)
            .foregroundStyle(AppColor.inkTertiary)
            .padding(.leading, 4)
    }
}

private struct PaceComparisonSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectionRaw: String

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(InsightsCalculations.PaceReference.allCases.enumerated()), id: \.element.id) { idx, option in
                        if idx > 0 {
                            Divider()
                                .overlay(AppColor.hairline)
                        }
                        let isSelected = (selectionRaw == option.rawValue)
                        Button {
                            selectionRaw = option.rawValue
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.displayName)
                                        .font(.appMerchant)
                                        .foregroundStyle(AppColor.inkPrimary)
                                    Text(option.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(AppColor.inkSecondary)
                                }

                                Spacer()

                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.body)
                                        .foregroundStyle(AppColor.sage)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
                .padding(AppMetrics.screenMargin)

                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppColor.canvas)
            .navigationTitle("Pace Reference")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(AppColor.sage)
                }
            }
        }
    }
}

#Preview("Light") {
    NavigationStack {
        MonthlyPaceDetailView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        MonthlyPaceDetailView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
