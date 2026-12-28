import SwiftUI

/// Reusable slim editorial progress bar with optional Bills Reserve sand segment,
/// optional vertical `Today` pacing tick marker, and optional 4-tier budget color thresholds.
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
        let hasTodayLabel = showTodayLabel && paceFraction != nil
        let totalHeight: CGFloat = hasTodayLabel ? barHeight + 24 : barHeight + 10

        GeometryReader { geo in
            let rawWidth = geo.size.width
            let width = rawWidth.isFinite ? max(0, rawWidth) : 0
            let safeSpent = spentFraction.isFinite ? max(0, min(1, spentFraction)) : 0
            let safeToday = todayFraction.isFinite ? max(0, min(1, todayFraction)) : 0
            let safeReserve = reserveFraction.isFinite ? max(0, min(1, reserveFraction)) : 0
            let spentWidth = width * safeSpent
            let todayWidth = min(max(0, width - spentWidth), width * safeToday)
            let reserveWidth = min(max(0, width - spentWidth - todayWidth), width * safeReserve)
            let combinedWidth = min(width, spentWidth + todayWidth + reserveWidth)
            let barCenterY = (barHeight + 10) / 2

            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(trackColor)
                    .frame(width: width, height: barHeight)
                    .offset(y: barCenterY - barHeight / 2)

                if combinedWidth > 0 {
                    ZStack(alignment: .leading) {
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
                    .frame(width: combinedWidth, height: barHeight, alignment: .leading)
                    .clipShape(Capsule())
                    .offset(y: barCenterY - barHeight / 2)
                }

                // Subtle payday pacing guide ticks (visually softer than `Today`).
                ForEach(Array(paydayFractions.enumerated()), id: \.offset) { _, frac in
                    if frac.isFinite {
                        let clamped = max(0, min(1, frac))
                        let x = max(0, min(max(0, width - 2), width * clamped - 1))
                        Capsule()
                            .fill(AppColor.sage.opacity(0.65))
                            .frame(width: 2, height: barHeight + 6)
                            .offset(x: x, y: 2)
                    }
                }

                if let paceFraction, paceFraction.isFinite {
                    let clampedPace = max(0, min(1, paceFraction))
                    let tickX = width * clampedPace
                    let safeTickX = max(0, min(max(0, width - 1.5), tickX - 0.75))
                    Rectangle()
                        .fill(AppColor.inkPrimary.opacity(0.65))
                        .frame(width: 1.5, height: barHeight + 10)
                        .offset(x: safeTickX, y: 0)

                    if showTodayLabel {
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
        }
        .frame(height: totalHeight)
    }
}

#Preview("Light") {
    VStack(spacing: 24) {
        PacingBarView(spentFraction: 0.45, reserveFraction: 0.09, paceFraction: 0.75, rawFraction: 0.54, useThresholds: true, showTodayLabel: true, barHeight: 12)
        PacingBarView(spentFraction: 0.70, paceFraction: 0.75, rawFraction: 0.70, useThresholds: true)
        PacingBarView(spentFraction: 0.88, paceFraction: 0.75, rawFraction: 0.88, useThresholds: true)
        PacingBarView(spentFraction: 1.0, paceFraction: 0.75, rawFraction: 1.12, useThresholds: true)
        PacingBarView(spentFraction: 1.0, useThresholds: false)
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
        PacingBarView(spentFraction: 1.0, paceFraction: 0.75, rawFraction: 1.12, useThresholds: true)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
