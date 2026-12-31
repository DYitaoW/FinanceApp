import Charts
import SwiftUI

/// Deep-link URLs emitted by Kandy Home Screen widgets, Lock Screen widgets,
/// Dynamic Island, and Control Center controls.
nonisolated enum KandyDeepLink {
    static let home = URL(string: "kandy://home")!
    static let add = URL(string: "kandy://add")!
    static let scan = URL(string: "kandy://scan")!
    static let review = URL(string: "kandy://review")!
    static let transactions = URL(string: "kandy://transactions")!
    static let assistant = URL(string: "kandy://assistant")!
}

// MARK: - Helpers

private func widgetMoney(_ value: Decimal, code: String, hidden: Bool) -> String {
    hidden ? "••••" : BudgetCalculations.compactCurrency(value, code: code)
}

private func previewCumulativeLineGradient(points: [WidgetSnapshot.CumulativePoint], budget: Double) -> LinearGradient {
    let values = points.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }
    guard budget > 0, let maxVal = values.max(), maxVal > budget else {
        return LinearGradient(colors: [AppColor.sage, AppColor.sage], startPoint: .bottom, endPoint: .top)
    }
    let minVal = values.min() ?? 0
    if minVal >= budget {
        return LinearGradient(colors: [AppColor.budgetRedBright, AppColor.budgetRedBright], startPoint: .bottom, endPoint: .top)
    }
    let stop = max(0, min(1, (budget - minVal) / max(0.0001, maxVal - minVal)))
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

