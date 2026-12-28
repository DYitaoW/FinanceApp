import Charts
import Foundation
import SwiftUI

/// Bar chart showing daily spending throughout the month with a dashed daily average line
/// and touch-scrubbing to inspect each day's total.
struct DailySpendChartCard: View {
    let points: [InsightsCalculations.DailyCumulativePoint]
    let isCurrentMonth: Bool
    let homeCurrency: String
    var timeframe: InsightsCalculations.Timeframe = .monthly
    var cutoffBucketOverride: Int? = nil
    var referenceDate: Date = Date()

    @State private var selectedDay: Int?

    private var cutoffDay: Int {
        if let cutoffBucketOverride { return cutoffBucketOverride }
        guard isCurrentMonth else { return points.last?.day ?? 30 }
        return Calendar.current.component(.day, from: referenceDate)
    }

    private var elapsedPoints: [InsightsCalculations.DailyCumulativePoint] {
        if isCurrentMonth {
            let maxLoggedDay = points.last(where: { $0.daySpent > 0 })?.day ?? cutoffDay
            let cap = max(cutoffDay, maxLoggedDay)
            return points.filter { $0.day <= cap }
        }
        return points
    }

    private var nonZeroPoints: [InsightsCalculations.DailyCumulativePoint] {
        elapsedPoints.filter { $0.daySpent > 0 }
    }

    private var selectedPoint: InsightsCalculations.DailyCumulativePoint? {
        guard let selectedDay else { return nil }
        return elapsedPoints.first { $0.day == selectedDay }
    }

    private var dailyAverage: Double {
        guard !elapsedPoints.isEmpty else { return 0 }
        let total = elapsedPoints.reduce(Decimal.zero) { $0 + max(.zero, $1.daySpent) }
        return NSDecimalNumber(decimal: total).doubleValue / Double(elapsedPoints.count)
    }

    private var maxDaySpend: Double {
        let maxBar = nonZeroPoints.map { NSDecimalNumber(decimal: $0.daySpent).doubleValue }.max() ?? 0
        return max(10, max(maxBar, dailyAverage) * 1.18)
    }

    private var lastDayNumber: Int {
        max(2, points.last?.day ?? 30)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    if let active = selectedPoint {
                        Text(bucketDateTitle(for: active))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)

                        Text(active.daySpent > 0 ? BudgetCalculations.compactCurrency(active.daySpent, code: homeCurrency) : "No spend")
                            .font(.appCardAmount)
                            .monospacedDigit()
                            .foregroundStyle(active.daySpent > 0 ? AppColor.inkPrimary : AppColor.inkTertiary)
                    } else {
                        Text(timeframe.bucketTitle)
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)

