import AppIntents
import Charts
import SwiftUI
import WidgetKit

// MARK: - 1. Small (2×2): Category Focus (Configurable)

struct CategoryFocusWidget: Widget {
    let kind = "CategoryFocusWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectWidgetCategoryIntent.self,
            provider: KandyConfiguredProvider<SelectWidgetCategoryIntent>()
        ) { entry in
            CategoryFocusWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.home)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Category Focus")
        .description("Track spent or remaining budget and daily pace for a single category.")
        .supportedFamilies([.systemSmall])
    }
}

struct CategoryFocusWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: SelectWidgetCategoryIntent

    private var category: KandyWidgetSnapshot.CategoryBar? {
        let pool = snapshot.allCategoryBars.isEmpty ? snapshot.pinnedCategories : snapshot.allCategoryBars
        if let selectedCategoryID = config.category?.id,
           let match = pool.first(where: { $0.id.uuidString == selectedCategoryID }) {
            return match
        }
        return pool.first(where: { $0.limit > 0 }) ?? pool.first
    }

    var body: some View {
        let hide = snapshot.hideAmounts || config.hideAmounts

        if let cat = category {
            let hasLimit = cat.limit > 0
            let remaining = hasLimit ? cat.limit - cat.spent : .zero
            let isOver = hasLimit && remaining < 0
            let showRemaining = hasLimit && config.displayMode == .remaining
            let rawFrac = hasLimit ? NSDecimalNumber(decimal: cat.spent / cat.limit).doubleValue : 0
            let fillColor = hasLimit ? KandyWidgetColors.budgetStatusColor(forFraction: rawFrac) : KandyWidgetColors.sage
            let perDay: Decimal? = (hasLimit && remaining > 0)
                ? {
                    var raw = remaining / Decimal(max(1, snapshot.daysRemainingInMonth))
                    var rounded = Decimal()
                    NSDecimalRound(&rounded, &raw, 0, .plain)
                    return rounded
                }()
                : nil

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: cat.symbolName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(KandyWidgetColors.inkSecondary)
                    Text(cat.name.uppercased())
                        .font(.caption2.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(KandyWidgetColors.inkTertiary)
                        .lineLimit(1)
                }

                Text(showRemaining
                     ? "\(KandyWidgetFormat.money(abs(remaining), code: snapshot.homeCurrency, hidden: hide)) \(isOver ? "over" : "left")"
                     : KandyWidgetFormat.money(cat.spent, code: snapshot.homeCurrency, hidden: hide))
                    .font(.system(size: 24, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .foregroundStyle(KandyWidgetColors.inkPrimary)

                if hasLimit && config.showProgressBar {
                    GeometryReader { geo in
                        let w = max(0, geo.size.width)
                        let scale = isOver ? max(1.001, rawFrac) : 1.0
                        let budgetX = w * (1.0 / scale)
                        let fillW = min(w, max(4, w * (rawFrac / scale)))
                        ZStack(alignment: .leading) {
                            Capsule().fill(KandyWidgetColors.inset)
                            if isOver {
                                HStack(spacing: 0) {
                                    Rectangle()
                                        .fill(KandyWidgetColors.budgetRed.opacity(0.62))
                                        .frame(width: budgetX)
                                    Rectangle()
                                        .fill(KandyWidgetColors.budgetRedBright)
                                        .frame(width: max(0, w - budgetX))
                                }
                                .clipShape(Capsule())
                                Rectangle()
                                    .fill(KandyWidgetColors.surface)
                                    .frame(width: 3, height: 10)
                                    .offset(x: max(0, budgetX - 1.5))
                                Rectangle()
                                    .fill(KandyWidgetColors.inkPrimary)
                                    .frame(width: 1.75, height: 10)
                                    .offset(x: max(0, budgetX - 0.875))
                            } else {
                                Capsule()
                                    .fill(fillColor)
                                    .frame(width: fillW)
                            }
                        }
                    }
                    .frame(height: 6)

                    Text("\(KandyWidgetFormat.money(cat.spent, code: snapshot.homeCurrency, hidden: hide)) / \(KandyWidgetFormat.money(cat.limit, code: snapshot.homeCurrency, hidden: hide))")
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(KandyWidgetColors.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Divider().overlay(KandyWidgetColors.hairline)

                if config.showDailyAllowance, let perDay {
                    Text("\(KandyWidgetFormat.money(perDay, code: snapshot.homeCurrency, hidden: hide))/day left")
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(KandyWidgetColors.inkPrimary)
                } else {
                    Text(hasLimit ? (isOver ? "Over limit" : (showRemaining ? "\(Int((rawFrac * 100).rounded()))% of budget" : "\(KandyWidgetFormat.money(remaining, code: snapshot.homeCurrency, hidden: hide)) left")) : snapshot.monthLabel)
                        .font(.caption2)
                        .foregroundStyle(KandyWidgetColors.inkSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("CATEGORY")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(KandyWidgetColors.inkTertiary)
                Text("Set a category budget in Kandy.")
                    .font(.caption)
                    .foregroundStyle(KandyWidgetColors.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 2. Small (2×2): Spending Mix Donut

struct SpendingMixWidget: Widget {
    let kind = "SpendingMixWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SpendingMixWidgetIntent.self,
            provider: KandyConfiguredProvider<SpendingMixWidgetIntent>()
        ) { entry in
            SpendingMixWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.insights)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Spending Mix")
        .description("Monthly category donut chart with customizable center label.")
        .supportedFamilies([.systemSmall])
    }
}

struct SpendingMixWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: SpendingMixWidgetIntent

    var body: some View {
        let hide = snapshot.hideAmounts || config.hideAmounts
        let hasCap = snapshot.cap > 0
        let centerValue: Decimal? = {
            switch config.centerMode {
            case .spent: snapshot.spent
            case .remaining: hasCap ? abs(snapshot.remaining) : snapshot.spent
            case .hidden: nil
            }
        }()
        let centerText = centerValue.map { KandyWidgetFormat.money($0, code: snapshot.homeCurrency, hidden: hide) }
        let centerCaption: String? = {
            guard centerValue != nil else { return nil }
            switch config.centerMode {
            case .spent: return nil
            case .remaining: return hasCap ? (snapshot.remaining < 0 ? "over" : "left") : nil
            case .hidden: return nil
            }
        }()
        let top = snapshot.categorySlices.first

        VStack(spacing: 6) {
            if snapshot.categorySlices.isEmpty {
                Spacer()
                Text("No spending yet")
                    .font(.caption)
                    .foregroundStyle(KandyWidgetColors.inkSecondary)
                Spacer()
            } else {
                Chart(snapshot.categorySlices) { slice in
                    SectorMark(
                        angle: .value("Spend", NSDecimalNumber(decimal: slice.spent).doubleValue),
                        innerRadius: .ratio(0.68),
                        angularInset: 1.5
                    )
                    .cornerRadius(3)
                    .foregroundStyle(KandyWidgetColors.categoryColor(at: slice.colorIndex))
                }
                .chartLegend(.hidden)
                .chartBackground { _ in
                    if let centerText {
                        GeometryReader { geo in
                            let hole = min(geo.size.width, geo.size.height) * 0.68
                            VStack(spacing: 0) {
                                Text(centerText)
                                    .font(.system(size: KandyWidgetFormat.donutFontSize(for: centerText, holeDiameter: hole), weight: .regular, design: .serif))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.5)
                                    .foregroundStyle(KandyWidgetColors.inkPrimary)
                                if let centerCaption {
                                    Text(centerCaption)
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(KandyWidgetColors.inkSecondary)
                                }
                            }
                            .frame(width: hole * 0.84)
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if config.showTopCategory, let top {
                let pct = Int((top.share * 100).rounded())
                Text("Top: \(top.name) · \(pct)%")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(KandyWidgetColors.inkSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 3. Medium (4×2): Cumulative Pace Curve

struct CumulativePaceWidget: Widget {
    let kind = "CumulativePaceWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CumulativePaceWidgetIntent.self,
            provider: KandyConfiguredProvider<CumulativePaceWidgetIntent>()
        ) { entry in
            CumulativePaceWidgetView(snapshot: entry.snapshot, config: entry.configuration)
                .widgetURL(KandyWidgetDeepLink.insights)
                .containerBackground(KandyWidgetColors.surface, for: .widget)
        }
        .configurationDisplayName("Cumulative Pace")
        .description("Monthly cumulative spending curve versus budget pace.")
        .supportedFamilies([.systemMedium])
    }
}

struct CumulativePaceWidgetView: View {
    let snapshot: KandyWidgetSnapshot
    let config: CumulativePaceWidgetIntent

    var body: some View {
        let hide = snapshot.hideAmounts || config.hideAmounts
        let hasCap = snapshot.cap > 0
        let isOver = hasCap && snapshot.remaining < 0
        let showRemaining = hasCap && config.displayMode == .remaining
        let capDouble = NSDecimalNumber(decimal: snapshot.cap).doubleValue
        let values = snapshot.cumulativePoints.map { NSDecimalNumber(decimal: $0.cumulative).doubleValue }
        let maxPoint = values.max() ?? 0
        let yMax = max(10, max(capDouble, maxPoint) * 1.12)
        let totalDays = max(2, snapshot.daysInMonth)
        let lineGrad = KandyWidgetColors.cumulativeLineGradient(values: values, budget: capDouble)
        let areaGrad = KandyWidgetColors.cumulativeAreaGradient(values: values, budget: capDouble)

        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(showRemaining ? "\(snapshot.monthLabel.uppercased()) · \(isOver ? "OVER" : "LEFT")" : snapshot.monthLabel.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(KandyWidgetColors.inkTertiary)
                    .lineLimit(1)

                Text(KandyWidgetFormat.money(showRemaining ? abs(snapshot.remaining) : snapshot.spent, code: snapshot.homeCurrency, hidden: hide))
                    .font(.system(size: 28, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .foregroundStyle(KandyWidgetColors.inkPrimary)

                if config.showPriorMonthDelta {
                    deltaPill
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: 122, alignment: .leading)

            if snapshot.cumulativePoints.isEmpty {
                Text("No data yet")
                    .font(.caption2)
                    .foregroundStyle(KandyWidgetColors.inkSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Chart {
                    if capDouble > 0 {
                        RuleMark(y: .value("Budget", capDouble))
                            .foregroundStyle(KandyWidgetColors.inkPrimary.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1.2))
                    }

                    if config.showPaceLine && capDouble > 0 {
                        LineMark(
                            x: .value("Day", 1),
                            y: .value("Pace", 0),
                            series: .value("Series", "Pace")
                        )
                        .lineStyle(StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
                        .foregroundStyle(KandyWidgetColors.inkTertiary.opacity(0.7))

                        LineMark(
                            x: .value("Day", totalDays),
                            y: .value("Pace", capDouble),
                            series: .value("Series", "Pace")
                        )
                        .lineStyle(StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
                        .foregroundStyle(KandyWidgetColors.inkTertiary.opacity(0.7))
                    }

                    ForEach(snapshot.cumulativePoints) { pt in
                        let val = NSDecimalNumber(decimal: pt.cumulative).doubleValue
                        AreaMark(
                            x: .value("Day", pt.day),
                            y: .value("Spent", val)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(areaGrad)

                        LineMark(
                            x: .value("Day", pt.day),
                            y: .value("Spent", val),
                            series: .value("Series", "Spent")
                        )
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .foregroundStyle(lineGrad)
                    }
                }
                .chartXScale(domain: 1...totalDays)
                .chartYScale(domain: 0...yMax)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var deltaPill: some View {
        if let pct = snapshot.priorMonthDeltaPercent {
            let rounded = Int(pct.rounded())
            if rounded < 0 {
                Text("↓ \(abs(rounded))% vs \(snapshot.priorMonthLabel)")
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(KandyWidgetColors.sage)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(KandyWidgetColors.sageTint, in: Capsule())
            } else if rounded > 0 {
                Text("↑ \(rounded)% vs \(snapshot.priorMonthLabel)")
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(KandyWidgetColors.budgetOrange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(KandyWidgetColors.budgetOrangeTint, in: Capsule())
            } else {
                Text("Flat vs \(snapshot.priorMonthLabel)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(KandyWidgetColors.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(KandyWidgetColors.inset, in: Capsule())
            }
        }
    }
}

#Preview("Category Focus", as: .systemSmall) {
    CategoryFocusWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: SelectWidgetCategoryIntent())
}

#Preview("Spending Mix", as: .systemSmall) {
    SpendingMixWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: SpendingMixWidgetIntent())
}

#Preview("Cumulative Pace", as: .systemMedium) {
    CumulativePaceWidget()
} timeline: {
    KandyConfiguredEntry(date: .now, snapshot: .sample, configuration: CumulativePaceWidgetIntent())
}
