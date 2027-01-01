import Charts
import Foundation
import SwiftUI

/// Interactive donut pie chart showing spend per category alongside monthly budget caps.
/// - `.compact`: Smaller side-by-side donut (`152×152pt`) with top 5 legend rows for the Insights overview.
/// - `.expanded`: Larger centered donut (`224×224pt`) with the full guide stacked below showing actual spend per category.
struct CategoryPieChartCard: View {
    enum Style {
        case compact
        case expanded
    }

    let slices: [InsightsCalculations.CategorySlice]
    let totalSpent: Decimal
    let overallBudget: Decimal
    let homeCurrency: String
    var style: Style = .compact
    var showChevron: Bool = false
    /// Optional source transactions and period so tapping a category in `.expanded` mode
    /// expands inline to show its matching transactions.
    var transactions: [Transaction] = []
    var period: BudgetCalculations.BudgetPeriod? = nil

    @State private var selectedSliceID: String?

    private var selectedSlice: InsightsCalculations.CategorySlice? {
        guard let selectedSliceID else { return nil }
        return slices.first { $0.id == selectedSliceID }
    }

    private var topSlice: InsightsCalculations.CategorySlice? {
        slices.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Spending by category")
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)

                    if let top = topSlice {
                        Text("Top: \(top.name) · \(BudgetCalculations.compactCurrency(top.spent, code: homeCurrency))")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: 6) {
                    if overallBudget > 0 {
                        let frac = BudgetCalculations.rawFraction(totalSpent, of: overallBudget)
                        let pct = Int((frac * 100).rounded())
                        Text("\(pct)% of budget spent so far")
                            .font(.appPill)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(AppColor.budgetStatusColor(forFraction: frac))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(AppColor.budgetStatusTint(forFraction: frac), in: Capsule())
                    }

                    if showChevron {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                }
            }

