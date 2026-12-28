import Foundation
import SwiftUI

/// Ranked horizontal category breakdown card comparing share and budget caps.
struct CategoryBreakdownCard: View {
    let slices: [InsightsCalculations.CategorySlice]
    let homeCurrency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if slices.isEmpty {
                Text("Categories will appear once spending is tracked.")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(AppMetrics.cardPadding)
            } else {
                ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    if index > 0 {
                        Divider()
                            .overlay(AppColor.hairline)
                            .padding(.leading, 56)
                    }
                    row(for: slice)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func row(for slice: InsightsCalculations.CategorySlice) -> some View {
        let hasBudget = slice.budgetLimit > 0
        let fillFraction = hasBudget ? min(1, slice.budgetFraction) : slice.share
        let sharePct = Int((slice.share * 100).rounded())

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppColor.inset)
                    .frame(width: 34, height: 34)
                Image(systemName: slice.symbolName)
                    .font(.footnote)
                    .foregroundStyle(InsightsCalculations.categoryColor(at: slice.colorIndex))
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(slice.name)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                        .lineLimit(1)

                    Text("\(sharePct)%")
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkTertiary)

                    Spacer(minLength: 4)

                    if hasBudget {
                        Text("\(BudgetCalculations.compactCurrency(slice.spent, code: homeCurrency)) / \(BudgetCalculations.compactCurrency(slice.budgetLimit, code: homeCurrency))")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.budgetStatusColor(forFraction: slice.budgetFraction))
                    } else {
                        Text(BudgetCalculations.compactCurrency(slice.spent, code: homeCurrency))
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                }

                PacingBarView(
                    spentFraction: fillFraction,
                    rawFraction: hasBudget ? slice.budgetFraction : slice.share,
                    useThresholds: hasBudget,
                    barHeight: 6
                )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

#Preview("Light") {
    let slices: [InsightsCalculations.CategorySlice] = [
        .init(id: "1", categoryID: nil, name: "Groceries", symbolName: "cart", spent: 420, budgetLimit: 500, share: 0.45, budgetFraction: 0.84, colorIndex: 0),
        .init(id: "2", categoryID: nil, name: "Dining", symbolName: "fork.knife", spent: 260, budgetLimit: 250, share: 0.28, budgetFraction: 1.04, colorIndex: 1),
        .init(id: "3", categoryID: nil, name: "Coffee & Drinks", symbolName: "cup.and.saucer", spent: 92, budgetLimit: 0, share: 0.10, budgetFraction: 0, colorIndex: 2)
    ]
    return CategoryBreakdownCard(slices: slices, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let slices: [InsightsCalculations.CategorySlice] = [
        .init(id: "1", categoryID: nil, name: "Groceries", symbolName: "cart", spent: 420, budgetLimit: 600, share: 0.60, budgetFraction: 0.70, colorIndex: 0),
        .init(id: "2", categoryID: nil, name: "Transit", symbolName: "tram", spent: 110, budgetLimit: 0, share: 0.16, budgetFraction: 0, colorIndex: 1)
    ]
    return CategoryBreakdownCard(slices: slices, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
