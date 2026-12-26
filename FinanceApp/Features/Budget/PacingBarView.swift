import SwiftUI

/// Reusable slim editorial progress bar with optional Bills Reserve sand segment,
/// optional vertical `Today` pacing tick marker, and optional 4-tier budget color thresholds.
struct PacingBarView: View {
    let spentFraction: Double
    var reserveFraction: Double = 0
    var paceFraction: Double?
    var rawFraction: Double?
    var useThresholds: Bool = false
    var showTodayLabel: Bool = false
    var barHeight: CGFloat = 8

    private var trackColor: Color {
        AppColor.inset
    }

    private var reserveColor: Color {
        Color.dynamic(light: 0xD6CFC1, dark: 0x5B5E55)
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
            let safeReserve = reserveFraction.isFinite ? max(0, min(1, reserveFraction)) : 0
            let spentWidth = width * safeSpent
            let reserveWidth = min(max(0, width - spentWidth), width * safeReserve)
            let barCenterY = (barHeight + 10) / 2

            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(trackColor)
                    .frame(width: width, height: barHeight)
                    .offset(y: barCenterY - barHeight / 2)

                if reserveWidth > 0 {
                    Rectangle()
                        .fill(reserveColor)
                        .frame(width: reserveWidth, height: barHeight)
                        .offset(x: spentWidth, y: barCenterY - barHeight / 2)
                        .clipShape(Capsule())
                }

                if spentWidth > 0 {
                    Capsule()
                        .fill(fillColor)
                        .frame(width: spentWidth, height: barHeight)
                        .offset(y: barCenterY - barHeight / 2)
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
                        Text("Today")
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
