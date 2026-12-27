import Foundation
import SwiftUI

/// Full-width calm card for a Savings Goal with progress bar, auto-allocation tag, and `+ Add` button.
struct SavingsGoalCard: View {
    let name: String
    let currentAmount: Decimal
    let targetAmount: Decimal
    let targetDate: Date?
    var autoAllocateAmount: Decimal = .zero
    var surplusSharePercent: Int = 0
    var isReached: Bool = false
    let homeCurrency: String
    let onAdd: () -> Void
    var onTap: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(name)
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                    .lineLimit(1)

                Spacer()

                HStack(spacing: 3) {
                    Text(BudgetCalculations.compactCurrency(currentAmount, code: homeCurrency))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                    Text("/ \(BudgetCalculations.compactCurrency(targetAmount, code: homeCurrency))")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }

            PacingBarView(
                spentFraction: BudgetCalculations.ratio(currentAmount, of: targetAmount),
                paceFraction: nil,
                useThresholds: false,
                barHeight: 8
            )

            HStack(spacing: 8) {
                if let targetDate {
                    Text("Goal: \(targetDate.formatted(.dateTime.month(.abbreviated).year()))")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)
                }

                if autoAllocateAmount > 0 && !isReached {
                    Text("Auto +\(BudgetCalculations.compactCurrency(autoAllocateAmount, code: homeCurrency))/mo")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkTertiary)
                }

                if surplusSharePercent > 0 && !isReached {
                    Text("Surplus \(surplusSharePercent)%")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkTertiary)
                }

                Spacer()

                if isReached {
                    Text("Reached")
                        .font(.appPill)
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(AppColor.sageTint, in: Capsule())
                } else {
                    Button("+ Add", action: onAdd)
                        .font(.appPill)
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(AppColor.sageTint, in: Capsule())
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
        .contentShape(RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .onTapGesture {
            onTap?()
        }
    }
}

#Preview("Light") {
    VStack(spacing: 10) {
        SavingsGoalCard(
            name: "Emergency Fund",
            currentAmount: 4200,
            targetAmount: 10000,
            targetDate: nil,
            autoAllocateAmount: 200,
            homeCurrency: "USD",
            onAdd: {}
        )
        SavingsGoalCard(
            name: "Japan Trip",
            currentAmount: 3000,
            targetAmount: 3000,
            targetDate: Date().addingTimeInterval(86400 * 180),
            isReached: true,
            homeCurrency: "USD",
            onAdd: {}
        )
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    SavingsGoalCard(
        name: "Emergency Fund",
        currentAmount: 4200,
        targetAmount: 10000,
        targetDate: nil,
        autoAllocateAmount: 200,
        homeCurrency: "USD",
        onAdd: {}
    )
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
