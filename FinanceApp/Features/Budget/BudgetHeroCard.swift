import Foundation
import SwiftUI

/// Top Bills Reserve hero card (Design 3) with integrated `Today` pacing tick (Design 1)
/// and daily spend allowance pill.
struct BudgetHeroCard: View {
    let spent: Decimal
    let upcomingBills: Decimal
    let cap: Decimal
    let homeCurrency: String
    let paceFraction: Double?
    var isCurrentMonth: Bool = true
    var perDayLeft: Decimal?

    private var committed: Decimal {
        spent + upcomingBills
    }

    private var flexibleLeft: Decimal {
        cap - committed
    }

    private var isOver: Bool {
        cap > 0 && committed > cap
    }

    private var rawFraction: Double {
        BudgetCalculations.rawFraction(committed, of: cap)
    }

    private var statusColor: Color {
        AppColor.budgetStatusColor(forFraction: rawFraction)
    }

    private var statusTint: Color {
        AppColor.budgetStatusTint(forFraction: rawFraction)
    }

    private var reserveColor: Color {
        Color.dynamic(light: 0xD6CFC1, dark: 0x5B5E55)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(headlineText)
                        .font(.appDisplay(38))
                        .monospacedDigit()
                        .foregroundStyle(isOver ? AppColor.budgetRed : AppColor.inkPrimary)
                }

                Spacer()

                statusPill
            }

            if cap > 0 {
                PacingBarView(
                    spentFraction: BudgetCalculations.ratio(spent, of: cap),
                    reserveFraction: BudgetCalculations.ratio(upcomingBills, of: cap),
                    paceFraction: paceFraction,
                    rawFraction: rawFraction,
                    useThresholds: true,
                    showTodayLabel: paceFraction != nil,
                    barHeight: 13
                )

                HStack(spacing: 12) {
                    legendDot(color: statusColor, text: "Spent \(BudgetCalculations.compactCurrency(spent, code: homeCurrency))")
                    legendDot(color: reserveColor, text: "Bills \(BudgetCalculations.compactCurrency(upcomingBills, code: homeCurrency))")
                    legendDot(color: AppColor.inset, text: "Cap \(BudgetCalculations.compactCurrency(cap, code: homeCurrency))")
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            } else {
                Text("Tap to set cap")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppMetrics.heroPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    @ViewBuilder
    private var statusPill: some View {
        if cap <= 0 {
            Text("Unlimited")
                .font(.appPill)
                .foregroundStyle(AppColor.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(AppColor.inset, in: Capsule())
        } else if isOver {
            Text("Over cap")
                .font(.appPill)
                .foregroundStyle(AppColor.budgetRed)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(AppColor.budgetRedTint, in: Capsule())
        } else if isCurrentMonth, let perDayLeft {
            Text("\(BudgetCalculations.compactCurrency(perDayLeft, code: homeCurrency))/day")
                .font(.appPill)
                .monospacedDigit()
                .foregroundStyle(statusColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(statusTint, in: Capsule())
        } else {
            Text("\(BudgetCalculations.compactCurrency(flexibleLeft, code: homeCurrency)) left")
                .font(.appPill)
                .monospacedDigit()
                .foregroundStyle(statusColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(statusTint, in: Capsule())
        }
    }

    private var headlineText: String {
        if cap <= 0 {
            return "\(BudgetCalculations.compactCurrency(spent, code: homeCurrency)) spent"
        }
        if flexibleLeft < 0 {
            return "\(BudgetCalculations.compactCurrency(-flexibleLeft, code: homeCurrency)) over"
        }
        return "\(BudgetCalculations.compactCurrency(flexibleLeft, code: homeCurrency)) left"
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(AppColor.inkSecondary)
        }
    }
}

#Preview("Light") {
    VStack(spacing: 14) {
        BudgetHeroCard(
            spent: 1100,
            upcomingBills: 184,
            cap: 2000,
            homeCurrency: "USD",
            paceFraction: 0.72,
            isCurrentMonth: true,
            perDayLeft: 80
        )
        BudgetHeroCard(
            spent: 1480,
            upcomingBills: 184,
            cap: 2000,
            homeCurrency: "USD",
            paceFraction: 0.72,
            isCurrentMonth: true,
            perDayLeft: 37
        )
        BudgetHeroCard(
            spent: 1920,
            upcomingBills: 184,
            cap: 2000,
            homeCurrency: "USD",
            paceFraction: nil,
            isCurrentMonth: false
        )
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    BudgetHeroCard(
        spent: 1480,
        upcomingBills: 184,
        cap: 2000,
        homeCurrency: "USD",
        paceFraction: 0.72,
        isCurrentMonth: true,
        perDayLeft: 37
    )
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
