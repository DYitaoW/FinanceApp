import Foundation
import SwiftUI

/// Compact Home summary card representing a Trip Mode tracking group.
struct TripCard: View {
    let trip: Trip
    let spent: Decimal
    let transactionCount: Int
    let homeCurrency: String

    private var status: String {
        trip.statusLabel()
    }

    private var hasBudget: Bool {
        trip.budgetAmount > 0
    }

    private var rawFraction: Double {
        BudgetCalculations.rawFraction(spent, of: trip.budgetAmount)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppColor.inset)
                        .frame(width: 36, height: 36)
                    Image(systemName: trip.symbolName)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(trip.name)
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)
                            .lineLimit(1)

                        Text(status)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(status == "Active" ? AppColor.sage : AppColor.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(status == "Active" ? AppColor.sageTint : AppColor.inset, in: Capsule())
                    }

                    Text("\(trip.dateRangeLabel) · \(transactionCount == 1 ? "1 charge" : "\(transactionCount) charges")")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)
                }

                Spacer(minLength: 6)

                VStack(alignment: .trailing, spacing: 1) {
                    Text(BudgetCalculations.compactCurrency(spent, code: homeCurrency))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(hasBudget ? AppColor.budgetStatusColor(forFraction: rawFraction) : AppColor.inkPrimary)

                    if hasBudget {
                        Text("of \(BudgetCalculations.compactCurrency(trip.budgetAmount, code: homeCurrency))")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColor.inkTertiary)
            }

            if hasBudget {
                PacingBarView(
                    spentFraction: min(1, rawFraction),
                    rawFraction: rawFraction,
                    useThresholds: true,
                    barHeight: 6
                )
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

#Preview("Light") {
    let trip = Trip(
        name: "Tokyo Trip",
        startDate: Date().addingTimeInterval(-86400 * 2),
        endDate: Date().addingTimeInterval(86400 * 5),
        budgetAmount: 1800,
        excludeFromMonthlyBudget: true
    )
    return TripCard(trip: trip, spent: 742, transactionCount: 9, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let trip = Trip(
        name: "Weekend Ski",
        startDate: Date().addingTimeInterval(86400 * 10),
        endDate: Date().addingTimeInterval(86400 * 13),
        budgetAmount: 650
    )
    return TripCard(trip: trip, spent: 180, transactionCount: 2, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