private func previewCumulativeAreaGradient(points: [WidgetSnapshot.CumulativePoint], budget: Double) -> LinearGradient {
    let values = points.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }
    guard budget > 0, let maxVal = values.max(), maxVal > budget else {
        return LinearGradient(
            colors: [AppColor.sage.opacity(0.28), AppColor.sage.opacity(0.02)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
    let stop = max(0, min(1, budget / max(0.0001, maxVal)))
    return LinearGradient(
        stops: [
            .init(color: AppColor.sage.opacity(0.02), location: 0),
            .init(color: AppColor.sage.opacity(0.24), location: stop),
            .init(color: AppColor.budgetRedBright.opacity(0.24), location: stop),
            .init(color: AppColor.budgetRedBright.opacity(0.34), location: 1)
        ],
        startPoint: .bottom,
        endPoint: .top
    )
}

private struct WidgetBarView: View {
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
                Capsule().fill(AppColor.inset)
                HStack(spacing: 0) {
                    if isOverBudget {
                        Rectangle()
                            .fill(AppColor.budgetRed.opacity(0.62))
                            .frame(width: min(spentW, budgetX))
                        if spentW > budgetX {
                            Rectangle()
                                .fill(AppColor.budgetRedBright)
                                .frame(width: max(0, spentW - budgetX))
                        }
                        if billsW > 0 {
                            Rectangle()
                                .fill(AppColor.reserve)
                                .frame(width: billsW)
                        }
                    } else {
                        Rectangle()
                            .fill(AppColor.budgetStatusColor(forFraction: totalRaw))
                            .frame(width: spentW)
                        Rectangle()
                            .fill(AppColor.reserve)
                            .frame(width: billsW)
                    }
                }
                .clipShape(Capsule())

                if let pace = paceFraction, pace > 0.04, pace < 0.96 {
                    let paceX = w * (pace / scale)
                    DottedVerticalLine()
                        .stroke(
                            AppColor.inkPrimary.opacity(0.75),
                            style: StrokeStyle(lineWidth: 1.75, lineCap: .round, dash: [2, 2.5])
                        )
                        .frame(width: 2, height: height + 4)
                        .offset(x: max(0, min(max(0, w - 2), paceX - 1)))
                }

                if isOverBudget {
                    let safeBudgetX = max(0, min(max(0, w - 2), budgetX - 1))
                    Rectangle()
                        .fill(AppColor.surface)
                        .frame(width: 3, height: height + 4)
                        .offset(x: max(0, safeBudgetX - 0.5))
                    Rectangle()
                        .fill(AppColor.inkPrimary)
                        .frame(width: 1.75, height: height + 4)
                        .offset(x: safeBudgetX)
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - Small (2×2): Daily Pace

struct DailyPaceWidgetCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let isOver = snapshot.cap > 0 && snapshot.remaining < 0
        let spentFrac = snapshot.cap > 0 ? BudgetCalculations.rawFraction(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = snapshot.cap > 0 ? BudgetCalculations.rawFraction(snapshot.upcomingBills, of: snapshot.cap) : 0
        let maxDay = max(Decimal(1), snapshot.weekDays.map(\.amount).max() ?? Decimal(1))

        VStack(alignment: .leading, spacing: 5) {
            Text(snapshot.monthLabel.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(AppColor.inkTertiary)
                .lineLimit(1)

            Text(widgetMoney(snapshot.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                .font(.system(size: 25, weight: .regular, design: .serif))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(AppColor.inkPrimary)

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(snapshot.weekDays) { day in
                    let h = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                    Capsule()
                        .fill(day.isToday ? AppColor.todaySpend : (day.amount > 0 ? AppColor.sage.opacity(0.65) : AppColor.inset))
                        .frame(width: 9, height: max(4, CGFloat(h) * 28))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 32, alignment: .bottom)

            WidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: snapshot.paceFraction, height: 7)

            HStack {
                if snapshot.cap > 0 {
                    Text("\(widgetMoney(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) \(isOver ? "over" : "left")")
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                }
                Spacer(minLength: 2)
                if let perDay = snapshot.perDayLeft, !isOver {
                    Text("\(widgetMoney(perDay, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))/day")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
            }
            .lineLimit(1)
        }
        .padding(14)
        .frame(width: 158, height: 158, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Small (2×2): Today's Spend

struct TodayQuickActionsWidgetCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let maxDay = max(Decimal(1), snapshot.weekDays.map(\.amount).max() ?? Decimal(1))
        let weekTotal = snapshot.weekDays.reduce(Decimal.zero) { $0 + $1.amount }

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("TODAY")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text(snapshot.todayPurchaseCount == 1 ? "1 transaction" : "\(snapshot.todayPurchaseCount) transactions")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(AppColor.inkSecondary)
            }

            Text(widgetMoney(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                .font(.system(size: 26, weight: .regular, design: .serif))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(AppColor.inkPrimary)

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(snapshot.weekDays) { day in
                    let h = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                    VStack(spacing: 3) {
                        Capsule()
                            .fill(day.isToday ? AppColor.todaySpend : (day.amount > 0 ? AppColor.sage.opacity(0.65) : AppColor.inset))
                            .frame(width: 9, height: max(4, CGFloat(h) * 32))
                        Text(day.label)
                            .font(.system(size: 8, weight: day.isToday ? .bold : .medium))
                            .foregroundStyle(day.isToday ? AppColor.todaySpend : AppColor.inkTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 44, alignment: .bottom)

            Divider().overlay(AppColor.hairline)

            HStack {
                Text("Week \(widgetMoney(weekTotal, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkSecondary)
                Spacer(minLength: 2)
                if let perDay = snapshot.perDayLeft {
                    Text("\(widgetMoney(perDay, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))/d")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
            }
            .lineLimit(1)
        }
        .padding(14)
        .frame(width: 158, height: 158, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Medium (4×2): Budget Pace (Daily Bars + Monthly Curve)

struct BudgetWeekStripWidgetCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let maxDay = max(Decimal(1), snapshot.weekDays.map(\.amount).max() ?? Decimal(1))
        let spentFrac = snapshot.cap > 0 ? BudgetCalculations.rawFraction(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = snapshot.cap > 0 ? BudgetCalculations.rawFraction(snapshot.upcomingBills, of: snapshot.cap) : 0
        let capDouble = NSDecimalNumber(decimal: snapshot.cap).doubleValue
        let maxPt = snapshot.cumulativePoints.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let yMax = max(10, max(capDouble, maxPt) * 1.12)

        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("BUDGET PACE")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                Text("\(widgetMoney(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) left")
                    .font(.system(size: 24, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(AppColor.inkPrimary)

                Text("\(widgetMoney(snapshot.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) / \(widgetMoney(snapshot.cap, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkSecondary)

                WidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: snapshot.paceFraction, height: 6)

                Spacer(minLength: 0)

                Text("MONTHLY CURVE")
                    .font(.system(size: 8, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(AppColor.inkTertiary)

                Chart {
                    if capDouble > 0 {
                        RuleMark(y: .value("Budget", capDouble))
                            .foregroundStyle(AppColor.inkPrimary.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1.15))
                        LineMark(x: .value("D", 1), y: .value("P", 0), series: .value("S", "Pace"))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .foregroundStyle(AppColor.inkTertiary.opacity(0.75))
                        LineMark(x: .value("D", max(2, snapshot.daysInMonth)), y: .value("P", capDouble), series: .value("S", "Pace"))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .foregroundStyle(AppColor.inkTertiary.opacity(0.75))
                    }
                    ForEach(snapshot.cumulativePoints) { pt in
                        let v = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                        AreaMark(x: .value("D", pt.day), y: .value("V", v))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(previewCumulativeAreaGradient(points: snapshot.cumulativePoints, budget: capDouble))
                        LineMark(x: .value("D", pt.day), y: .value("V", v), series: .value("S", "Spent"))
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 1.8))
                            .foregroundStyle(previewCumulativeLineGradient(points: snapshot.cumulativePoints, budget: capDouble))
                    }
                }
                .chartXScale(domain: 1...max(2, snapshot.daysInMonth))
                .chartYScale(domain: 0...yMax)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
                .frame(height: 36)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider().overlay(AppColor.hairline)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("THIS WEEK")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(AppColor.inkTertiary)
                    Spacer()
                    if let perDay = snapshot.perDayLeft {
                        Text("\(widgetMoney(perDay, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))/d")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(snapshot.weekDays) { day in
                        let hRatio = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                        VStack(spacing: 4) {
                            Capsule()
                                .fill(day.isToday ? AppColor.todaySpend : (day.amount > 0 ? AppColor.sage.opacity(0.65) : AppColor.inset))
                                .frame(width: 10, height: max(6, CGFloat(hRatio) * 68))
                            Text(day.label)
                                .font(.system(size: 9, weight: day.isToday ? .bold : .medium))
                                .foregroundStyle(day.isToday ? AppColor.todaySpend : AppColor.inkTertiary)
                        }
                    }
                }
                .frame(height: 82, alignment: .bottom)
            }
            .frame(width: 122)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: 158)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Medium (4×2): Savings & Bills (with amounts)

struct SavingsBillsWidgetCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let totalSaved = snapshot.topGoals.reduce(Decimal.zero) { $0 + $1.current }
        let totalDue = snapshot.upcomingBillsList.reduce(Decimal.zero) { $0 + $1.amount }

        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("SAVINGS")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                    Spacer()
                    if !snapshot.topGoals.isEmpty {
                        Text(widgetMoney(totalSaved, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                }

                if snapshot.topGoals.isEmpty {
                    Text("No active goals")
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkSecondary)
                } else {
                    ForEach(snapshot.topGoals) { goal in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(goal.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(Int((goal.progress * 100).rounded()))%")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(AppColor.inkPrimary)
                            }
                            WidgetBarView(spentFraction: goal.progress, billsFraction: 0, paceFraction: nil, height: 5)
                            Text("\(widgetMoney(goal.current, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) / \(widgetMoney(goal.target, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))")
                                .font(.system(size: 9, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkSecondary)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider().overlay(AppColor.hairline)

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("COMING UP")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                    Spacer()
                    if !snapshot.upcomingBillsList.isEmpty {
                        Text(widgetMoney(totalDue, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                }

                if snapshot.upcomingBillsList.isEmpty {
                    Text("None detected")
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkSecondary)
                } else {
                    ForEach(snapshot.upcomingBillsList) { bill in
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(bill.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .lineLimit(1)
                                Text(bill.dueLabel)
                                    .font(.system(size: 9))
                                    .foregroundStyle(AppColor.inkSecondary)
                            }
                            Spacer()
                            Text(widgetMoney(bill.amount, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: 158)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Large (4×4): Kandy Home Glance

struct HomeGlanceWidgetCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let spentFrac = snapshot.cap > 0 ? BudgetCalculations.rawFraction(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = snapshot.cap > 0 ? BudgetCalculations.rawFraction(snapshot.upcomingBills, of: snapshot.cap) : 0

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("KANDY · \(snapshot.monthLabel.uppercased())")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                    Text("\(widgetMoney(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) left")
                        .font(.system(size: 30, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
                Spacer()
                if let perDay = snapshot.perDayLeft {
                    Text("\(widgetMoney(perDay, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))/day")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(AppColor.sageTint, in: Capsule())
                }
            }

            WidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: snapshot.paceFraction, height: 10)

            Text("PINNED")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)
                .padding(.top, 4)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(snapshot.pinnedCategories.prefix(6)) { cat in
                    let hasLimit = cat.limit > 0
                    VStack(alignment: .leading, spacing: 5) {
                        Label(cat.name, systemImage: cat.symbolName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                            .lineLimit(1)
                        Text(hasLimit
                             ? "\(widgetMoney(cat.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) / \(widgetMoney(cat.limit, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))"
                             : widgetMoney(cat.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)
                            .lineLimit(1)
                        WidgetBarView(spentFraction: hasLimit ? BudgetCalculations.rawFraction(cat.spent, of: cat.limit) : 0, billsFraction: 0, paceFraction: nil, height: 5)
                    }
                    .padding(10)
                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }

            Spacer(minLength: 0)

            HStack {
                if snapshot.reviewCount > 0 {
                    Link(destination: KandyDeepLink.review) {
                        Text("\(snapshot.reviewCount) to review")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColor.budgetOrange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(AppColor.budgetOrangeTint, in: Capsule())
                    }
                }
                Spacer()
                Link(destination: KandyDeepLink.add) {
                    Label("Add", systemImage: "plus")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(AppColor.sage, in: Capsule())
                }
                Link(destination: KandyDeepLink.scan) {
                    Label("Scan", systemImage: "camera.viewfinder")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(AppColor.inset, in: Capsule())
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Live Activity Banner Preview (Active Trip)

struct ActiveTripLiveActivityBanner: View {
    let trip: WidgetSnapshot.TripStatus
    let currencyCode: String
    let hideAmounts: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("\(trip.name.uppercased()) · \(trip.dayLabel)", systemImage: "airplane")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(AppColor.inkTertiary)
                Spacer()
                Text(trip.purchaseCount == 1 ? "1 transaction" : "\(trip.purchaseCount) transactions")
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(widgetMoney(abs(trip.remaining), code: currencyCode, hidden: hideAmounts))
                    .font(.system(size: 28, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkPrimary)
                Text("left of \(widgetMoney(trip.budget, code: currencyCode, hidden: hideAmounts))")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }
            WidgetBarView(spentFraction: trip.progress, billsFraction: 0, paceFraction: nil, height: 8)
            if let perDay = trip.perDayLeft {
                Text("\(widgetMoney(perDay, code: currencyCode, hidden: hideAmounts))/day remaining")
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkPrimary)
            }
        }
        .padding(16)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Small (2×2): Category Focus

struct CategoryFocusWidgetCard: View {
    let snapshot: WidgetSnapshot

    private var category: WidgetSnapshot.CategoryBar? {
        snapshot.pinnedCategories.first(where: { $0.limit > 0 })
            ?? snapshot.allCategoryBars.first(where: { $0.limit > 0 })
            ?? snapshot.allCategoryBars.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let cat = category {
                let hasLimit = cat.limit > 0
                let remaining = hasLimit ? cat.limit - cat.spent : .zero
                let isOver = hasLimit && remaining < 0
                let perDay = hasLimit ? BudgetCalculations.estimatedPerDayLeft(flexibleLeft: remaining, daysRemaining: snapshot.daysRemainingInMonth) : nil

                HStack(spacing: 5) {
                    Image(systemName: cat.symbolName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkSecondary)
                    Text(cat.name.uppercased())
                        .font(.caption2.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(AppColor.inkTertiary)
                        .lineLimit(1)
                }

                Text(hasLimit
                     ? "\(widgetMoney(abs(remaining), code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) \(isOver ? "over" : "left")"
                     : widgetMoney(cat.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                    .font(.system(size: 24, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(AppColor.inkPrimary)

                if hasLimit {
                    WidgetBarView(spentFraction: BudgetCalculations.rawFraction(cat.spent, of: cat.limit), billsFraction: 0, paceFraction: nil, height: 6)
                    Text("\(widgetMoney(cat.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) / \(widgetMoney(cat.limit, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))")
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
                Divider().overlay(AppColor.hairline)
                Text(perDay.map { "\(widgetMoney($0, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))/day left" } ?? (isOver ? "Over limit" : snapshot.monthLabel))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
            } else {
                Text("CATEGORY")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(AppColor.inkTertiary)
                Text("No categories yet")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }
        }
        .padding(14)
        .frame(width: 158, height: 158, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Small (2×2): Spending Mix Donut

struct SpendingMixWidgetCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let totalText = widgetMoney(snapshot.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)
        let top = snapshot.categorySlices.first

        VStack(spacing: 6) {
            if snapshot.categorySlices.isEmpty {
                Spacer()
                Text("No spending yet")
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkSecondary)
                Spacer()
            } else {
                Chart(snapshot.categorySlices) { slice in
                    SectorMark(
                        angle: .value("Spend", NSDecimalNumber(decimal: slice.spent).doubleValue),
                        innerRadius: .ratio(0.68),
                        angularInset: 1.5
                    )
                    .cornerRadius(3)
                    .foregroundStyle(InsightsCalculations.categoryColor(at: slice.colorIndex))
                }
                .chartLegend(.hidden)
                .chartBackground { _ in
                    Text(totalText)
                        .font(.system(size: 16, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .foregroundStyle(AppColor.inkPrimary)
                        .frame(maxWidth: 66)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let top {
                Text("Top: \(top.name) · \(Int((top.share * 100).rounded()))%")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(AppColor.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(width: 158, height: 158)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Medium (4×2): Cumulative Pace Curve

struct CumulativePaceWidgetCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let capDouble = NSDecimalNumber(decimal: snapshot.cap).doubleValue
        let maxPoint = snapshot.cumulativePoints.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let yMax = max(10, max(capDouble, maxPoint) * 1.12)
        let totalDays = max(2, snapshot.daysInMonth)

        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(snapshot.monthLabel.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                Text(widgetMoney(snapshot.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                    .font(.system(size: 28, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .foregroundStyle(AppColor.inkPrimary)

                if let pct = snapshot.priorMonthDeltaPercent {
                    let rounded = Int(pct.rounded())
                    Text(rounded < 0 ? "↓ \(abs(rounded))% vs \(snapshot.priorMonthLabel)" : (rounded > 0 ? "↑ \(rounded)% vs \(snapshot.priorMonthLabel)" : "Flat vs \(snapshot.priorMonthLabel)"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(rounded > 0 ? AppColor.budgetOrange : AppColor.sage)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(rounded > 0 ? AppColor.budgetOrangeTint : AppColor.sageTint, in: Capsule())
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: 118, alignment: .leading)

            Chart {
                if capDouble > 0 {
                    RuleMark(y: .value("Budget", capDouble))
                        .foregroundStyle(AppColor.inkPrimary.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.2))
                    LineMark(x: .value("Day", 1), y: .value("Pace", 0), series: .value("Series", "Pace"))
                        .lineStyle(StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
                        .foregroundStyle(AppColor.inkTertiary.opacity(0.7))
                    LineMark(x: .value("Day", totalDays), y: .value("Pace", capDouble), series: .value("Series", "Pace"))
                        .lineStyle(StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
                        .foregroundStyle(AppColor.inkTertiary.opacity(0.7))
                }
                ForEach(snapshot.cumulativePoints) { pt in
                    let val = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                    AreaMark(x: .value("Day", pt.day), y: .value("Spent", val))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(previewCumulativeAreaGradient(points: snapshot.cumulativePoints, budget: capDouble))
                    LineMark(x: .value("Day", pt.day), y: .value("Spent", val), series: .value("Series", "Spent"))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .foregroundStyle(previewCumulativeLineGradient(points: snapshot.cumulativePoints, budget: capDouble))
                }
            }
            .chartXScale(domain: 1...totalDays)
            .chartYScale(domain: 0...yMax)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: 158)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Small (2×2): Period Overview (Layout A Compact)

struct PeriodOverviewSmallCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let maxDay = max(Decimal(1), snapshot.weekDays.map(\.amount).max() ?? Decimal(1))
        let capDouble = NSDecimalNumber(decimal: snapshot.cap).doubleValue
        let maxPt = snapshot.cumulativePoints.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let activePace = snapshot.pacingEnabled ? snapshot.pacingOptions[snapshot.defaultPacingModeRaw] : nil
        let paceCurve = activePace?.curve ?? []
        let maxRef = paceCurve.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let yMax = max(10, max(capDouble, max(maxPt, maxRef)) * 1.1)

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(snapshot.monthLabel.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(AppColor.inkTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(widgetMoney(snapshot.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                        .font(.system(size: 20, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .foregroundStyle(AppColor.inkPrimary)
                }
                Spacer(minLength: 2)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("DAY")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(AppColor.inkTertiary)
                    Text(widgetMoney(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                        .font(.system(size: 16, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .foregroundStyle(AppColor.inkPrimary)
                }
            }

            Chart {
                if capDouble > 0 {
                    RuleMark(y: .value("Budget", capDouble))
                        .foregroundStyle(AppColor.inkPrimary.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.1))
                }
                ForEach(paceCurve) { pt in
                    LineMark(x: .value("D", pt.day), y: .value("P", NSDecimalNumber(decimal: pt.cumulative).doubleValue), series: .value("S", "Pace"))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 1.1, dash: [3, 2.5]))
                        .foregroundStyle(AppColor.inkTertiary.opacity(0.7))
                }
                ForEach(snapshot.cumulativePoints) { pt in
                    let v = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                    AreaMark(x: .value("D", pt.day), y: .value("V", v))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(previewCumulativeAreaGradient(points: snapshot.cumulativePoints, budget: capDouble))
                    LineMark(x: .value("D", pt.day), y: .value("V", v), series: .value("S", "Spent"))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 1.8))
                        .foregroundStyle(previewCumulativeLineGradient(points: snapshot.cumulativePoints, budget: capDouble))
                }
            }
            .chartXScale(domain: 1...max(2, snapshot.daysInMonth))
            .chartYScale(domain: 0...yMax)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            HStack(alignment: .bottom, spacing: 4) {
                ForEach(snapshot.weekDays) { day in
                    let hRatio = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                    VStack(spacing: 2) {
                        Capsule()
                            .fill(day.isToday ? AppColor.todaySpend : (day.amount > 0 ? AppColor.sage.opacity(0.65) : AppColor.inset))
                            .frame(width: 7, height: max(4, CGFloat(hRatio) * 24))
                        Text(day.label)
                            .font(.system(size: 8.5, weight: day.isToday ? .bold : .medium))
                            .foregroundStyle(day.isToday ? AppColor.todaySpend : AppColor.inkTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 36, alignment: .bottom)
        }
        .padding(14)
        .frame(width: 158, height: 158, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Small (2×2): Compact Overview (Option B v2)

struct CompactOverviewSmallCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let hasCap = snapshot.cap > 0
        let spentFrac = hasCap ? BudgetCalculations.rawFraction(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = hasCap ? BudgetCalculations.rawFraction(snapshot.upcomingBills, of: snapshot.cap) : 0
        let maxDay = max(Decimal(1), snapshot.weekDays.map(\.amount).max() ?? Decimal(1))
        let capDouble = NSDecimalNumber(decimal: snapshot.cap).doubleValue
        let maxPt = snapshot.cumulativePoints.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let activePace = snapshot.pacingEnabled ? snapshot.pacingOptions[snapshot.defaultPacingModeRaw] : nil
        let paceCurve = activePace?.curve ?? []
        let maxRef = paceCurve.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let yMax = max(10, max(capDouble, max(maxPt, maxRef)) * 1.1)
        let paceFraction = snapshot.pacingEnabled ? (activePace?.fraction ?? snapshot.paceFraction) : nil

        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(snapshot.monthLabel.uppercased())
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(AppColor.inkTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Text(widgetMoney(snapshot.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                    .font(.system(size: 23, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .foregroundStyle(AppColor.inkPrimary)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("Today")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(AppColor.inkSecondary)
                    Spacer(minLength: 2)
                    Text(widgetMoney(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 4)

            if hasCap {
                WidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: paceFraction, height: 6)
            }

            Spacer(minLength: 4)

            VStack(spacing: 7) {
                Divider().overlay(AppColor.hairline)

                HStack(alignment: .bottom, spacing: 7) {
                    Chart {
                        if capDouble > 0 {
                            RuleMark(y: .value("Budget", capDouble))
                                .foregroundStyle(AppColor.inkPrimary.opacity(0.7))
                                .lineStyle(StrokeStyle(lineWidth: 1.2))
                        }
                        ForEach(paceCurve) { pt in
                            LineMark(x: .value("D", pt.day), y: .value("P", NSDecimalNumber(decimal: pt.cumulative).doubleValue), series: .value("S", "Pace"))
                                .interpolationMethod(.catmullRom)
                                .lineStyle(StrokeStyle(lineWidth: 1.1, dash: [3, 2.5]))
                                .foregroundStyle(AppColor.inkTertiary.opacity(0.7))
                        }
                        ForEach(snapshot.cumulativePoints) { pt in
                            let v = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                            AreaMark(x: .value("D", pt.day), y: .value("V", v))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(previewCumulativeAreaGradient(points: snapshot.cumulativePoints, budget: capDouble))
                            LineMark(x: .value("D", pt.day), y: .value("V", v), series: .value("S", "Spent"))
                                .interpolationMethod(.catmullRom)
                                .lineStyle(StrokeStyle(lineWidth: 1.8))
                                .foregroundStyle(previewCumulativeLineGradient(points: snapshot.cumulativePoints, budget: capDouble))
                        }
                        if let last = snapshot.cumulativePoints.last {
                            let lastVal = NSDecimalNumber(decimal: last.cumulative).doubleValue
                            PointMark(
                                x: .value("D", last.day),
                                y: .value("V", lastVal)
                            )
                            .symbolSize(16)
                            .foregroundStyle((capDouble > 0 && lastVal > capDouble) ? AppColor.budgetRedBright : AppColor.sage)
                        }
                    }
                    .chartXScale(domain: 1...max(2, snapshot.daysInMonth))
                    .chartYScale(domain: 0...yMax)
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartLegend(.hidden)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)

                    Rectangle()
                        .fill(AppColor.hairline)
                        .frame(width: 1, height: 38)
                        .padding(.bottom, 2)

                    HStack(alignment: .bottom, spacing: 2) {
                        ForEach(snapshot.weekDays) { day in
                            let hRatio = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                            VStack(spacing: 3) {
                                Capsule()
                                    .fill(day.isToday ? AppColor.todaySpend : (day.amount > 0 ? AppColor.sage.opacity(0.65) : AppColor.inset))
                                    .frame(width: 5, height: max(4, CGFloat(hRatio) * 26))
                                Text(day.label)
                                    .font(.system(size: 7.5, weight: day.isToday ? .bold : .medium))
                                    .foregroundStyle(day.isToday ? AppColor.todaySpend : AppColor.inkTertiary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 44, alignment: .bottom)
                }
            }
        }
        .padding(14)
        .frame(width: 158, height: 158, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Medium (4×2): Period Overview (Layout A)

struct PeriodOverviewMediumCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let hasCap = snapshot.cap > 0
        let isOver = hasCap && snapshot.remaining < 0
        let spentFrac = hasCap ? BudgetCalculations.rawFraction(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = hasCap ? BudgetCalculations.rawFraction(snapshot.upcomingBills, of: snapshot.cap) : 0
        let maxDay = max(Decimal(1), snapshot.weekDays.map(\.amount).max() ?? Decimal(1))
        let capDouble = NSDecimalNumber(decimal: snapshot.cap).doubleValue
        let maxPt = snapshot.cumulativePoints.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let activePace = snapshot.pacingEnabled ? snapshot.pacingOptions[snapshot.defaultPacingModeRaw] : nil
        let paceCurve = activePace?.curve ?? []
        let maxRef = paceCurve.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let yMax = max(10, max(capDouble, max(maxPt, maxRef)) * 1.1)
        let paceFraction = snapshot.pacingEnabled ? (activePace?.fraction ?? snapshot.paceFraction) : nil

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(snapshot.monthLabel.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(AppColor.inkTertiary)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(widgetMoney(snapshot.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                            .font(.system(size: 25, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                        if hasCap {
                            Text("\(widgetMoney(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) \(isOver ? "over" : "left")")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                    }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("TODAY")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(AppColor.inkTertiary)
                    Text(widgetMoney(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                        .font(.system(size: 21, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
            }

            WidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: paceFraction, height: 7)

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("CUMULATIVE")
                        .font(.system(size: 8.5, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(AppColor.inkTertiary)
                    Chart {
                        if capDouble > 0 {
                            RuleMark(y: .value("Budget", capDouble))
                                .foregroundStyle(AppColor.inkPrimary.opacity(0.7))
                                .lineStyle(StrokeStyle(lineWidth: 1.2))
                        }
                        ForEach(paceCurve) { pt in
                            LineMark(x: .value("D", pt.day), y: .value("P", NSDecimalNumber(decimal: pt.cumulative).doubleValue), series: .value("S", "Pace"))
                                .interpolationMethod(.catmullRom)
                                .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                                .foregroundStyle(AppColor.inkTertiary.opacity(0.75))
                        }
                        ForEach(snapshot.cumulativePoints) { pt in
                            let v = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                            AreaMark(x: .value("D", pt.day), y: .value("V", v))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(previewCumulativeAreaGradient(points: snapshot.cumulativePoints, budget: capDouble))
                            LineMark(x: .value("D", pt.day), y: .value("V", v), series: .value("S", "Spent"))
                                .interpolationMethod(.catmullRom)
                                .lineStyle(StrokeStyle(lineWidth: 2))
                                .foregroundStyle(previewCumulativeLineGradient(points: snapshot.cumulativePoints, budget: capDouble))
                        }
                    }
                    .chartXScale(domain: 1...max(2, snapshot.daysInMonth))
                    .chartYScale(domain: 0...yMax)
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartLegend(.hidden)
                    .frame(height: 50)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider().overlay(AppColor.hairline)

                VStack(alignment: .leading, spacing: 3) {
                    Text("THIS WEEK")
                        .font(.system(size: 8.5, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(AppColor.inkTertiary)
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(snapshot.weekDays) { day in
                            let hRatio = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                            VStack(spacing: 3) {
                                Capsule()
                                    .fill(day.isToday ? AppColor.todaySpend : (day.amount > 0 ? AppColor.sage.opacity(0.65) : AppColor.inset))
                                    .frame(width: 9, height: max(4, CGFloat(hRatio) * 36))
                                Text(day.label)
                                    .font(.system(size: 8.5, weight: day.isToday ? .bold : .medium))
                                    .foregroundStyle(day.isToday ? AppColor.todaySpend : AppColor.inkTertiary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 50, alignment: .bottom)
                }
                .frame(width: 124)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: 158)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

// MARK: - Large (4×4): Period Overview (Layout C)

struct PeriodOverviewLargeCard: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let hasCap = snapshot.cap > 0
        let isOver = hasCap && snapshot.remaining < 0
        let spentFrac = hasCap ? BudgetCalculations.rawFraction(snapshot.spent, of: snapshot.cap) : 0
        let billsFrac = hasCap ? BudgetCalculations.rawFraction(snapshot.upcomingBills, of: snapshot.cap) : 0
        let weekTotal = snapshot.weekDays.reduce(Decimal.zero) { $0 + $1.amount }
        let maxDay = max(Decimal(1), snapshot.weekDays.map(\.amount).max() ?? Decimal(1))
        let capDouble = NSDecimalNumber(decimal: snapshot.cap).doubleValue
        let maxPt = snapshot.cumulativePoints.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let activePace = snapshot.pacingEnabled ? snapshot.pacingOptions[snapshot.defaultPacingModeRaw] : nil
        let paceCurve = activePace?.curve ?? []
        let maxRef = paceCurve.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }.max() ?? 0
        let yMax = max(10, max(capDouble, max(maxPt, maxRef)) * 1.1)
        let paceFraction = snapshot.pacingEnabled ? (activePace?.fraction ?? snapshot.paceFraction) : nil

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.monthLabel.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.7)
                        .foregroundStyle(AppColor.inkTertiary)
                    Text(widgetMoney(snapshot.spent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                        .font(.system(size: 32, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("TODAY")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.7)
                        .foregroundStyle(AppColor.inkTertiary)
                    Text(widgetMoney(snapshot.todaySpent, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))
                        .font(.system(size: 24, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
            }

            VStack(spacing: 4) {
                WidgetBarView(spentFraction: spentFrac, billsFraction: billsFrac, paceFraction: paceFraction, height: 9)
                HStack {
                    if hasCap {
                        Text("\(widgetMoney(abs(snapshot.remaining), code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) \(isOver ? "over" : "left") of \(widgetMoney(snapshot.cap, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                    Spacer()
                    if let perDay = snapshot.perDayLeft, !isOver {
                        Text("\(widgetMoney(perDay, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts))/d")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("CUMULATIVE VS PACE")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(AppColor.inkTertiary)
                    Spacer()
                    if let pct = snapshot.priorMonthDeltaPercent {
                        let rounded = Int(pct.rounded())
                        Text(rounded < 0 ? "↓ \(abs(rounded))% vs \(snapshot.priorMonthLabel)" : (rounded > 0 ? "↑ \(rounded)% vs \(snapshot.priorMonthLabel)" : "Flat vs \(snapshot.priorMonthLabel)"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(rounded > 0 ? AppColor.budgetOrange : AppColor.sage)
                    }
                }
                Chart {
                    if capDouble > 0 {
                        RuleMark(y: .value("Budget", capDouble))
                            .foregroundStyle(AppColor.inkPrimary.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1.2))
                    }
                    ForEach(paceCurve) { pt in
                        LineMark(x: .value("D", pt.day), y: .value("P", NSDecimalNumber(decimal: pt.cumulative).doubleValue), series: .value("S", "Pace"))
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                            .foregroundStyle(AppColor.inkTertiary.opacity(0.75))
                    }
                    ForEach(snapshot.cumulativePoints) { pt in
                        let v = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                        AreaMark(x: .value("D", pt.day), y: .value("V", v))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(previewCumulativeAreaGradient(points: snapshot.cumulativePoints, budget: capDouble))
                        LineMark(x: .value("D", pt.day), y: .value("V", v), series: .value("S", "Spent"))
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 2))
                            .foregroundStyle(previewCumulativeLineGradient(points: snapshot.cumulativePoints, budget: capDouble))
                    }
                }
                .chartXScale(domain: 1...max(2, snapshot.daysInMonth))
                .chartYScale(domain: 0...yMax)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
                .frame(height: 82)
            }
            .padding(11)
            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 15, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("WEEKLY SPEND")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(AppColor.inkTertiary)
                    Spacer()
                    Text("\(widgetMoney(weekTotal, code: snapshot.homeCurrency, hidden: snapshot.hideAmounts)) total")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(snapshot.weekDays) { day in
                        let hRatio = NSDecimalNumber(decimal: day.amount / maxDay).doubleValue
                        VStack(spacing: 3) {
                            Capsule()
                                .fill(day.isToday ? AppColor.todaySpend : (day.amount > 0 ? AppColor.sage.opacity(0.65) : AppColor.surface))
                                .frame(width: 14, height: max(4, CGFloat(hRatio) * 44))
                            Text(day.label)
                                .font(.system(size: 9, weight: day.isToday ? .bold : .medium))
                                .foregroundStyle(day.isToday ? AppColor.todaySpend : AppColor.inkTertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 58, alignment: .bottom)
            }
            .padding(11)
            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: 318)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(AppColor.hairline, lineWidth: 1))
    }
}

#Preview("Light") {
    ScrollView {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                DailyPaceWidgetCard(snapshot: .sample)
                TodayQuickActionsWidgetCard(snapshot: .sample)
            }
            BudgetWeekStripWidgetCard(snapshot: .sample)
            SavingsBillsWidgetCard(snapshot: .sample)
            HomeGlanceWidgetCard(snapshot: .sample)
            if let trip = WidgetSnapshot.sample.activeTrip {
                ActiveTripLiveActivityBanner(trip: trip, currencyCode: "USD", hideAmounts: false)
            }
        }
        .padding()
    }
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}
