import AppIntents
import Charts
import SwiftUI
import WidgetKit

// MARK: - Multi-Family: Period Overview (Layout A Medium · Layout C Large)

struct PeriodOverviewWidget: Widget {
    let kind: String = "PeriodOverviewWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: PeriodOverviewWidgetIntent.self,
            provider: KandyConfiguredProvider<PeriodOverviewWidgetIntent>()
        ) { entry in
            PeriodOverviewWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.insights)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Period Overview")
        .description("Total period spend, today's spend, budget bar, cumulative graph, and weekly chart with custom pacing.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct ResolvedPeriodMetrics {
    let periodLabel: String
    let cap: Decimal
    let spent: Decimal
    let upcomingBills: Decimal
    let remaining: Decimal
    let perDayLeft: Decimal?
    let paceFraction: Double?
    let paceLabel: String?
    let daysInPeriod: Int
    let cumulativePoints: [KandyWidgetSnapshot.CumulativePoint]
    let paceCurve: [KandyWidgetSnapshot.CumulativePoint]
    let isPaydayCycle: Bool

    static func resolve(snapshot: KandyWidgetSnapshot, option: WidgetPacingOption) -> ResolvedPeriodMetrics {
        let modeKey: String? = {
            switch option {
            case .appDefault:
                return snapshot.pacingEnabled ? snapshot.defaultPacingModeRaw : nil
            case .off:
                return nil
            default:
                return option.rawValue
            }
        }()

        let pacingData = modeKey.flatMap { snapshot.pacingOptions[$0] }
        let isPayday = (modeKey == "payday") && (pacingData?.periodCap != nil)

        let cap = isPayday ? (pacingData?.periodCap ?? snapshot.cap) : snapshot.cap
        let spent = isPayday ? (pacingData?.periodSpent ?? snapshot.spent) : snapshot.spent
        let upcomingBills = isPayday ? (pacingData?.periodUpcomingBills ?? .zero) : snapshot.upcomingBills
        let remaining = isPayday ? (pacingData?.periodRemaining ?? (cap - spent)) : snapshot.remaining
        let perDayLeft = isPayday ? pacingData?.periodPerDayLeft : snapshot.perDayLeft
        let label = isPayday ? (pacingData?.periodLabel ?? snapshot.monthLabel) : snapshot.monthLabel
        let days = max(2, (isPayday ? pacingData?.periodDays : nil) ?? snapshot.daysInMonth)
        let actualCurve = (isPayday ? pacingData?.periodCumulative : nil) ?? snapshot.cumulativePoints

        let fallbackPaceCurve: [KandyWidgetSnapshot.CumulativePoint] = {
            guard cap > 0, modeKey != nil else { return [] }
            return [
                .init(day: 1, cumulative: .zero),
                .init(day: days, cumulative: cap)
            ]
        }()
        let refCurve: [KandyWidgetSnapshot.CumulativePoint] = {
            guard modeKey != nil else { return [] }
            if let curve = pacingData?.curve, !curve.isEmpty {
                return curve
            }
            return fallbackPaceCurve
        }()

        let fraction: Double? = modeKey == nil ? nil : (pacingData?.fraction ?? snapshot.paceFraction)
        return ResolvedPeriodMetrics(
            periodLabel: label,
            cap: cap,
            spent: spent,
            upcomingBills: upcomingBills,
            remaining: remaining,
            perDayLeft: perDayLeft,
            paceFraction: fraction,
            paceLabel: modeKey == nil ? nil : (pacingData?.label ?? "Today"),
            daysInPeriod: days,
            cumulativePoints: actualCurve,
            paceCurve: refCurve,
            isPaydayCycle: isPayday
        )
    }
}

private struct PeriodOverviewWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: KandyWidgetSnapshot
    let config: PeriodOverviewWidgetIntent

    var body: some View {
        let metrics = ResolvedPeriodMetrics.resolve(snapshot: snapshot, option: config.pacingMode)
        let hide = snapshot.hideAmounts || config.hideAmounts

        if family == .systemLarge {
            PeriodOverviewLargeView(snapshot: snapshot, metrics: metrics, config: config, hide: hide)
        } else if family == .systemSmall {
            PeriodOverviewSmallView(snapshot: snapshot, metrics: metrics, config: config, hide: hide)
        } else {
            PeriodOverviewMediumView(snapshot: snapshot, metrics: metrics, config: config, hide: hide)
        }
    }
}

