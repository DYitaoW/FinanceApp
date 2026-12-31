import Charts
import SwiftUI
import WidgetKit

// MARK: - Shared Components

private struct KandyWidgetBarView: View {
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

                if let pace = paceFraction, pace > 0.04, pace < 0.96 {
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

private struct KandyMiniWeekBars: View {
    let days: [KandyWidgetSnapshot.DayBar]
    let maxBarHeight: CGFloat
    let barWidth: CGFloat
    var showLabels: Bool = true

    var body: some View {
        let maxDay = max(Decimal(1), days.map(\.amount).max() ?? Decimal(1))

        HStack(alignment: .bottom, spacing: 5) {
            ForEach(days) { day in
                let hRatio = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                VStack(spacing: 3) {
                    Capsule()
                        .fill(day.isToday ? KandyWidgetColors.todaySpend : (day.amount > 0 ? KandyWidgetColors.sage.opacity(0.65) : KandyWidgetColors.inset))
                        .frame(width: barWidth, height: max(4, CGFloat(hRatio) * maxBarHeight))
                    if showLabels {
                        Text(day.label)
                            .font(.system(size: 8, weight: day.isToday ? .bold : .medium))
                            .foregroundStyle(day.isToday ? KandyWidgetColors.todaySpend : KandyWidgetColors.inkTertiary)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct KandyMiniCumulativeCurve: View {
    let points: [KandyWidgetSnapshot.CumulativePoint]
    let cap: Decimal
    let daysInMonth: Int

    var body: some View {
        let capDouble = NSDecimalNumber(decimal: cap).doubleValue
        let values = points.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }
        let maxPoint = values.max() ?? 0
        let yMax = max(10, max(capDouble, maxPoint) * 1.12)
        let totalDays = max(2, daysInMonth)
        let lineGrad = KandyWidgetColors.cumulativeLineGradient(values: values, budget: capDouble)
        let areaGrad = KandyWidgetColors.cumulativeAreaGradient(values: values, budget: capDouble)

        if points.isEmpty {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(KandyWidgetColors.inset)
        } else {
            Chart {
                if capDouble > 0 {
                    RuleMark(y: .value("Budget", capDouble))
                        .foregroundStyle(KandyWidgetColors.inkPrimary.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.15))
                    LineMark(x: .value("Day", 1), y: .value("Pace", 0), series: .value("S", "Pace"))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .foregroundStyle(KandyWidgetColors.inkTertiary.opacity(0.75))
                    LineMark(x: .value("Day", totalDays), y: .value("Pace", capDouble), series: .value("S", "Pace"))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .foregroundStyle(KandyWidgetColors.inkTertiary.opacity(0.75))
                }
                ForEach(points) { pt in
                    let val = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                    AreaMark(x: .value("Day", pt.day), y: .value("Spent", val))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(areaGrad)
                    LineMark(x: .value("Day", pt.day), y: .value("Spent", val), series: .value("S", "Spent"))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        .foregroundStyle(lineGrad)
                }
            }
            .chartXScale(domain: 1...totalDays)
            .chartYScale(domain: 0...yMax)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
        }
    }
}

// MARK: - Small: Monthly Spending

struct DailyPaceWidget: Widget {
    let kind: String = "DailyPaceWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: MonthlySpendingWidgetIntent.self,
            provider: KandyConfiguredProvider<MonthlySpendingWidgetIntent>()
        ) { entry in
            DailyPaceWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.home)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Monthly Spending")
        .description("Total spent or remaining this month with a daily bar strip and pacing bar.")
        .supportedFamilies([.systemSmall])
    }
}

private struct DailyPaceWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: MonthlySpendingWidgetIntent

    var body: some View {
        let hide = snapshot.hideAmounts || config.hideAmounts
        let hasCap = snapshot.cap > 0
        let isOver = hasCap && snapshot.remaining < 0
        let showRemaining = hasCap && config.displayMode == .remaining
        let spentFrac = hasCap ? KandyWidgetFormat.rawRatio(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = hasCap ? KandyWidgetFormat.rawRatio(snapshot.upcomingBills, of: snapshot.cap) : 0

        let headerText = showRemaining ? "\(snapshot.monthLabel.uppercased()) · \(isOver ? "OVER" : "LEFT")" : snapshot.monthLabel.uppercased()
        let headlineValue = showRemaining ? abs(snapshot.remaining) : snapshot.spent
        let secondaryText: String? = {
            guard hasCap else { return nil }
            if showRemaining {
                return "\(KandyWidgetFormat.money(snapshot.spent, code: snapshot.homeCurrency, hidden: hide)) / \(KandyWidgetFormat.money(snapshot.cap, code: snapshot.homeCurrency, hidden: hide))"
            }
            return "\(KandyWidgetFormat.money(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: hide)) \(isOver ? "over" : "left")"
        }()

        VStack(alignment: .leading, spacing: 5) {
            Text(headerText)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(KandyWidgetColors.inkTertiary)
                .lineLimit(1)

            Text(KandyWidgetFormat.money(headlineValue, code: snapshot.homeCurrency, hidden: hide))
                .font(.system(size: 25, weight: .regular, design: .serif))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(KandyWidgetColors.inkPrimary)

            Spacer(minLength: 0)

            if config.showDailyBars {
                KandyMiniWeekBars(days: snapshot.weekDays, maxBarHeight: 28, barWidth: 9, showLabels: false)
                    .frame(height: 32, alignment: .bottom)
            }

            KandyWidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: snapshot.paceFraction, height: 7)

            HStack {
                if let secondaryText {
                    Text(secondaryText)
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(KandyWidgetColors.inkSecondary)
                }
                Spacer(minLength: 2)
                if config.showDailyAllowance, let perDay = snapshot.perDayLeft, !isOver {
                    Text("\(KandyWidgetFormat.money(perDay, code: snapshot.homeCurrency, hidden: hide))/day")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(KandyWidgetColors.inkPrimary)
                }
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Small: Today's Spend

struct TodayQuickActionsWidget: Widget {
    let kind: String = "TodayQuickActionsWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: TodaySpendWidgetIntent.self,
            provider: KandyConfiguredProvider<TodaySpendWidgetIntent>()
        ) { entry in
            TodayQuickActionsWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.transactions)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Today's Spend")
        .description("Track today's spending against your weekly rhythm and daily allowance.")
        .supportedFamilies([.systemSmall])
    }
}

private struct TodayQuickActionsWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: TodaySpendWidgetIntent

    var body: some View {
        let hide = snapshot.hideAmounts || config.hideAmounts
        let weekTotal = snapshot.weekDays.reduce(Decimal.zero) { $0 + $1.amount }

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("TODAY")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(KandyWidgetColors.inkTertiary)
                Spacer()
                if config.showTransactionCount {
                    Text(snapshot.todayPurchaseCount == 1 ? "1 transaction" : "\(snapshot.todayPurchaseCount) transactions")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(KandyWidgetColors.inkSecondary)
                }
            }

            Text(KandyWidgetFormat.money(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: hide))
                .font(.system(size: 26, weight: .regular, design: .serif))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(KandyWidgetColors.inkPrimary)

            Spacer(minLength: 0)

            if config.showWeeklyBars {
                KandyMiniWeekBars(days: snapshot.weekDays, maxBarHeight: 34, barWidth: 9, showLabels: true)
                    .frame(height: 46, alignment: .bottom)
            }

            Divider().overlay(KandyWidgetColors.hairline)

            HStack {
                Text("Week \(KandyWidgetFormat.money(weekTotal, code: snapshot.homeCurrency, hidden: hide))")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(KandyWidgetColors.inkSecondary)
                Spacer(minLength: 2)
                if config.showDailyAllowance, let perDay = snapshot.perDayLeft {
                    Text("\(KandyWidgetFormat.money(perDay, code: snapshot.homeCurrency, hidden: hide))/d")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(KandyWidgetColors.inkPrimary)
                }
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Medium: Budget Pace (Daily Bars + Monthly Curve)

struct BudgetWeekStripWidget: Widget {
    let kind: String = "BudgetWeekStripWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: BudgetPaceWidgetIntent.self,
            provider: KandyConfiguredProvider<BudgetPaceWidgetIntent>()
        ) { entry in
            BudgetWeekStripWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.home)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Budget Pace")
        .description("Monthly pacing with customizable daily spend bars and cumulative curve.")
        .supportedFamilies([.systemMedium])
    }
}

private struct BudgetWeekStripWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: BudgetPaceWidgetIntent

    var body: some View {
        let hide = snapshot.hideAmounts || config.hideAmounts
        let hasCap = snapshot.cap > 0
        let isOver = hasCap && snapshot.remaining < 0
        let showRemaining = hasCap && config.displayMode == .remaining
        let spentFrac = hasCap ? KandyWidgetFormat.rawRatio(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = hasCap ? KandyWidgetFormat.rawRatio(snapshot.upcomingBills, of: snapshot.cap) : 0

        let headlineText: String = {
            if showRemaining {
                return "\(KandyWidgetFormat.money(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: hide)) \(isOver ? "over" : "left")"
            }
            return KandyWidgetFormat.money(snapshot.spent, code: snapshot.homeCurrency, hidden: hide)
        }()

        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("BUDGET PACE")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(KandyWidgetColors.inkTertiary)

                Text(headlineText)
                    .font(.system(size: 24, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .foregroundStyle(KandyWidgetColors.inkPrimary)

                Text(hasCap
                     ? (showRemaining
                        ? "\(KandyWidgetFormat.money(snapshot.spent, code: snapshot.homeCurrency, hidden: hide)) / \(KandyWidgetFormat.money(snapshot.cap, code: snapshot.homeCurrency, hidden: hide))"
                        : "\(KandyWidgetFormat.money(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: hide)) \(isOver ? "over" : "left") of \(KandyWidgetFormat.money(snapshot.cap, code: snapshot.homeCurrency, hidden: hide))")
                     : "No monthly cap set")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(KandyWidgetColors.inkSecondary)
                    .lineLimit(1)

                KandyWidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: snapshot.paceFraction, height: 6)
                    .padding(.vertical, 2)

                Spacer(minLength: 0)

                if config.showMonthlyCurve {
                    Text("MONTHLY CURVE")
                        .font(.system(size: 8, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(KandyWidgetColors.inkTertiary)

                    KandyMiniCumulativeCurve(
                        points: snapshot.cumulativePoints,
                        cap: snapshot.cap,
                        daysInMonth: snapshot.daysInMonth
                    )
                    .frame(height: 36)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if config.showWeeklyBars {
                Divider().overlay(KandyWidgetColors.hairline)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("THIS WEEK")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(KandyWidgetColors.inkTertiary)
                        Spacer()
                        if config.showDailyAllowance, let perDay = snapshot.perDayLeft, !isOver {
                            Text("\(KandyWidgetFormat.money(perDay, code: snapshot.homeCurrency, hidden: hide))/d")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(KandyWidgetColors.inkPrimary)
                        }
                    }

                    Spacer(minLength: 0)

                    KandyMiniWeekBars(days: snapshot.weekDays, maxBarHeight: 68, barWidth: 10, showLabels: true)
                        .frame(height: 82, alignment: .bottom)
                }
                .frame(width: 122)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Medium: Savings & Coming Up

struct SavingsBillsWidget: Widget {
    let kind: String = "SavingsBillsWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SavingsBillsWidgetIntent.self,
            provider: KandyConfiguredProvider<SavingsBillsWidgetIntent>()
        ) { entry in
            SavingsBillsWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.home)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Savings & Bills")
        .description("Top savings goals with saved amounts and upcoming bills.")
        .supportedFamilies([.systemMedium])
    }
}

private struct SavingsBillsWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: SavingsBillsWidgetIntent

    var body: some View {
        let hide = snapshot.hideAmounts || config.hideAmounts
        let totalSaved = snapshot.topGoals.reduce(Decimal.zero) { $0 + $1.current }
        let totalDue = snapshot.upcomingBillsList.reduce(Decimal.zero) { $0 + $1.amount }
        let showSavings = config.layout != .billsOnly
        let showBills = config.layout != .savingsOnly

        HStack(alignment: .top, spacing: 14) {
            if showSavings {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("SAVINGS")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(KandyWidgetColors.inkTertiary)
                        Spacer()
                        if config.showTotals, !snapshot.topGoals.isEmpty {
                            Text(KandyWidgetFormat.money(totalSaved, code: snapshot.homeCurrency, hidden: hide))
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(KandyWidgetColors.inkPrimary)
                        }
                    }

                    if snapshot.topGoals.isEmpty {
                        Text("No active goals")
                            .font(.caption2)
                            .foregroundStyle(KandyWidgetColors.inkSecondary)
                    } else {
                        ForEach(snapshot.topGoals) { goal in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Text(goal.name)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(KandyWidgetColors.inkPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    if config.showPercentages {
                                        Text("\(Int((goal.progress * 100).rounded()))%")
                                            .font(.system(size: 9, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(KandyWidgetColors.inkPrimary)
                                    }
                                }
                                KandyWidgetBarView(spentFraction: goal.progress, billsFraction: 0, paceFraction: nil, height: 5)
                                Text("\(KandyWidgetFormat.money(goal.current, code: snapshot.homeCurrency, hidden: hide)) / \(KandyWidgetFormat.money(goal.target, code: snapshot.homeCurrency, hidden: hide))")
                                    .font(.system(size: 9, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(KandyWidgetColors.inkSecondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if showSavings && showBills {
                Divider().overlay(KandyWidgetColors.hairline)
            }

            if showBills {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("COMING UP")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(KandyWidgetColors.inkTertiary)
                        Spacer()
                        if config.showTotals, !snapshot.upcomingBillsList.isEmpty {
                            Text(KandyWidgetFormat.money(totalDue, code: snapshot.homeCurrency, hidden: hide))
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(KandyWidgetColors.inkPrimary)
                        }
                    }

                    if snapshot.upcomingBillsList.isEmpty {
                        Text("None detected")
                            .font(.caption2)
                            .foregroundStyle(KandyWidgetColors.inkSecondary)
                    } else {
                        ForEach(snapshot.upcomingBillsList) { bill in
                            HStack(alignment: .center, spacing: 6) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(bill.name)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(KandyWidgetColors.inkPrimary)
                                        .lineLimit(1)
                                    Text(bill.dueLabel)
                                        .font(.system(size: 9))
                                        .foregroundStyle(KandyWidgetColors.inkSecondary)
                                }
                                Spacer(minLength: 2)
                                Text(KandyWidgetFormat.money(bill.amount, code: snapshot.homeCurrency, hidden: hide))
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(KandyWidgetColors.inkPrimary)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Large: Kandy Home Glance

struct HomeGlanceWidget: Widget {
    let kind: String = "HomeGlanceWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: HomeGlanceWidgetIntent.self,
            provider: KandyConfiguredProvider<HomeGlanceWidgetIntent>()
        ) { entry in
            HomeGlanceWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.home)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Home Glance")
        .description("Monthly budget, pinned categories, review count, and quick actions.")
        .supportedFamilies([.systemLarge])
    }
}

private struct HomeGlanceWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: HomeGlanceWidgetIntent

    var body: some View {
        let hide = snapshot.hideAmounts || config.hideAmounts
        let hasCap = snapshot.cap > 0
        let isOver = hasCap && snapshot.remaining < 0
        let showRemaining = hasCap && config.displayMode == .remaining
        let spentFrac = hasCap ? KandyWidgetFormat.rawRatio(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = hasCap ? KandyWidgetFormat.rawRatio(snapshot.upcomingBills, of: snapshot.cap) : 0
        let categories = Array(snapshot.pinnedCategories.prefix(config.pinnedCount.rawValue))
        let hasFooter = (config.showReviewBadge && snapshot.reviewCount > 0) || config.showQuickActions

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("KANDY · \(snapshot.monthLabel.uppercased())")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(KandyWidgetColors.inkTertiary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(showRemaining
                             ? KandyWidgetFormat.money(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: hide)
                             : KandyWidgetFormat.money(snapshot.spent, code: snapshot.homeCurrency, hidden: hide))
                            .font(.system(size: 28, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(KandyWidgetColors.inkPrimary)
                        if showRemaining {
                            Text(isOver ? "over" : "left")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(KandyWidgetColors.inkSecondary)
                        }
                    }
                }
                Spacer()
                if let perDay = snapshot.perDayLeft, !isOver {
                    Text("\(KandyWidgetFormat.money(perDay, code: snapshot.homeCurrency, hidden: hide))/day")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(KandyWidgetColors.inkPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(KandyWidgetColors.sageTint, in: Capsule())
                }
            }

            KandyWidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: snapshot.paceFraction, height: 9)

            HStack {
                Text("PINNED")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(KandyWidgetColors.inkTertiary)
                Spacer()
                if config.showTodaySpend {
                    Text("Today \(KandyWidgetFormat.money(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: hide))")
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(KandyWidgetColors.inkPrimary)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(categories) { cat in
                    let hasLimit = cat.limit > 0
                    let catRemaining = cat.limit - cat.spent
                    let showCatRemaining = hasLimit && config.displayMode == .remaining
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Image(systemName: cat.symbolName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(KandyWidgetColors.inkSecondary)
                            Text(cat.name)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(KandyWidgetColors.inkPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        Text(showCatRemaining
                             ? "\(KandyWidgetFormat.money(abs(catRemaining), code: snapshot.homeCurrency, hidden: hide)) \(catRemaining < 0 ? "over" : "left")"
                             : (hasLimit
                                ? "\(KandyWidgetFormat.money(cat.spent, code: snapshot.homeCurrency, hidden: hide)) / \(KandyWidgetFormat.money(cat.limit, code: snapshot.homeCurrency, hidden: hide))"
                                : KandyWidgetFormat.money(cat.spent, code: snapshot.homeCurrency, hidden: hide)))
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(KandyWidgetColors.inkSecondary)
                            .lineLimit(1)
                        KandyWidgetBarView(spentFraction: hasLimit ? KandyWidgetFormat.rawRatio(cat.spent, of: cat.limit) : 0, billsFraction: 0, paceFraction: nil, height: 5)
                    }
                    .padding(10)
                    .background(KandyWidgetColors.inset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }

            Spacer(minLength: 0)

            if hasFooter {
                HStack {
                    if config.showReviewBadge, snapshot.reviewCount > 0 {
                        Link(destination: KandyWidgetDeepLink.review) {
                            Text("\(snapshot.reviewCount) to review")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(KandyWidgetColors.budgetOrange)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(KandyWidgetColors.budgetOrangeTint, in: Capsule())
                        }
                    }
                    Spacer()
                    if config.showQuickActions {
                        Link(destination: KandyWidgetDeepLink.add) {
                            Label("Add", systemImage: "plus")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(KandyWidgetColors.sage, in: Capsule())
                        }
                        Link(destination: KandyWidgetDeepLink.scan) {
                            Label("Scan", systemImage: "camera.viewfinder")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(KandyWidgetColors.inkPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(KandyWidgetColors.inset, in: Capsule())
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

#Preview("Monthly Spending", as: .systemSmall) {
    DailyPaceWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: MonthlySpendingWidgetIntent())
}

#Preview("Today's Spend", as: .systemSmall) {
    TodayQuickActionsWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: TodaySpendWidgetIntent())
}

#Preview("Budget Pace", as: .systemMedium) {
    BudgetWeekStripWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: BudgetPaceWidgetIntent())
}

#Preview("Savings & Bills", as: .systemMedium) {
    SavingsBillsWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: SavingsBillsWidgetIntent())
}

#Preview("Home Glance", as: .systemLarge) {
    HomeGlanceWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: HomeGlanceWidgetIntent())
}
