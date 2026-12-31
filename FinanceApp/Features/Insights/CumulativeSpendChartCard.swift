import Charts
import Foundation
import SwiftUI

/// Cumulative spending curve showing how spending grows day by day across the month,
/// compared against the user's chosen pace reference (`Budget Pace`, `Previous Month`,
/// `Average Monthly`, or `No Reference`).
struct CumulativeSpendChartCard: View {
    let points: [InsightsCalculations.DailyCumulativePoint]
    let isCurrentMonth: Bool
    let overallBudget: Decimal
    let homeCurrency: String
    var paceReference: InsightsCalculations.PaceReference = .budgetPace
    var timeframe: InsightsCalculations.Timeframe = .monthly
    var cutoffBucketOverride: Int? = nil
    var showChevron: Bool = false
    var allowScrubbing: Bool = true
    var referenceDate: Date = Date()

    @State private var selectedDay: Int?

    private var cutoffDay: Int {
        if let cutoffBucketOverride { return cutoffBucketOverride }
        guard isCurrentMonth else { return points.last?.day ?? 30 }
        return Calendar.current.component(.day, from: referenceDate)
    }

    private var actualPoints: [InsightsCalculations.DailyCumulativePoint] {
        points.filter { $0.day <= cutoffDay }
    }

    private var selectedPoint: InsightsCalculations.DailyCumulativePoint? {
        guard let selectedDay else { return nil }
        return actualPoints.first { $0.day == selectedDay }
    }

    private var latestActual: InsightsCalculations.DailyCumulativePoint? {
        actualPoints.last
    }

    /// Resolves the active comparison reference value for a point, falling back gracefully when missing.
    private var resolvedReference: InsightsCalculations.PaceReference {
        switch paceReference {
        case .budgetPace:
            return overallBudget > 0 ? .budgetPace : (hasPriorSeries ? .previousMonth : .none)
        case .previousMonth:
            return hasPriorSeries ? .previousMonth : .none
        case .historicalAverage:
            return hasAverageSeries ? .historicalAverage : (hasPriorSeries ? .previousMonth : .none)
        case .none:
            return .none
        }
    }

    private var hasPriorSeries: Bool {
        points.contains { $0.priorCumulative != nil }
    }

    private var hasAverageSeries: Bool {
        points.contains { $0.averageCumulative != nil }
    }

    private func referenceValue(for point: InsightsCalculations.DailyCumulativePoint) -> Double? {
        let dec: Decimal? = {
            switch resolvedReference {
            case .budgetPace: point.paceTarget
            case .previousMonth: point.priorCumulative
            case .historicalAverage: point.averageCumulative
            case .none: nil
            }
        }()
        return dec.map { NSDecimalNumber(decimal: $0).doubleValue }
    }

    private var maxChartValue: Double {
        let maxActual = actualPoints.map { NSDecimalNumber(decimal: $0.cumulativeSpent).doubleValue }.max() ?? 0
        let maxRef = points.compactMap { referenceValue(for: $0) }.max() ?? 0
        let budgetVal = overallBudget > 0 ? NSDecimalNumber(decimal: overallBudget).doubleValue : 0
        return max(100, max(max(maxActual, maxRef), budgetVal) * 1.12)
    }

    private var budgetDouble: Double {
        overallBudget > 0 ? NSDecimalNumber(decimal: overallBudget).doubleValue : 0
    }

    private var actualValues: [Double] {
        actualPoints.map { NSDecimalNumber(decimal: $0.cumulativeSpent).doubleValue }
    }

    private var isOverBudget: Bool {
        guard budgetDouble > 0, let maxVal = actualValues.max() else { return false }
        return maxVal > budgetDouble
    }

    private var lineColor: Color {
        guard budgetDouble > 0, let latest = latestActual else { return AppColor.sage }
        return NSDecimalNumber(decimal: latest.cumulativeSpent).doubleValue > budgetDouble
            ? AppColor.budgetRedBright
            : AppColor.sage
    }

