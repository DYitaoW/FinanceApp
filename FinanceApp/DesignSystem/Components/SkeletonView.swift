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
struct SkeletonBlock: View {
    var width: CGFloat? = nil
    var height: CGFloat = 14
    var cornerRadius: CGFloat = 6

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(AppColor.inset)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .skeletonShimmer()
    }
}

/// Card-shaped skeleton matching `AppColor.surface`, `AppMetrics.cardRadius`, and hairline borders.
struct SkeletonCard: View {
    var chartHeight: CGFloat? = nil
    var rows: Int = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    SkeletonBlock(width: 130, height: 14)
                    SkeletonBlock(width: 86, height: 10)
                }
                Spacer()
                SkeletonBlock(width: 62, height: 22, cornerRadius: 11)
            }

            if let chartHeight {
                SkeletonBlock(height: chartHeight, cornerRadius: 12)
            }

            ForEach(0..<rows, id: \.self) { idx in
                HStack(spacing: 10) {
                    SkeletonBlock(width: 28, height: 28, cornerRadius: 8)
                    VStack(alignment: .leading, spacing: 5) {
                        SkeletonBlock(width: idx % 2 == 0 ? 120 : 94, height: 11)
                        SkeletonBlock(width: 60, height: 9)
                    }
                    Spacer()
                    SkeletonBlock(width: 48, height: 12)
                }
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
struct InsightsSkeletonContent: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Hero skeleton
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SkeletonBlock(width: 110, height: 22, cornerRadius: 11)
                    Spacer()
                    SkeletonBlock(width: 58, height: 22, cornerRadius: 11)
                }
                SkeletonBlock(width: 175, height: 38, cornerRadius: 10)
                SkeletonBlock(width: 210, height: 12)
            }
            .padding(AppMetrics.heroPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )

            // Timeframe pills skeleton
            SkeletonBlock(height: 36, cornerRadius: 18)

            // Pace chart skeleton
            SkeletonCard(chartHeight: 160, rows: 0)

            // Spending mix donut skeleton
            HStack(spacing: 16) {
                Circle()
                    .stroke(AppColor.inset, lineWidth: 20)
                    .frame(width: 128, height: 128)
                    .skeletonShimmer()
                    .padding(10)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(0..<4, id: \.self) { _ in
                        HStack {
                            SkeletonBlock(width: 82, height: 11)
                            Spacer()
                            SkeletonBlock(width: 30, height: 11)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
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
