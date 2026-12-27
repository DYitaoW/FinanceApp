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
    var paydayFractions: [Double] = []
    var nextPayday: Date?
    var isCurrentMonth: Bool = true
    var perDayLeft: Decimal?
    var showCategoriesHint: Bool = false
    var monthLabel: String?
    var canGoNextMonth: Bool = false
    var onPreviousMonth: (() -> Void)?
    var onNextMonth: (() -> Void)?
    var onOpenCategories: (() -> Void)?
    var headlineOverride: String?
    var isHeadlineOver: Bool?
    var subtext: String?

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
        AppColor.reserve
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let monthLabel, let onPreviousMonth, let onNextMonth {
                HStack(alignment: .center) {
                    HStack(spacing: 4) {
                        Button(action: onPreviousMonth) {
                            Image(systemName: "chevron.left")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColor.inkSecondary)
                                .frame(width: 26, height: 26)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Previous month")

                        Text(monthLabel)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)
                            .monospacedDigit()

                        Button(action: onNextMonth) {
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(canGoNextMonth ? AppColor.inkSecondary : AppColor.inkTertiary.opacity(0.3))
                                .frame(width: 26, height: 26)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!canGoNextMonth)
                        .accessibilityLabel("Next month")
                    }

                    Spacer()

                    statusPill
                }

                cardContent
                    .contentShape(Rectangle())
                    .onTapGesture { onOpenCategories?() }
            } else {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headlineOverride ?? headlineText)
                            .font(.appDisplay(38))
                            .monospacedDigit()
                            .foregroundStyle((isHeadlineOver ?? isOver) ? AppColor.budgetRed : AppColor.inkPrimary)

                        if let subtext {
                            Text(subtext)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                    }

                    Spacer()

                    statusPill
                }

                barAndLegend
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

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(headlineOverride ?? headlineText)
                    .font(.appDisplay(38))
                    .monospacedDigit()
                    .foregroundStyle((isHeadlineOver ?? isOver) ? AppColor.budgetRed : AppColor.inkPrimary)

                if let subtext {
                    Text(subtext)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }

            barAndLegend
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var barAndLegend: some View {
        if cap > 0 {
            PacingBarView(
                spentFraction: BudgetCalculations.ratio(spent, of: cap),
                reserveFraction: BudgetCalculations.ratio(upcomingBills, of: cap),
                paceFraction: paceFraction,
                paydayFractions: paydayFractions,
                rawFraction: rawFraction,
                useThresholds: true,
                showTodayLabel: paceFraction != nil,
                barHeight: 13
            )

            HStack(spacing: 10) {
                legendDot(color: statusColor, text: "Spent \(BudgetCalculations.compactCurrency(spent, code: homeCurrency))")
                legendDot(color: reserveColor, text: "Bills \(BudgetCalculations.compactCurrency(upcomingBills, code: homeCurrency))")
                legendDot(color: AppColor.inset, text: "Budget \(BudgetCalculations.compactCurrency(cap, code: homeCurrency))")
                if showCategoriesHint {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            if isCurrentMonth, let nextPayday {
                HStack(spacing: 5) {
                    Capsule()
                        .fill(AppColor.sage.opacity(0.65))
                        .frame(width: 2, height: 9)
                    Text("Next payday \(nextPayday.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
        } else {
            HStack {
                Text("Tap to set budget")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                Spacer()
                if showCategoriesHint {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
        }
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
            Text("Over budget")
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
