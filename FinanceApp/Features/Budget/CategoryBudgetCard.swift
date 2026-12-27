import Foundation
import SwiftUI

/// Compact 2×2 grid mini-card (Design 2) with integrated `Today` pacing tick (Design 1).
struct CategoryBudgetCard: View {
    let name: String
    let symbolName: String
    let spent: Decimal
    let limit: Decimal
    let homeCurrency: String
    let paceFraction: Double?
    var paydayFractions: [Double] = []
    var showEditGlyph: Bool = false
    var isEditing: Bool = false

    private var isUnlimited: Bool {
        limit <= 0
    }

    private var rawFraction: Double {
        isUnlimited ? 0 : BudgetCalculations.rawFraction(spent, of: limit)
    }

    private var isOver: Bool {
        !isUnlimited && spent > limit
    }

    private var iconColor: Color {
        if isUnlimited || rawFraction < 0.65 {
            return AppColor.inkPrimary
        }
        return AppColor.budgetStatusColor(forFraction: rawFraction)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Text(name)
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.9)

                Spacer(minLength: 0)

                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppColor.inset)
                        .frame(width: 34, height: 34)
                    Image(systemName: symbolName)
                        .font(.body)
                        .foregroundStyle(iconColor)
                }
            }

            HStack(spacing: 4) {
                Text("\(BudgetCalculations.compactCurrency(spent, code: homeCurrency))")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkPrimary)

                if isUnlimited {
                    Text("/ ∞")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkTertiary)
                } else {
                    Text("/ \(BudgetCalculations.compactCurrency(limit, code: homeCurrency))")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkTertiary)
                }

                Spacer(minLength: 0)

                if isOver {
                    Text("\(BudgetCalculations.compactCurrency(spent - limit, code: homeCurrency)) over")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(AppColor.budgetRed)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(AppColor.budgetRedTint, in: Capsule())
                        .lineLimit(1)
                } else if showEditGlyph {
                    Image(systemName: "pencil")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(isEditing ? AppColor.sage : AppColor.inkTertiary)
                }
            }
            .minimumScaleFactor(0.8)

            PacingBarView(
                spentFraction: isUnlimited ? 0 : BudgetCalculations.ratio(spent, of: limit),
                paceFraction: isUnlimited ? nil : paceFraction,
                paydayFractions: isUnlimited ? [] : paydayFractions,
                rawFraction: rawFraction,
                useThresholds: !isUnlimited,
                barHeight: 8
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(isEditing ? AppColor.sage.opacity(0.45) : AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

#Preview("Light") {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
        CategoryBudgetCard(name: "Groceries", symbolName: "cart", spent: 410, limit: 500, homeCurrency: "USD", paceFraction: 0.84)
        CategoryBudgetCard(name: "Coffee", symbolName: "cup.and.saucer", spent: 92, limit: 80, homeCurrency: "USD", paceFraction: 0.84)
        CategoryBudgetCard(name: "Shopping", symbolName: "bag", spent: 48, limit: 0, homeCurrency: "USD", paceFraction: 0.84)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
        CategoryBudgetCard(name: "Groceries", symbolName: "cart", spent: 410, limit: 500, homeCurrency: "USD", paceFraction: 0.84)
        CategoryBudgetCard(name: "Coffee", symbolName: "cup.and.saucer", spent: 92, limit: 80, homeCurrency: "USD", paceFraction: 0.84)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