                        Text(dailyAverage > 0 ? "Avg \(BudgetCalculations.compactCurrency(Decimal(Int(dailyAverage.rounded())), code: homeCurrency))/\(bucketUnit)" : "Tap or drag a bar")
                            .font(.caption)
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                }

                Spacer()

                if selectedPoint == nil, let peak = nonZeroPoints.max(by: { $0.daySpent < $1.daySpent }) {
                    Text("Peak \(BudgetCalculations.compactCurrency(peak.daySpent, code: homeCurrency))")
                        .font(.appPill)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(AppColor.inset, in: Capsule())
                }
            }

            if nonZeroPoints.isEmpty {
                Text("No daily spending recorded yet.")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(.vertical, 16)
            } else {
                Chart {
                    if dailyAverage > 0 {
                        RuleMark(y: .value("Avg", dailyAverage))
                            .foregroundStyle(AppColor.inkTertiary.opacity(0.65))
                            .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                    }

                    ForEach(nonZeroPoints) { point in
                        let isToday = isCurrentMonth && point.day == cutoffDay
                        let isSelected = selectedDay == point.day
                        let baseColor = isToday ? AppColor.todaySpend : AppColor.sage
                        let opacity: Double = {
                            guard selectedDay != nil else { return 1.0 }
                            return isSelected ? 1.0 : 0.35
                        }()

                        BarMark(
                            x: .value("Day", point.day),
                            y: .value("Spent", NSDecimalNumber(decimal: point.daySpent).doubleValue),
                            width: .fixed(barWidth)
                        )
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
                        .foregroundStyle(baseColor.opacity(opacity))
                    }
                }
                .chartXScale(domain: 0.5 ... (Double(lastDayNumber) + 0.5))
                .chartYScale(domain: 0 ... maxDaySpend)
                .chartXSelection(value: $selectedDay)
                .chartXAxis {
                    AxisMarks(values: xAxisTicks) { value in
                        AxisValueLabel {
                            if let d = value.as(Int.self) {
                                Text(xAxisLabel(for: d))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(AppColor.inkTertiary)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(AppColor.hairline)
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text(shortAmount(v))
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkTertiary)
                            }
                        }
                    }
                }
                .frame(height: 170)

                HStack(spacing: 14) {
                    legendChip(color: AppColor.sage, label: timeframe.bucketTitle, dashed: false)
                    if isCurrentMonth {
                        legendChip(color: AppColor.todaySpend, label: currentBucketLegend, dashed: false)
                    }
                    if dailyAverage > 0 {
                        legendChip(color: AppColor.inkTertiary, label: "Avg", dashed: true)
                    }
                    Spacer()
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private var barWidth: CGFloat {
        switch timeframe {
        case .weekly: 18
        case .monthly: 6
        case .quarterly: 12
        case .yearly: 14
        }
    }

    private var bucketUnit: String {
        switch timeframe {
        case .weekly, .monthly: "day"
        case .quarterly: "wk"
        case .yearly: "mo"
        }
    }

    private var currentBucketLegend: String {
        switch timeframe {
        case .weekly, .monthly: "Today"
        case .quarterly: "This wk"
        case .yearly: "This mo"
        }
    }

    private func bucketDateTitle(for point: InsightsCalculations.DailyCumulativePoint) -> String {
        switch timeframe {
        case .weekly, .monthly:
            return point.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        case .quarterly:
            return "Week of \(point.date.formatted(.dateTime.month(.abbreviated).day()))"
        case .yearly:
            return point.date.formatted(.dateTime.month(.wide).year())
        }
    }

    private var xAxisTicks: [Int] {
        switch timeframe {
        case .weekly: return Array(1...max(1, points.count))
        case .monthly: return [1, 8, 15, 22, lastDayNumber]
        case .quarterly: return [1, 4, 7, 10, lastDayNumber]
        case .yearly: return Array(1...max(1, points.count))
        }
    }

    private func xAxisLabel(for index: Int) -> String {
        if let match = points.first(where: { $0.day == index }), !match.shortLabel.isEmpty {
            return match.shortLabel
        }
        return "\(index)"
    }

    private func legendChip(color: Color, label: String, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            if dashed {
                Rectangle()
                    .stroke(color, style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
                    .frame(width: 12, height: 1)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
            }
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppColor.inkSecondary)
        }
    }

    private func shortAmount(_ value: Double) -> String {
        let symbol = BudgetCalculations.currencySymbol(for: homeCurrency)
        if value >= 1000 {
            let k = value / 1000
            return k == floor(k) ? "\(symbol)\(Int(k))k" : String(format: "\(symbol)%.1fk", k)
        }
        return "\(symbol)\(Int(value.rounded()))"
    }
}

#Preview("Light") {
    let base = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
    let sample = (1...28).map { d in
        InsightsCalculations.DailyCumulativePoint(
            day: d,
            date: Calendar.current.date(byAdding: .day, value: d - 1, to: base) ?? base,
            cumulativeSpent: Decimal(d * 35),
            daySpent: d % 4 == 0 ? 112 : (d % 3 == 0 ? 0 : Decimal(15 + (d % 5) * 14)),
            priorCumulative: nil,
            averageCumulative: nil,
            paceTarget: nil
        )
    }
    return DailySpendChartCard(points: sample, isCurrentMonth: true, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let base = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
    let sample = (1...28).map { d in
        InsightsCalculations.DailyCumulativePoint(
            day: d,
            date: Calendar.current.date(byAdding: .day, value: d - 1, to: base) ?? base,
            cumulativeSpent: Decimal(d * 42),
            daySpent: d % 5 == 0 ? 140 : Decimal(24 + (d % 4) * 12),
            priorCumulative: nil,
            averageCumulative: nil,
            paceTarget: nil
        )
    }
    return DailySpendChartCard(points: sample, isCurrentMonth: true, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