// MARK: - Layout A (Compact): Small (2×2) Stacked

private struct PeriodOverviewSmallView: View {
    let snapshot: KandyWidgetSnapshot
    let metrics: ResolvedPeriodMetrics
    let config: PeriodOverviewWidgetIntent
    let hide: Bool

    var body: some View {
        let hasCap = metrics.cap > 0
        let isOver = hasCap && metrics.remaining < 0
        let showRemaining = hasCap && config.displayMode == .remaining
        let mainLabel = showRemaining ? (isOver ? "OVER" : "LEFT") : metrics.periodLabel.uppercased()
        let mainAmount = showRemaining ? abs(metrics.remaining) : metrics.spent

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(mainLabel)
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(KandyWidgetColors.inkTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(KandyWidgetFormat.money(mainAmount, code: snapshot.homeCurrency, hidden: hide))
                        .font(.system(size: 20, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .foregroundStyle(KandyWidgetColors.inkPrimary)
                }

                Spacer(minLength: 2)

                if config.showTodaySpend {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("DAY")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(0.5)
                            .foregroundStyle(KandyWidgetColors.inkTertiary)
                        Text(KandyWidgetFormat.money(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: hide))
                            .font(.system(size: 16, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                            .foregroundStyle(KandyWidgetColors.inkPrimary)
                    }
                }
            }

            if config.showCumulativeGraph {
                PeriodCumulativeChart(
                    points: metrics.cumulativePoints,
                    referenceCurve: metrics.paceCurve,
                    cap: metrics.cap,
                    totalDays: metrics.daysInPeriod
                )
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(KandyWidgetColors.inset, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            } else {
                Spacer(minLength: 0)
            }

            if config.showWeeklyChart {
                PeriodWeekBars(days: snapshot.weekDays, maxBarHeight: 24, barWidth: 7)
                    .frame(height: 36, alignment: .bottom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Layout A: Medium (4×2) Stacked Header + Split Charts

private struct PeriodOverviewMediumView: View {
    let snapshot: KandyWidgetSnapshot
    let metrics: ResolvedPeriodMetrics
    let config: PeriodOverviewWidgetIntent
    let hide: Bool

    var body: some View {
        let hasCap = metrics.cap > 0
        let isOver = hasCap && metrics.remaining < 0
        let showRemaining = hasCap && config.displayMode == .remaining
        let spentFrac = hasCap ? KandyWidgetFormat.rawRatio(metrics.spent, of: metrics.cap) : 0
        let billsFrac = hasCap ? KandyWidgetFormat.rawRatio(metrics.upcomingBills, of: metrics.cap) : 0
        let headerText = showRemaining ? "\(metrics.periodLabel.uppercased()) · \(isOver ? "OVER" : "LEFT")" : metrics.periodLabel.uppercased()
        let heroAmount = showRemaining ? abs(metrics.remaining) : metrics.spent

        VStack(alignment: .leading, spacing: 6) {
            // Top Header Row: Total + Today
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(headerText)
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(KandyWidgetColors.inkTertiary)
                        .lineLimit(1)

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(KandyWidgetFormat.money(heroAmount, code: snapshot.homeCurrency, hidden: hide))
                            .font(.system(size: 25, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .foregroundStyle(KandyWidgetColors.inkPrimary)

                        if hasCap {
                            Text(showRemaining
                                 ? (isOver ? "over" : "left")
                                 : "\(KandyWidgetFormat.money(abs(metrics.remaining), code: snapshot.homeCurrency, hidden: hide)) \(isOver ? "over" : "left")")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(KandyWidgetColors.inkSecondary)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                if config.showTodaySpend {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("TODAY")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(KandyWidgetColors.inkTertiary)
                        Text(KandyWidgetFormat.money(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: hide))
                            .font(.system(size: 21, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .foregroundStyle(KandyWidgetColors.inkPrimary)
                    }
                }
            }

            // Full-width Budget Progress Bar
            PeriodPaceBar(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: metrics.paceFraction, height: 7)

            // Bottom split charts
            if config.showCumulativeGraph || config.showWeeklyChart {
                HStack(alignment: .bottom, spacing: 10) {
                    if config.showCumulativeGraph {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Text("CUMULATIVE")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .tracking(0.5)
                                    .foregroundStyle(KandyWidgetColors.inkTertiary)
                                if let paceLabel = metrics.paceLabel {
                                    Text("· \(paceLabel.uppercased())")
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundStyle(KandyWidgetColors.inkSecondary)
                                        .lineLimit(1)
                                }
                            }
                            PeriodCumulativeChart(
                                points: metrics.cumulativePoints,
                                referenceCurve: metrics.paceCurve,
                                cap: metrics.cap,
                                totalDays: metrics.daysInPeriod
                            )
                            .frame(height: 50)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if config.showCumulativeGraph && config.showWeeklyChart {
                        Divider().overlay(KandyWidgetColors.hairline)
                    }

                    if config.showWeeklyChart {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("THIS WEEK")
                                .font(.system(size: 8.5, weight: .semibold))
                                .tracking(0.5)
                                .foregroundStyle(KandyWidgetColors.inkTertiary)
                            PeriodWeekBars(days: snapshot.weekDays, maxBarHeight: 36, barWidth: 9)
                                .frame(height: 50, alignment: .bottom)
                        }
                        .frame(width: config.showCumulativeGraph ? 124 : nil)
                        .frame(maxWidth: config.showCumulativeGraph ? 124 : .infinity)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Layout C: Large (4×4) Full-Width Charts

private struct PeriodOverviewLargeView: View {
    let snapshot: KandyWidgetSnapshot
    let metrics: ResolvedPeriodMetrics
    let config: PeriodOverviewWidgetIntent
    let hide: Bool

    var body: some View {
        let hasCap = metrics.cap > 0
        let isOver = hasCap && metrics.remaining < 0
        let showRemaining = hasCap && config.displayMode == .remaining
        let spentFrac = hasCap ? KandyWidgetFormat.rawRatio(metrics.spent, of: metrics.cap) : 0
        let billsFrac = hasCap ? KandyWidgetFormat.rawRatio(metrics.upcomingBills, of: metrics.cap) : 0
        let weekTotal = snapshot.weekDays.reduce(Decimal.zero) { $0 + $1.amount }
        let headerText = showRemaining ? "\(metrics.periodLabel.uppercased()) · \(isOver ? "OVER" : "LEFT")" : metrics.periodLabel.uppercased()
        let heroAmount = showRemaining ? abs(metrics.remaining) : metrics.spent

        VStack(alignment: .leading, spacing: 10) {
            // Hero row
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headerText)
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.7)
                        .foregroundStyle(KandyWidgetColors.inkTertiary)
                        .lineLimit(1)

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(KandyWidgetFormat.money(heroAmount, code: snapshot.homeCurrency, hidden: hide))
                            .font(.system(size: 32, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .foregroundStyle(KandyWidgetColors.inkPrimary)

                        if showRemaining {
                            Text(isOver ? "over" : "left")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(KandyWidgetColors.inkSecondary)
                        }
                    }
                }

                Spacer(minLength: 4)

                if config.showTodaySpend {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("TODAY")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.7)
                            .foregroundStyle(KandyWidgetColors.inkTertiary)
                        Text(KandyWidgetFormat.money(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: hide))
                            .font(.system(size: 24, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .lineLimit(1)
                            .foregroundStyle(KandyWidgetColors.inkPrimary)
                    }
                }
            }

            // Full-width Budget Bar + Summary Row
            VStack(spacing: 4) {
                PeriodPaceBar(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: metrics.paceFraction, height: 9)

                HStack {
                    if hasCap {
                        let baseSummary = showRemaining
                            ? "\(KandyWidgetFormat.money(metrics.spent, code: snapshot.homeCurrency, hidden: hide)) / \(KandyWidgetFormat.money(metrics.cap, code: snapshot.homeCurrency, hidden: hide))"
                            : "\(KandyWidgetFormat.money(abs(metrics.remaining), code: snapshot.homeCurrency, hidden: hide)) \(isOver ? "over" : "left") of \(KandyWidgetFormat.money(metrics.cap, code: snapshot.homeCurrency, hidden: hide))"
                        Text(metrics.upcomingBills > 0
                             ? "\(baseSummary) · bills \(KandyWidgetFormat.money(metrics.upcomingBills, code: snapshot.homeCurrency, hidden: hide))"
                             : baseSummary)
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(KandyWidgetColors.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if let perDay = metrics.perDayLeft, !isOver {
                        Text("\(KandyWidgetFormat.money(perDay, code: snapshot.homeCurrency, hidden: hide))/d")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KandyWidgetColors.inkPrimary)
                    }
                }
            }

            // Cumulative Spend Card
            if config.showCumulativeGraph {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(metrics.paceLabel.map { "CUMULATIVE · \($0.uppercased()) PACE" } ?? "CUMULATIVE SPEND")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(KandyWidgetColors.inkTertiary)
                            .lineLimit(1)
                        Spacer()
                        if config.showPriorMonthDelta, !metrics.isPaydayCycle, let pct = snapshot.priorMonthDeltaPercent {
                            let rounded = Int(pct.rounded())
                            Text(rounded < 0 ? "↓ \(abs(rounded))% vs \(snapshot.priorMonthLabel)" : (rounded > 0 ? "↑ \(rounded)% vs \(snapshot.priorMonthLabel)" : "Flat vs \(snapshot.priorMonthLabel)"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(rounded > 0 ? KandyWidgetColors.budgetOrange : KandyWidgetColors.sage)
                        }
                    }

                    PeriodCumulativeChart(
                        points: metrics.cumulativePoints,
                        referenceCurve: metrics.paceCurve,
                        cap: metrics.cap,
                        totalDays: metrics.daysInPeriod
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(11)
                .frame(maxWidth: .infinity, minHeight: 92)
                .background(KandyWidgetColors.inset, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }

            // Weekly Spend Card
            if config.showWeeklyChart {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("WEEKLY SPEND")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(KandyWidgetColors.inkTertiary)
                        Spacer()
                        Text("\(KandyWidgetFormat.money(weekTotal, code: snapshot.homeCurrency, hidden: hide)) total")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KandyWidgetColors.inkPrimary)
                    }

                    PeriodWeekBars(days: snapshot.weekDays, maxBarHeight: 46, barWidth: 14)
                        .frame(height: 60, alignment: .bottom)
                }
                .padding(11)
                .frame(maxWidth: .infinity)
                .background(KandyWidgetColors.inset, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Subcomponents

struct PeriodPaceBar: View {
    let spentFraction: Double
    let billsFraction: Double
    let paceFraction: Double?
    var height: CGFloat = 8

    var body: some View {
        let safeSpent = spentFraction.isFinite ? max(0, spentFraction) : 0
        let safeBills = billsFraction.isFinite ? max(0, billsFraction) : 0
        let totalRaw = safeSpent + safeBills
        let isOverBudget = totalRaw > 1.001
        let scale = isOverBudget ? totalRaw : 1.0

        GeometryReader { geo in
            let w = max(0, geo.size.width)
            let budgetX = isOverBudget ? w * (1.0 / scale) : w
            let spentW = min(w, w * (safeSpent / scale))
            let billsW = min(max(0, w - spentW), w * (safeBills / scale))
            ZStack(alignment: .leading) {
                Capsule().fill(KandyWidgetColors.inset)
                HStack(spacing: 0) {
                    if isOverBudget {
                        Rectangle()
                            .fill(KandyWidgetColors.budgetRed.opacity(0.62))
                            .frame(width: min(spentW, budgetX))
                        if spentW > budgetX {
                            Rectangle()
                                .fill(KandyWidgetColors.budgetRedBright)
                                .frame(width: max(0, spentW - budgetX))
                        }
                        if billsW > 0 {
                            Rectangle()
                                .fill(KandyWidgetColors.reserve)
                                .frame(width: billsW)
                        }
                    } else {
                        Rectangle()
                            .fill(KandyWidgetColors.budgetStatusColor(forFraction: totalRaw))
                            .frame(width: spentW)
                        Rectangle()
                            .fill(KandyWidgetColors.reserve)
                            .frame(width: billsW)
                    }
                }
                .clipShape(Capsule())

                if let pace = paceFraction, pace > 0.03, pace < 0.97 {
                    let paceX = w * (pace / scale)
                    KandyDottedVerticalLine()
                        .stroke(
                            KandyWidgetColors.inkPrimary.opacity(0.75),
                            style: StrokeStyle(lineWidth: 1.75, lineCap: .round, dash: [2, 2.5])
                        )
                        .frame(width: 2, height: height + 4)
                        .offset(x: max(0, min(max(0, w - 2), paceX - 1)))
                }

                if isOverBudget {
                    let safeBudgetX = max(0, min(max(0, w - 2), budgetX - 1))
                    Rectangle()
                        .fill(KandyWidgetColors.surface)
                        .frame(width: 3, height: height + 4)
                        .offset(x: max(0, safeBudgetX - 0.5))
                    Rectangle()
                        .fill(KandyWidgetColors.inkPrimary)
                        .frame(width: 1.75, height: height + 4)
                        .offset(x: safeBudgetX)
                }
            }
        }
        .frame(height: height)
    }
}

struct PeriodCumulativeChart: View {
    let points: [KandyWidgetSnapshot.CumulativePoint]
    let referenceCurve: [KandyWidgetSnapshot.CumulativePoint]
    let cap: Decimal
    let totalDays: Int
    var dotSize: CGFloat = 24

    var body: some View {
        let capDouble = NSDecimalNumber(decimal: cap).doubleValue
        let values = points.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }
        let maxActual = values.max() ?? 0
        let maxRef = referenceCurve.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let yMax = max(10, max(capDouble, max(maxActual, maxRef)) * 1.1)
        let lineGrad = KandyWidgetColors.cumulativeLineGradient(values: values, budget: capDouble)
        let areaGrad = KandyWidgetColors.cumulativeAreaGradient(values: values, budget: capDouble)

        if points.isEmpty {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(KandyWidgetColors.surface.opacity(0.5))
        } else {
            Chart {
                if capDouble > 0 {
                    RuleMark(y: .value("Budget", capDouble))
                        .foregroundStyle(KandyWidgetColors.inkPrimary.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.2))
                }

                ForEach(referenceCurve) { pt in
                    let val = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                    LineMark(x: .value("Day", pt.day), y: .value("Pace", val), series: .value("S", "Pace"))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                        .foregroundStyle(KandyWidgetColors.inkTertiary.opacity(0.75))
                }

                ForEach(points) { pt in
                    let val = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                    AreaMark(x: .value("Day", pt.day), y: .value("Spent", val))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(areaGrad)
                    LineMark(x: .value("Day", pt.day), y: .value("Spent", val), series: .value("S", "Spent"))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .foregroundStyle(lineGrad)
                }

                if let last = points.last {
                    let lastVal = NSDecimalNumber(decimal: last.cumulative).doubleValue
                    PointMark(
                        x: .value("Day", last.day),
                        y: .value("Spent", lastVal)
                    )
                    .symbolSize(dotSize)
                    .foregroundStyle((capDouble > 0 && lastVal > capDouble) ? KandyWidgetColors.budgetRedBright : KandyWidgetColors.sage)
                }
            }
            .chartXScale(domain: 1...max(2, totalDays))
            .chartYScale(domain: 0...yMax)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
        }
    }
}

struct PeriodWeekBars: View {
    let days: [KandyWidgetSnapshot.DayBar]
    let maxBarHeight: CGFloat
    let barWidth: CGFloat
    var spacing: CGFloat = 5
    var labelSize: CGFloat = 8.5
    var emptyColor: Color = KandyWidgetColors.surface

    var body: some View {
        let maxDay = max(Decimal(1), days.map(\.amount).max() ?? Decimal(1))

        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(days) { day in
                let hRatio = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                VStack(spacing: 3) {
                    Capsule()
                        .fill(day.isToday ? KandyWidgetColors.todaySpend : (day.amount > 0 ? KandyWidgetColors.sage.opacity(0.65) : emptyColor))
                        .frame(width: barWidth, height: max(4, CGFloat(hRatio) * maxBarHeight))
                    Text(day.label)
                        .font(.system(size: labelSize, weight: day.isToday ? .bold : .medium))
                        .foregroundStyle(day.isToday ? KandyWidgetColors.todaySpend : KandyWidgetColors.inkTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

#Preview("Period Overview · Small", as: .systemSmall) {
    PeriodOverviewWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: PeriodOverviewWidgetIntent())
}

#Preview("Period Overview · Medium", as: .systemMedium) {
    PeriodOverviewWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: PeriodOverviewWidgetIntent())
}

#Preview("Period Overview · Large", as: .systemLarge) {
    PeriodOverviewWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: PeriodOverviewWidgetIntent())
}
