import SwiftUI

/// Reusable slim editorial progress bar with optional Bills Reserve sand segment,
/// optional vertical `Today` pacing tick marker, 4-tier budget color thresholds,
/// and dynamic over-budget rescaling with a crisp **Budget** guideline separating
/// budgeted spend from extra spend over the limit.
struct PacingBarView: View {
    let spentFraction: Double
    var todayFraction: Double = 0
    var reserveFraction: Double = 0
    var paceFraction: Double?
    var paydayFractions: [Double] = []
    var rawFraction: Double?
    var useThresholds: Bool = false
    var showTodayLabel: Bool = false
    var paceLabel: String = "Today"
    var barHeight: CGFloat = 8

    private var trackColor: Color {
        AppColor.inset
    }

    private var reserveColor: Color {
        AppColor.reserve
    }

    private var fillColor: Color {
        guard useThresholds else { return AppColor.sage }
        return AppColor.budgetStatusColor(forFraction: rawFraction ?? spentFraction)
    }

    var body: some View {
        let safeSpentRaw = spentFraction.isFinite ? max(0, spentFraction) : 0
        let safeTodayRaw = todayFraction.isFinite ? max(0, todayFraction) : 0
        let safeReserveRaw = reserveFraction.isFinite ? max(0, reserveFraction) : 0
        let sumRaw = safeSpentRaw + safeTodayRaw + safeReserveRaw
        let effectiveTotal = max(sumRaw, (rawFraction?.isFinite == true ? max(0, rawFraction!) : 0))
        let isOverBudget = useThresholds && effectiveTotal > 1.001
        let scale = isOverBudget ? effectiveTotal : 1.0

        let hasAnyLabel = showTodayLabel && (paceFraction != nil || isOverBudget)
        let totalHeight: CGFloat = hasAnyLabel ? barHeight + 24 : barHeight + 10

        GeometryReader { geo in
            let rawWidth = geo.size.width
            let width = rawWidth.isFinite ? max(0, rawWidth) : 0
            let barCenterY = (barHeight + 10) / 2

            // Rescaled segment widths (when over budget, denominator expands to `effectiveTotal`).
            let budgetX = isOverBudget ? width * (1.0 / scale) : width
            let spentWidth = min(width, width * (safeSpentRaw / scale))
            let todayWidth = min(max(0, width - spentWidth), width * (safeTodayRaw / scale))
            let reserveWidth = min(max(0, width - spentWidth - todayWidth), width * (safeReserveRaw / scale))
            let combinedWidth = min(width, max(spentWidth + todayWidth + reserveWidth, isOverBudget ? width : 0))

            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(trackColor)
                    .frame(width: width, height: barHeight)
                    .offset(y: barCenterY - barHeight / 2)

                if combinedWidth > 0 {
                    ZStack(alignment: .leading) {
                        if isOverBudget {
                            // Budgeted base (`0 → budgetX`) softly muted, extra spend (`budgetX → width`) bright red.
                            Rectangle()
                                .fill(AppColor.budgetRed.opacity(0.62))
                                .frame(width: budgetX, height: barHeight)

                            Rectangle()
                                .fill(AppColor.budgetRedBright)
                                .frame(width: max(0, width - budgetX), height: barHeight)
                                .offset(x: budgetX)

                            // Preserve today's blue segment inside the total bar if present.
                            if todayWidth > 0 {
                                let clampedTodayStart = min(spentWidth, max(0, width - todayWidth))
                                Rectangle()
                                    .fill(AppColor.todaySpend)
                                    .frame(width: todayWidth, height: barHeight)
                                    .offset(x: clampedTodayStart)
                            }

                            // Preserve upcoming bills sand segment cleanly if present.
                            if reserveWidth > 0 {
                                let clampedReserveStart = max(0, width - reserveWidth)
                                Rectangle()
                                    .fill(reserveColor)
                                    .frame(width: reserveWidth, height: barHeight)
                                    .offset(x: clampedReserveStart)
                            }
                        } else {
                            if spentWidth > 0 {
                                Rectangle()
                                    .fill(fillColor)
                                    .frame(width: spentWidth, height: barHeight)
                            }

                            if todayWidth > 0 {
                                Rectangle()
                                    .fill(AppColor.todaySpend)
                                    .frame(width: todayWidth, height: barHeight)
                                    .offset(x: spentWidth)
                            }

                            if reserveWidth > 0 {
                                Rectangle()
                                    .fill(reserveColor)
                                    .frame(width: reserveWidth, height: barHeight)
                                    .offset(x: spentWidth + todayWidth)
                            }
                        }
                    }
                    .frame(width: combinedWidth, height: barHeight, alignment: .leading)
                    .clipShape(Capsule())
                    .offset(y: barCenterY - barHeight / 2)
                }

                // Subtle payday pacing guide ticks (rescaled inside the budget region).
                ForEach(Array(paydayFractions.enumerated()), id: \.offset) { _, frac in
                    if frac.isFinite {
                        let clamped = max(0, min(1, frac))
                        let x = max(0, min(max(0, width - 2), width * (clamped / scale) - 1))
                        Capsule()
                            .fill(AppColor.sage.opacity(0.65))
                            .frame(width: 2, height: barHeight + 6)
                            .offset(x: x, y: 2)
                    }
                }

                // Optional `Today` / pacing dotted vertical marker (rescaled relative to the Budget line when over budget).
                if let paceFraction, paceFraction.isFinite {
                    let clampedPace = max(0, min(1, paceFraction))
                    let tickX = width * (clampedPace / scale)
                    let safeTickX = max(0, min(max(0, width - 2), tickX - 1))
                    DottedVerticalLine()
                        .stroke(
                            AppColor.inkPrimary.opacity(0.75),
                            style: StrokeStyle(lineWidth: 1.75, lineCap: .round, dash: [2, 2.5])
                        )
                        .frame(width: 2, height: barHeight + 10)
                        .offset(x: safeTickX, y: 0)

                    if showTodayLabel {
                        let hidePaceLabelForOverlap = isOverBudget && abs(tickX - budgetX) < 34
                        if !hidePaceLabelForOverlap {
                            let minX: CGFloat = min(18, width / 2)
                            let maxX: CGFloat = max(minX, width - 18)
                            let labelX = min(max(tickX, minX), maxX)
                            Text(paceLabel)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(AppColor.inkTertiary)
                                .fixedSize()
                                .position(x: labelX, y: barHeight + 18)
                        }
                    }
                }

                // Crisp vertical **Budget** guideline separating 100% budget from extra spend.
                if isOverBudget {
                    let safeBudgetX = max(0, min(max(0, width - 2), budgetX - 1))
                    Rectangle()
                        .fill(AppColor.surface)
                        .frame(width: 3.5, height: barHeight + 10)
                        .offset(x: max(0, safeBudgetX - 0.75), y: 0)
                    Rectangle()
                        .fill(AppColor.inkPrimary)
                        .frame(width: 2, height: barHeight + 10)
                        .offset(x: safeBudgetX, y: 0)

                    if showTodayLabel {
                        let minX: CGFloat = min(22, width / 2)
                        let maxX: CGFloat = max(minX, width - 22)
                        let labelX = min(max(budgetX, minX), maxX)
                        Text("Budget")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AppColor.inkPrimary)
                            .fixedSize()
                            .position(x: labelX, y: barHeight + 18)
                    }
                }
            }
        }
        .frame(height: totalHeight)
    }
}