    private var cumulativeLineGradient: LinearGradient {
        guard budgetDouble > 0, let maxVal = actualValues.max(), maxVal > budgetDouble else {
            return LinearGradient(colors: [AppColor.sage, AppColor.sage], startPoint: .bottom, endPoint: .top)
        }
        let minVal = actualValues.min() ?? 0
        if minVal >= budgetDouble {
            return LinearGradient(colors: [AppColor.budgetRedBright, AppColor.budgetRedBright], startPoint: .bottom, endPoint: .top)
        }
        let stop = max(0, min(1, (budgetDouble - minVal) / max(0.0001, maxVal - minVal)))
        return LinearGradient(
            stops: [
                .init(color: AppColor.sage, location: 0),
                .init(color: AppColor.sage, location: stop),
                .init(color: AppColor.budgetRedBright, location: stop),
                .init(color: AppColor.budgetRedBright, location: 1)
            ],
            startPoint: .bottom,
            endPoint: .top
        )
    }

    private var cumulativeAreaGradient: LinearGradient {
        guard budgetDouble > 0, let maxVal = actualValues.max(), maxVal > budgetDouble else {
            return LinearGradient(
                colors: [AppColor.sage.opacity(0.24), AppColor.sage.opacity(0.02)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        let stop = max(0, min(1, budgetDouble / max(0.0001, maxVal)))
        return LinearGradient(
            stops: [
                .init(color: AppColor.sage.opacity(0.02), location: 0),
                .init(color: AppColor.sage.opacity(0.22), location: stop),
                .init(color: AppColor.budgetRedBright.opacity(0.24), location: stop),
                .init(color: AppColor.budgetRedBright.opacity(0.34), location: 1)
            ],
            startPoint: .bottom,
            endPoint: .top
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if let active = selectedPoint {
                        Text(active.date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)

                        HStack(spacing: 6) {
                            Text(BudgetCalculations.compactCurrency(active.cumulativeSpent, code: homeCurrency))
                                .font(.appCardAmount)
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkPrimary)

                            if active.daySpent > 0 {
                                Text("+\(BudgetCalculations.compactCurrency(active.daySpent, code: homeCurrency))")
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkSecondary)
                            }
                        }
                    } else {
                        Text("Cumulative spend")
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)

                        Text(legendSubtitle)
                            .font(.caption)
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                }

                Spacer()

                if selectedPoint == nil, let latest = latestActual {
                    Text(BudgetCalculations.compactCurrency(latest.cumulativeSpent, code: homeCurrency))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(lineColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(lineColor.opacity(0.12), in: Capsule())
                }

                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                        .padding(.top, 5)
                }
            }

            if actualPoints.isEmpty {
                Text("No spending data yet this month.")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(.vertical, 20)
            } else {
                chartBody
                    .frame(height: 180)

                HStack(spacing: 14) {
                    legendDot(color: AppColor.sage, label: "Actual spend", dashed: false)
                    if isOverBudget {
                        legendDot(color: AppColor.budgetRedBright, label: "Over budget", dashed: false)
                    }
                    if overallBudget > 0 {
                        legendDot(color: AppColor.inkPrimary.opacity(0.72), label: "Budget", dashed: false)
                    }
                    if resolvedReference != .none {
                        let label: String = {
                            switch resolvedReference {
                            case .budgetPace: "Budget pace"
                            case .previousMonth: timeframe.comparisonWord.capitalized
                            case .historicalAverage: timeframe.averageWord.capitalized
                            case .none: ""
                            }
                        }()
                        legendDot(color: AppColor.inkTertiary, label: label, dashed: true)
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

    @ViewBuilder
    private var chartBody: some View {
        let chart = Chart {
            if overallBudget > 0 {
                let budgetDouble = NSDecimalNumber(decimal: overallBudget).doubleValue
                RuleMark(y: .value("Budget", budgetDouble))
                    .foregroundStyle(AppColor.inkPrimary.opacity(0.72))
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
            }

            if resolvedReference != .none {
                ForEach(points) { point in
                    if let refVal = referenceValue(for: point) {
                        LineMark(
                            x: .value("Day", point.day),
                            y: .value("Reference", refVal),
                            series: .value("Series", "Reference")
                        )
                        .foregroundStyle(AppColor.inkTertiary.opacity(0.65))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                }
            }

            ForEach(actualPoints) { point in
                AreaMark(
                    x: .value("Day", point.day),
                    y: .value("Spent", NSDecimalNumber(decimal: point.cumulativeSpent).doubleValue)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(cumulativeAreaGradient)
            }

            ForEach(actualPoints) { point in
                LineMark(
                    x: .value("Day", point.day),
                    y: .value("Spent", NSDecimalNumber(decimal: point.cumulativeSpent).doubleValue),
                    series: .value("Series", "Spent")
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(cumulativeLineGradient)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }

            if let active = selectedPoint {
                let activeVal = NSDecimalNumber(decimal: active.cumulativeSpent).doubleValue
                let dotColor = (budgetDouble > 0 && activeVal > budgetDouble) ? AppColor.budgetRedBright : AppColor.sage
                RuleMark(x: .value("Selected", active.day))
                    .foregroundStyle(AppColor.hairline)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))

                PointMark(
                    x: .value("Day", active.day),
                    y: .value("Spent", activeVal)
                )
                .foregroundStyle(dotColor)
                .symbolSize(52)
            } else if let latest = latestActual {
                PointMark(
                    x: .value("Day", latest.day),
                    y: .value("Spent", NSDecimalNumber(decimal: latest.cumulativeSpent).doubleValue)
                )
                .foregroundStyle(lineColor)
                .symbolSize(44)
            }
        }
        .chartXScale(domain: 1...max(2, points.last?.day ?? 30))
        .chartYScale(domain: 0...maxChartValue)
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

        if allowScrubbing {
            chart.chartXSelection(value: $selectedDay)
        } else {
            chart
        }
    }

    private var xAxisTicks: [Int] {
        let last = points.last?.day ?? 30
        switch timeframe {
        case .weekly: return Array(1...max(1, points.count))
        case .monthly: return [1, 8, 15, 22, last]
        case .quarterly: return [1, 4, 7, 10, last]
        case .yearly: return Array(1...max(1, points.count))
        }
    }

    private func xAxisLabel(for index: Int) -> String {
        if let match = points.first(where: { $0.day == index }), !match.shortLabel.isEmpty {
            return match.shortLabel
        }
        return "\(index)"
    }

    private var legendSubtitle: String {
        switch resolvedReference {
        case .budgetPace:
            return "Compared to even \(timeframe.displayName.lowercased()) budget pace"
        case .previousMonth:
            return "Compared to \(timeframe.comparisonWord)'s curve"
        case .historicalAverage:
            return "Compared to \(timeframe.averageWord) pace"
        case .none:
            if paceReference != .none && paceReference != resolvedReference {
                return "No prior data yet for \(paceReference.displayName.lowercased())"
            }
            return "Running total through the period"
        }
    }

    private func legendDot(color: Color, label: String, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            if dashed {
                Rectangle()
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    .frame(width: 14, height: 1)
            } else {
                Capsule()
                    .fill(color)
                    .frame(width: 14, height: 3)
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
    let sample = (1...30).map { d in
        InsightsCalculations.DailyCumulativePoint(
            day: d,
            date: Calendar.current.date(byAdding: .day, value: d - 1, to: base) ?? base,
            cumulativeSpent: Decimal(d * 38),
            daySpent: d % 3 == 0 ? 55 : 22,
            priorCumulative: Decimal(d * 44),
            averageCumulative: Decimal(d * 41),
            paceTarget: Decimal(d * 50)
        )
    }
    return CumulativeSpendChartCard(
        points: sample,
        isCurrentMonth: true,
        overallBudget: 1500,
        homeCurrency: "USD",
        paceReference: .historicalAverage,
        showChevron: true
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let base = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
    let sample = (1...30).map { d in
        InsightsCalculations.DailyCumulativePoint(
            day: d,
            date: Calendar.current.date(byAdding: .day, value: d - 1, to: base) ?? base,
            cumulativeSpent: Decimal(d * 58),
            daySpent: 48,
            priorCumulative: Decimal(d * 46),
            averageCumulative: Decimal(d * 49),
            paceTarget: Decimal(d * 50)
        )
    }
    return CumulativeSpendChartCard(
        points: sample,
        isCurrentMonth: true,
        overallBudget: 1500,
        homeCurrency: "USD",
        paceReference: .budgetPace
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
