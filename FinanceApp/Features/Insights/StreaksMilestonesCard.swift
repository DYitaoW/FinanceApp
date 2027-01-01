import SwiftUI

/// Calm, encouraging Streaks & Milestones card highlighting no-spend discretionary days
/// (fixed bills & utilities excluded) and light earned milestone pills.
struct StreaksMilestonesCard: View {
    let summary: InsightsFlowCalculations.StreakSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                metricBox(
                    value: "\(summary.currentStreakDays)",
                    unit: summary.currentStreakDays == 1 ? "day" : "days",
                    label: "Current no-spend",
                    accent: summary.currentStreakDays >= 3 ? AppColor.sage : AppColor.inkPrimary
                )
                metricBox(
                    value: "\(summary.bestStreakDays)",
                    unit: summary.bestStreakDays == 1 ? "day" : "days",
                    label: "Best streak",
                    accent: AppColor.inkPrimary
                )
                metricBox(
                    value: "\(summary.noSpendDaysCount)",
                    unit: "of \(summary.elapsedDays)",
                    label: "No-spend days",
                    accent: AppColor.inkPrimary
                )
            }

            if !summary.milestones.isEmpty {
                Divider().overlay(AppColor.hairline)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(summary.milestones) { badge in
                            Label(badge.title, systemImage: badge.symbolName)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(badge.isHighlight ? AppColor.sage : AppColor.inkSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(badge.isHighlight ? AppColor.sageTint : AppColor.inset, in: Capsule())
                        }
                    }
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

    private func metricBox(value: String, unit: String, label: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.appCardAmount)
                    .monospacedDigit()
                    .foregroundStyle(accent)
                Text(unit)
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkTertiary)
                    .lineLimit(1)
            }
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppColor.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(AppColor.inset.opacity(0.6), in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
    }
}

#Preview("Light") {
    StreaksMilestonesCard(
        summary: .init(
            currentStreakDays: 4,
            bestStreakDays: 6,
            noSpendDaysCount: 11,
            elapsedDays: 24,
            milestones: [
                .init(id: "s", title: "6-day streak", symbolName: "flame.fill", isHighlight: true),
                .init(id: "u", title: "Under pace", symbolName: "checkmark.seal.fill", isHighlight: true),
                .init(id: "r", title: "Review clear", symbolName: "tray.fill", isHighlight: false)
            ]
        )
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    StreaksMilestonesCard(
        summary: .init(
            currentStreakDays: 2,
            bestStreakDays: 7,
            noSpendDaysCount: 9,
            elapsedDays: 20,
            milestones: [
                .init(id: "s", title: "7-day streak", symbolName: "flame.fill", isHighlight: true),
                .init(id: "sv", title: "Saved this period", symbolName: "target", isHighlight: false)
            ]
        )
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
