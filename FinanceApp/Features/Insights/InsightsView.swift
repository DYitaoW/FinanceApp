import SwiftUI

/// Placeholder tab for charts, graphs, on-device AI assistant, and deals/discounts.
/// See `docs/pages/insights.md` for planned features.
struct InsightsView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Insights")
                        .font(.appScreenTitle)
                        .foregroundStyle(AppColor.inkPrimary)

                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppColor.inset)
                                .frame(width: 36, height: 36)
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                        }

                        Text("Coming soon")
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)

                        Spacer()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.cardPadding)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AppMetrics.screenMargin)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppColor.canvas)
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

#Preview("Light") {
    InsightsView()
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    InsightsView()
        .preferredColorScheme(.dark)
}
