import SwiftUI

/// Smooth, warm editorial shimmer modifier respecting Reduce Motion.
struct ShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1.0

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content
                .overlay {
                    GeometryReader { geo in
                        let width = max(1, geo.size.width)
                        LinearGradient(
                            colors: [
                                .clear,
                                AppColor.surface.opacity(0.65),
                                .clear
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: width * 0.7)
                        .offset(x: phase * width * 1.4)
                    }
                    .clipped()
                    .allowsHitTesting(false)
                }
                .onAppear {
                    withAnimation(
                        .linear(duration: 1.25)
                        .repeatForever(autoreverses: false)
                    ) {
                        phase = 1.15
                    }
                }
        }
    }
}

extension View {
    func skeletonShimmer() -> some View {
        modifier(ShimmerModifier())
    }
}

/// Rounded placeholder bar matching Kandy's Alabaster / Warm Dark Espresso inset surface.
/// - Leave `width` and `widthFraction` nil to expand to the full available width.
/// - Set `widthFraction` (0...1) to size proportionally to the parent container width.
struct SkeletonBlock: View {
    var width: CGFloat? = nil
    var height: CGFloat = 14
    var cornerRadius: CGFloat = 6
    var widthFraction: CGFloat? = nil

    var body: some View {
        if let widthFraction {
            let clamped = min(1, max(0, widthFraction))
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(AppColor.inset)
                    .frame(width: max(0, geo.size.width * clamped), height: height)
                    .skeletonShimmer()
            }
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(AppColor.inset)
                .frame(width: width, height: height)
                .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
                .skeletonShimmer()
        }
    }
}

/// Card-shaped skeleton matching `AppColor.surface`, `AppMetrics.cardRadius`, and hairline borders.
/// All bar widths scale proportionally with the card's available width across small and large screens.
struct SkeletonCard: View {
    var chartHeight: CGFloat? = nil
    var rows: Int = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { geo in
                let w = max(0, geo.size.width)
                let pillWidth = min(84, max(52, w * 0.18))
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        SkeletonBlock(height: 14, widthFraction: 0.72)
                        SkeletonBlock(height: 10, widthFraction: 0.46)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    SkeletonBlock(width: pillWidth, height: 22, cornerRadius: 11)
                }
                .frame(width: w, height: geo.size.height, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 30)

            if let chartHeight {
                SkeletonBlock(height: chartHeight, cornerRadius: 12)
            }

            ForEach(0..<rows, id: \.self) { idx in
                GeometryReader { geo in
                    let w = max(0, geo.size.width)
                    let amountWidth = min(72, max(42, w * 0.16))
                    HStack(alignment: .center, spacing: 10) {
                        SkeletonBlock(width: 28, height: 28, cornerRadius: 8)
                        VStack(alignment: .leading, spacing: 5) {
                            SkeletonBlock(height: 11, widthFraction: idx % 2 == 0 ? 0.68 : 0.52)
                            SkeletonBlock(height: 9, widthFraction: 0.34)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        SkeletonBlock(width: amountWidth, height: 12)
                    }
                    .frame(width: w, height: geo.size.height, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 28)
            }
        }
        .padding(AppMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

/// Full Insights overview skeleton shown immediately on first entry while data loads.
/// Matches the exact card heights, padding, and spacing of real `InsightsView` cards while
/// scaling inner bars and the donut ring proportionally across small and large screens.
struct InsightsSkeletonContent: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Hero skeleton — matches InsightsHeroCard (AppMetrics.heroHeight & heroPadding)
            VStack(alignment: .leading, spacing: 12) {
                GeometryReader { geo in
                    let w = max(0, geo.size.width)
                    let leftPill = min(148, max(92, w * 0.36))
                    let rightPill = min(78, max(52, w * 0.19))
                    HStack(alignment: .center, spacing: 12) {
                        SkeletonBlock(width: leftPill, height: 24, cornerRadius: 12)
                        Spacer(minLength: 0)
                        SkeletonBlock(width: rightPill, height: 24, cornerRadius: 12)
                    }
                    .frame(width: w, height: geo.size.height, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 26)

                VStack(alignment: .leading, spacing: 6) {
                    SkeletonBlock(height: 38, cornerRadius: 10, widthFraction: 0.56)
                    GeometryReader { geo in
                        let w = max(0, geo.size.width)
                        HStack(spacing: 8) {
                            SkeletonBlock(width: min(120, max(72, w * 0.30)), height: 11)
                            Spacer(minLength: 8)
                            SkeletonBlock(width: min(88, max(54, w * 0.22)), height: 11)
                        }
                        .frame(width: w, height: geo.size.height, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 12)
                }

                Spacer(minLength: 0)

                Divider()
                    .overlay(AppColor.hairline)

                HStack(spacing: 8) {
                    SkeletonBlock(width: 14, height: 14, cornerRadius: 7)
                    SkeletonBlock(height: 12, widthFraction: 0.72)
                }
            }
            .padding(AppMetrics.heroPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: AppMetrics.heroHeight)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )

            // Timeframe pills skeleton
            SkeletonBlock(height: 36, cornerRadius: 18)

            // Pace chart skeleton
            SkeletonCard(chartHeight: 160, rows: 0)

            // Spending mix donut skeleton — matches CategoryPieChartCard (.compact) 148×148 ring & header
            VStack(alignment: .leading, spacing: 12) {
                GeometryReader { geo in
                    let w = max(0, geo.size.width)
                    let pillWidth = min(84, max(52, w * 0.18))
                    HStack(alignment: .center, spacing: 12) {
                        SkeletonBlock(height: 14, widthFraction: 0.50)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        SkeletonBlock(width: pillWidth, height: 22, cornerRadius: 11)
                    }
                    .frame(width: w, height: geo.size.height, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 22)

                GeometryReader { geo in
                    let w = max(0, geo.size.width)
                    let donutOuter = min(148, max(96, w * 0.44))
                    let ringWidth = donutOuter * 0.16
                    let ringDiameter = max(0, donutOuter - ringWidth)
                    let pctWidth = min(40, max(26, w * 0.10))
                    let spacing: CGFloat = w < 290 ? 12 : 16

                    HStack(alignment: .center, spacing: spacing) {
                        Circle()
                            .stroke(AppColor.inset, lineWidth: ringWidth)
                            .frame(width: ringDiameter, height: ringDiameter)
                            .padding(ringWidth / 2)
                            .frame(width: donutOuter, height: donutOuter)
                            .skeletonShimmer()

                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(0..<5, id: \.self) { idx in
                                HStack(alignment: .center, spacing: 7) {
                                    SkeletonBlock(width: 8, height: 8, cornerRadius: 4)
                                    SkeletonBlock(height: 11, widthFraction: idx % 2 == 0 ? 0.80 : 0.62)
                                    SkeletonBlock(width: pctWidth, height: 10)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(width: w, height: geo.size.height, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 148)
            }
            .padding(AppMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )

            // Merchants / Cash flow skeleton
            SkeletonCard(chartHeight: nil, rows: 3)
            SkeletonCard(chartHeight: 180, rows: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Light") {
    ScrollView {
        InsightsSkeletonContent()
            .padding(AppMetrics.screenMargin)
    }
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    ScrollView {
        InsightsSkeletonContent()
            .padding(AppMetrics.screenMargin)
    }
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