            if slices.isEmpty {
                Text("No spending yet this month.")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
            } else if style == .compact {
                compactBody
            } else {
                expandedBody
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

    // MARK: - Compact Overview Layout

    private var compactBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                donutChart(innerRatio: 0.68, showHint: false)
                    .frame(width: 148, height: 148)

                VStack(alignment: .leading, spacing: 9) {
                    ForEach(slices.prefix(5)) { slice in
                        HStack(spacing: 7) {
                            Circle()
                                .fill(InsightsCalculations.categoryColor(at: slice.colorIndex))
                                .frame(width: 8, height: 8)

                            Text(slice.name)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            let sharePct = Int((slice.share * 100).rounded())
                            Text("\(sharePct)%")
                                .font(.caption2.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                    }

                    if slices.count > 5 {
                        Text("+\(slices.count - 5) more")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.leading, 15)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if overallBudget > 0 {
                Divider()
                    .overlay(AppColor.hairline)

                HStack {
                    Text("Overall budget")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)
                    Spacer()
                    Text("\(BudgetCalculations.compactCurrency(totalSpent, code: homeCurrency)) / \(BudgetCalculations.compactCurrency(overallBudget, code: homeCurrency))")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }

                PacingBarView(
                    spentFraction: BudgetCalculations.ratio(totalSpent, of: overallBudget),
                    rawFraction: BudgetCalculations.rawFraction(totalSpent, of: overallBudget),
                    useThresholds: true,
                    barHeight: 7
                )
            }
        }
    }

    // MARK: - Expanded Detail Layout

    private var expandedBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            donutChart(innerRatio: 0.72, showHint: true)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .padding(.vertical, 4)

            if overallBudget > 0 {
                VStack(spacing: 6) {
                    HStack {
                        Text("Overall budget")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Text("\(BudgetCalculations.compactCurrency(totalSpent, code: homeCurrency)) / \(BudgetCalculations.compactCurrency(overallBudget, code: homeCurrency))")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                    }

                    PacingBarView(
                        spentFraction: BudgetCalculations.ratio(totalSpent, of: overallBudget),
                        rawFraction: BudgetCalculations.rawFraction(totalSpent, of: overallBudget),
                        useThresholds: true,
                        barHeight: 8
                    )
                }
            }

            Divider()
                .overlay(AppColor.hairline)

            // Full Category Breakdown used as the guide for the expanded pie chart
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    if index > 0 {
                        Divider()
                            .overlay(AppColor.hairline)
                            .padding(.leading, 50)
                    }
                    expandedLegendRow(for: slice)
                }
            }
        }
    }

    // MARK: - Shared Donut Chart

    @ViewBuilder
    private func donutChart(innerRatio: CGFloat, showHint: Bool) -> some View {
        let base = Chart(slices) { slice in
            let isDimmed = style == .expanded && selectedSliceID != nil && selectedSliceID != slice.id
            SectorMark(
                angle: .value("Spend", NSDecimalNumber(decimal: slice.spent).doubleValue),
                innerRadius: .ratio(innerRatio),
                angularInset: 1.5
            )
            .cornerRadius(style == .expanded ? 5 : 4)
            .foregroundStyle(InsightsCalculations.categoryColor(at: slice.colorIndex).opacity(isDimmed ? 0.30 : 1.0))
        }
        .chartBackground { proxy in
            GeometryReader { geo in
                let innerDiameter = min(geo.size.width, geo.size.height) * innerRatio
                let centerSize = innerDiameter * 0.82
                let isExpanded = (style == .expanded)
                let displayedAmount = (isExpanded ? selectedSlice?.spent : nil) ?? totalSpent
                let amountText = BudgetCalculations.compactCurrency(displayedAmount, code: homeCurrency)
                let amountFontSize = donutAmountFontSize(for: amountText, innerDiameter: innerDiameter, isExpanded: isExpanded)

                VStack(spacing: isExpanded ? 3 : 1) {
                    if isExpanded, let active = selectedSlice {
                        Text(active.name)
                            .font(.system(size: min(12, centerSize * 0.11), weight: .medium))
                            .foregroundStyle(AppColor.inkSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)

                        Text(amountText)
                            .font(.appDisplay(amountFontSize))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.45)

                        if active.budgetLimit > 0 {
                            let pct = Int((active.budgetFraction * 100).rounded())
                            Text("\(pct)% of \(BudgetCalculations.compactCurrency(active.budgetLimit, code: homeCurrency))")
                                .font(.system(size: min(12, centerSize * 0.10), weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.budgetStatusColor(forFraction: active.budgetFraction))
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        } else {
                            let sharePct = Int((active.share * 100).rounded())
                            Text("\(sharePct)% of spend")
                                .font(.system(size: min(12, centerSize * 0.10)))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkTertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    } else {
                        Text(isExpanded ? "TOTAL SPENT" : "TOTAL")
                            .font(.system(size: isExpanded ? 10 : 8, weight: .semibold))
                            .tracking(isExpanded ? 0.8 : 0.5)
                            .foregroundStyle(AppColor.inkTertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        Text(amountText)
                            .font(.appDisplay(amountFontSize))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.45)

                        if showHint {
                            Text("Tap a slice")
                                .font(.system(size: min(11, centerSize * 0.09)))
                                .foregroundStyle(AppColor.inkTertiary)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(width: max(0, centerSize))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            .allowsHitTesting(false)
        }

        if style == .expanded {
            base.overlay {
                GeometryReader { geo in
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            SpatialTapGesture()
                                .onEnded { value in
                                    handleDonutTap(at: value.location, in: geo.size, innerRatio: innerRatio)
                                }
                        )
                }
            }
        } else {
            base
        }
    }

    private func expandedLegendRow(for slice: InsightsCalculations.CategorySlice) -> some View {
        let isSelected = selectedSliceID == slice.id
        let sharePct = Int((slice.share * 100).rounded())
        let hasBudget = slice.budgetLimit > 0
        let fillFraction = hasBudget ? min(1, slice.budgetFraction) : slice.share
        let sliceColor = InsightsCalculations.categoryColor(at: slice.colorIndex)
        let sliceTransactions = isSelected ? transactions(for: slice) : []

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.22)) {
                    selectedSliceID = isSelected ? nil : slice.id
                }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AppColor.inset)
                            .frame(width: 38, height: 38)
                        Image(systemName: slice.symbolName)
                            .font(.subheadline)
                            .foregroundStyle(sliceColor)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(sliceColor)
                                .frame(width: 8, height: 8)

                            Text(slice.name)
                                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .lineLimit(1)

                            Text("\(sharePct)%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppColor.inkTertiary)

                            Spacer(minLength: 6)

                            if hasBudget {
                                HStack(spacing: 3) {
                                    Text(BudgetCalculations.compactCurrency(slice.spent, code: homeCurrency))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(AppColor.budgetStatusColor(forFraction: slice.budgetFraction))
                                    Text("/ \(BudgetCalculations.compactCurrency(slice.budgetLimit, code: homeCurrency))")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(AppColor.inkTertiary)
                                }
                            } else {
                                Text(BudgetCalculations.compactCurrency(slice.spent, code: homeCurrency))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkPrimary)
                            }

                            if period != nil {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(AppColor.inkTertiary)
                                    .rotationEffect(.degrees(isSelected ? 180 : 0))
                                    .padding(.leading, 2)
                            }
                        }

                        PacingBarView(
                            spentFraction: fillFraction,
                            rawFraction: hasBudget ? slice.budgetFraction : slice.share,
                            useThresholds: hasBudget,
                            barHeight: 7
                        )
                    }
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isSelected, period != nil {
                Divider()
                    .overlay(AppColor.hairline.opacity(0.85))
                    .padding(.horizontal, 8)

                expandedTransactionsList(for: sliceTransactions)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            }
        }
        .background(
            isSelected ? AppColor.inset.opacity(0.55) : Color.clear,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isSelected ? AppColor.hairline.opacity(0.9) : Color.clear, lineWidth: AppMetrics.hairlineWidth)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.vertical, isSelected ? 4 : 0)
    }

    private func transactions(for slice: InsightsCalculations.CategorySlice) -> [Transaction] {
        guard let period else { return [] }
        return transactions.filter { tx in
            guard tx.isCountedInSpending,
                  tx.occurredAt >= period.start,
                  tx.occurredAt < period.end else {
                return false
            }
            if let catID = slice.categoryID {
                return tx.matchesCategory(id: catID)
            }
            return !tx.isSplit && tx.category == nil
        }
    }

    @ViewBuilder
    private func expandedTransactionsList(for items: [Transaction]) -> some View {
        if items.isEmpty {
            Text("No transactions in this period.")
                .font(.caption)
                .foregroundStyle(AppColor.inkTertiary)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(items.count == 1 ? "1 TRANSACTION FOUND" : "\(items.count) TRANSACTIONS FOUND")
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(AppColor.inkTertiary)
                    .padding(.horizontal, 10)
                    .padding(.top, 9)
                    .padding(.bottom, 5)

                ForEach(Array(items.enumerated()), id: \.element.id) { idx, tx in
                    NavigationLink {
                        TransactionDetailView(transaction: tx)
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tx.cleanMerchant)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .lineLimit(1)

                                HStack(spacing: 5) {
                                    Text(tx.occurredAt.formatted(.dateTime.month(.abbreviated).day()))
                                        .font(.caption2)
                                        .foregroundStyle(AppColor.inkTertiary)

                                    Text("·")
                                        .font(.caption2)
                                        .foregroundStyle(AppColor.inkTertiary)

                                    Text(tx.direction.displayName)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(tx.direction == .refund ? AppColor.refund : AppColor.inkSecondary)

                                    if let cardLabel = tx.cardAccount?.shortLabel {
                                        Text("·")
                                            .font(.caption2)
                                            .foregroundStyle(AppColor.inkTertiary)

                                        Text(cardLabel)
                                            .font(.caption2)
                                            .foregroundStyle(AppColor.inkTertiary)
                                            .lineLimit(1)
                                    }
                                }
                            }

                            Spacer(minLength: 8)

                            Text(formatCurrency(tx.amountInCurrency(homeCurrency) ?? tx.amount, code: homeCurrency))
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(tx.direction == .refund ? AppColor.refund : AppColor.inkPrimary)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
                    .buttonStyle(.plain)

                    if idx < items.count - 1 {
                        Divider()
                            .overlay(AppColor.hairline.opacity(0.75))
                            .padding(.horizontal, 10)
                    }
                }
            }
            .padding(.bottom, 6)
        }
    }

    private func donutAmountFontSize(for text: String, innerDiameter: CGFloat, isExpanded: Bool) -> CGFloat {
        let baseMax: CGFloat = isExpanded ? min(46, innerDiameter * 0.28) : min(24, innerDiameter * 0.28)
        let centerWidth = innerDiameter * 0.82 * 0.94
        // Weight narrow punctuation (`.`, `,`, spaces) at ~0.48× of a digit width so
        // amounts look full and balanced while never touching the inner ring.
        let effectiveUnits = max(3.0, text.reduce(0.0) { partial, ch in
            if ch == "." || ch == "," || ch == " " {
                return partial + 0.48
            }
            return partial + 1.0
        })
        let fitByWidth = centerWidth / (CGFloat(effectiveUnits) * 0.60)
        return max(10, min(baseMax, fitByWidth))
    }

    private func handleDonutTap(at location: CGPoint, in size: CGSize, innerRatio: CGFloat) {
        let cx = size.width / 2
        let cy = size.height / 2
        let dx = location.x - cx
        let dy = location.y - cy
        let dist = hypot(dx, dy)
        let outerR = min(size.width, size.height) / 2
        let innerR = outerR * innerRatio

        // Tapping the center hole resets selection back to Total Spent.
        if dist < innerR * 0.92 {
            withAnimation(.easeInOut(duration: 0.16)) {
                selectedSliceID = nil
            }
            return
        }

        // Ignore taps outside the donut ring.
        guard dist <= outerR * 1.06 else { return }

        // Clockwise angle from 12 o'clock in [0, 2π).
        var angle = atan2(Double(dx), Double(-dy))
        if angle < 0 {
            angle += 2 * .pi
        }
        let fraction = angle / (2 * .pi)
        let total = slices.reduce(0.0) { $0 + max(0, NSDecimalNumber(decimal: $1.spent).doubleValue) }
        guard total > 0 else { return }

        let targetValue = fraction * total
        var cumulative = 0.0
        for slice in slices {
            cumulative += max(0, NSDecimalNumber(decimal: slice.spent).doubleValue)
            if targetValue <= cumulative {
                withAnimation(.easeInOut(duration: 0.16)) {
                    selectedSliceID = (selectedSliceID == slice.id) ? nil : slice.id
                }
                return
            }
        }
    }
}

