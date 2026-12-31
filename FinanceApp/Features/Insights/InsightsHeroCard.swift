import Foundation
import SwiftUI

/// Calm summary hero card for Insights with the shared inline month switcher,
/// period-over-period delta pill, daily average, and the Quick Insight line moved from Home.
struct InsightsHeroCard: View {
    let summary: InsightsCalculations.PeriodSummary
    let monthLabel: String
    let canGoNextMonth: Bool
    let homeCurrency: String
    let onPreviousMonth: () -> Void
    let onNextMonth: () -> Void
    var firstPeriodLabel: String = "First month"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                InlineMonthSwitcher(
                    label: monthLabel,
                    canGoNext: canGoNextMonth,
                    onPrevious: onPreviousMonth,
                    onNext: onNextMonth
                )

                Spacer()

                deltaPill
            }
            .frame(minHeight: 26)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(formatCurrency(summary.totalSpent, code: homeCurrency))
                        .font(.appDisplay(38))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                        .foregroundStyle(AppColor.inkPrimary)

                    Text("Spent")
                        .font(.title3.weight(.regular))
                        .foregroundStyle(AppColor.inkSecondary)

                    Spacer(minLength: 0)
                }

                HStack(spacing: 8) {
                    Text("\(formatCurrency(summary.dailyAverage, code: homeCurrency))/day avg")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)

                    Spacer(minLength: 8)

                    Text(summary.purchaseCount == 1 ? "1 purchase" : "\(summary.purchaseCount) purchases")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }

            Spacer(minLength: 0)

            Divider()
                .overlay(AppColor.hairline)

            // Quick Insight / Recap line moved from Home
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColor.sage)

                Text(summary.recapLine)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 0)
            }
        }
        .padding(AppMetrics.heroPadding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: AppMetrics.heroHeight)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    @ViewBuilder
    private var deltaPill: some View {
        if let pct = summary.deltaPercent {
            let rounded = Int(pct.rounded())
            if rounded < 0 {
                Text("↓ \(abs(rounded))%")
                    .font(.appPill)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.sage)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppColor.sageTint, in: Capsule())
            } else if rounded > 0 {
                Text("↑ \(rounded)%")
                    .font(.appPill)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.budgetOrange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppColor.budgetOrangeTint, in: Capsule())
            } else {
                Text("Flat")
                    .font(.appPill)
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppColor.inset, in: Capsule())
            }
        } else {
            Text(firstPeriodLabel)
                .font(.appPill)
                .foregroundStyle(AppColor.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(AppColor.inset, in: Capsule())
        }
    }
}

#Preview("Light") {
    InsightsHeroCard(
        summary: InsightsCalculations.PeriodSummary(
            totalSpent: 1284,
            priorTotal: 1396,
            deltaAmount: -112,
            deltaPercent: -8.0,
            dailyAverage: 48,
            purchaseCount: 24,
            recapLine: "Spent $42 less than last week"
        ),
        monthLabel: "December",
        canGoNextMonth: false,
        homeCurrency: "USD",
        onPreviousMonth: {},
        onNextMonth: {}
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    InsightsHeroCard(
        summary: InsightsCalculations.PeriodSummary(
            totalSpent: 1520,
            priorTotal: 1350,
            deltaAmount: 170,
            deltaPercent: 12.6,
            dailyAverage: 56,
            purchaseCount: 31,
            recapLine: "Dining is up $64 vs. November."
        ),
        monthLabel: "December",
        canGoNextMonth: false,
        homeCurrency: "USD",
        onPreviousMonth: {},
        onNextMonth: {}
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