/// Crisp dotted vertical pacing line for budget progress bars.
nonisolated struct DottedVerticalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

#Preview("Light") {
    VStack(spacing: 24) {
        PacingBarView(spentFraction: 0.45, reserveFraction: 0.09, paceFraction: 0.75, rawFraction: 0.54, useThresholds: true, showTodayLabel: true, barHeight: 12)
        PacingBarView(spentFraction: 0.70, paceFraction: 0.75, rawFraction: 0.70, useThresholds: true)
        PacingBarView(spentFraction: 0.88, paceFraction: 0.75, rawFraction: 0.88, useThresholds: true)
        PacingBarView(spentFraction: 1.0, paceFraction: 0.75, rawFraction: 1.28, useThresholds: true, showTodayLabel: true, barHeight: 12)
        PacingBarView(spentFraction: 1.25, todayFraction: 0.12, reserveFraction: 0.15, paceFraction: 0.65, rawFraction: 1.52, useThresholds: true, showTodayLabel: true, barHeight: 12)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    VStack(spacing: 24) {
        PacingBarView(spentFraction: 0.45, reserveFraction: 0.09, paceFraction: 0.75, rawFraction: 0.54, useThresholds: true, showTodayLabel: true, barHeight: 12)
        PacingBarView(spentFraction: 0.70, paceFraction: 0.75, rawFraction: 0.70, useThresholds: true)
        PacingBarView(spentFraction: 0.88, paceFraction: 0.75, rawFraction: 0.88, useThresholds: true)
        PacingBarView(spentFraction: 1.0, paceFraction: 0.75, rawFraction: 1.28, useThresholds: true, showTodayLabel: true, barHeight: 12)
        PacingBarView(spentFraction: 1.25, todayFraction: 0.12, reserveFraction: 0.15, paceFraction: 0.65, rawFraction: 1.52, useThresholds: true, showTodayLabel: true, barHeight: 12)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