#Preview("Compact Light") {
    let slices: [InsightsCalculations.CategorySlice] = [
        .init(id: "1", categoryID: nil, name: "Groceries", symbolName: "cart", spent: 420, budgetLimit: 500, share: 0.42, budgetFraction: 0.84, colorIndex: 0),
        .init(id: "2", categoryID: nil, name: "Dining", symbolName: "fork.knife", spent: 260, budgetLimit: 300, share: 0.26, budgetFraction: 0.87, colorIndex: 1),
        .init(id: "3", categoryID: nil, name: "Bills & Utilities", symbolName: "bolt", spent: 190, budgetLimit: 250, share: 0.19, budgetFraction: 0.76, colorIndex: 2),
        .init(id: "4", categoryID: nil, name: "Coffee & Drinks", symbolName: "cup.and.saucer", spent: 130, budgetLimit: 0, share: 0.13, budgetFraction: 0, colorIndex: 3)
    ]
    return CategoryPieChartCard(slices: slices, totalSpent: 1000, overallBudget: 1600, homeCurrency: "USD", style: .compact, showChevron: true)
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Expanded Warm Dark") {
    let slices: [InsightsCalculations.CategorySlice] = [
        .init(id: "1", categoryID: nil, name: "Groceries", symbolName: "cart", spent: 420, budgetLimit: 500, share: 0.42, budgetFraction: 0.84, colorIndex: 0),
        .init(id: "2", categoryID: nil, name: "Dining", symbolName: "fork.knife", spent: 260, budgetLimit: 200, share: 0.26, budgetFraction: 1.3, colorIndex: 1),
        .init(id: "3", categoryID: nil, name: "Other", symbolName: "tag", spent: 120, budgetLimit: 0, share: 0.12, budgetFraction: 0, colorIndex: 2)
    ]
    return CategoryPieChartCard(slices: slices, totalSpent: 800, overallBudget: 1200, homeCurrency: "USD", style: .expanded)
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
