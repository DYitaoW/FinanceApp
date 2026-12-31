import AppIntents
import Charts
import SwiftUI
import WidgetKit

// MARK: - Standalone Small (2×2): Compact Overview (Option B v2)

/// Dedicated small 2×2 overview widget featuring:
/// - Top KPI block (period label, fixed black/white serif total, optional Today row)
/// - Centered mid-card budget progress bar (with over-budget vertical Budget guideline)
/// - Hairline divider + split cumulative spend curve (with solid horizontal Budget line
///   and dynamic Y-axis expansion on overspend) beside M–S weekly bar chart
struct CompactOverviewWidget: Widget {
    let kind: String = "CompactOverviewWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: PeriodOverviewWidgetIntent.self,
            provider: KandyConfiguredProvider<PeriodOverviewWidgetIntent>()
        ) { entry in
            CompactOverviewWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.insights)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Compact Overview")
        .description("Small 2×2 overview with period total, today's spend, mid-card budget bar, cumulative curve, and M–S weekly bars.")
        .supportedFamilies([.systemSmall])
    }
}

private struct CompactOverviewWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: PeriodOverviewWidgetIntent

    var body: some View {
        let metrics = ResolvedPeriodMetrics.resolve(snapshot: snapshot, option: config.pacingMode)
        let hide = snapshot.hideAmounts || config.hideAmounts
        let hasCap = metrics.cap > 0
        let isOver = hasCap && metrics.remaining < 0
        let showRemaining = hasCap && config.displayMode == .remaining
        let spentFrac = hasCap ? KandyWidgetFormat.rawRatio(metrics.spent, of: metrics.cap) : 0
        let billsFrac = hasCap ? KandyWidgetFormat.rawRatio(metrics.upcomingBills, of: metrics.cap) : 0
        let mainLabel = showRemaining
            ? "\(metrics.periodLabel.uppercased()) · \(isOver ? "OVER" : "LEFT")"
            : metrics.periodLabel.uppercased()
        let mainAmount = showRemaining ? abs(metrics.remaining) : metrics.spent
        let showBottomCharts = config.showCumulativeGraph || config.showWeeklyChart

        VStack(alignment: .leading, spacing: 0) {
            // Top KPI block
            VStack(alignment: .leading, spacing: 1) {
                Text(mainLabel)
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(KandyWidgetColors.inkTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Text(KandyWidgetFormat.money(mainAmount, code: snapshot.homeCurrency, hidden: hide))
                    .font(.system(size: 23, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .foregroundStyle(KandyWidgetColors.inkPrimary)

                if config.showTodaySpend {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("Today")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(KandyWidgetColors.inkSecondary)
                        Spacer(minLength: 2)
                        Text(KandyWidgetFormat.money(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: hide))
                            .font(.system(size: 13, weight: .semibold, design: .serif))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .foregroundStyle(KandyWidgetColors.inkPrimary)
                    }
                    .padding(.top, 2)
                }
            }

            // Centered mid-card Budget Progress Bar (partway down with breathing room)
            Spacer(minLength: 4)

            if hasCap {
                PeriodPaceBar(
                    spentFraction: spentFrac,
                    billsFraction: billsFrac,
                    paceFraction: metrics.paceFraction,
                    height: 6
                )
            }

            Spacer(minLength: 4)

            // Bottom hairline + Split charts
            if showBottomCharts {
                VStack(spacing: 7) {
                    Divider().overlay(KandyWidgetColors.hairline)

                    HStack(alignment: .bottom, spacing: 7) {
                        if config.showCumulativeGraph {
                            PeriodCumulativeChart(
                                points: metrics.cumulativePoints,
                                referenceCurve: metrics.paceCurve,
                                cap: metrics.cap,
                                totalDays: metrics.daysInPeriod,
                                dotSize: 16
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                        }

                        if config.showCumulativeGraph && config.showWeeklyChart {
                            Rectangle()
                                .fill(KandyWidgetColors.hairline)
                                .frame(width: 1, height: 38)
                                .padding(.bottom, 2)
                        }

                        if config.showWeeklyChart {
                            PeriodWeekBars(
                                days: snapshot.weekDays,
                                maxBarHeight: 26,
                                barWidth: 5,
                                spacing: 2,
                                labelSize: 7.5,
                                emptyColor: KandyWidgetColors.inset
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: 44, alignment: .bottom)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

#Preview("Compact Overview · Small", as: .systemSmall) {
    CompactOverviewWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: PeriodOverviewWidgetIntent())
}
