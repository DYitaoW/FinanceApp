import Foundation
import SwiftUI

/// Top Bills Reserve hero card (Design 3) with integrated `Today` pacing tick (Design 1)
/// and daily spend allowance pill.
struct BudgetHeroCard: View {
    let spent: Decimal
    var todaySpent: Decimal = .zero
    let upcomingBills: Decimal
    let cap: Decimal
    let homeCurrency: String
    let paceFraction: Double?
    var paceLabel: String = "Today"
    var pacingNote: String? = nil
    var paydayFractions: [Double] = []
    var nextPayday: Date? = nil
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
    var displaySpent: Bool = false

    private var committed: Decimal {
        spent + upcomingBills
    }

    private var clampedTodaySpent: Decimal {
        guard isCurrentMonth, todaySpent > 0 else { return .zero }
        return min(max(.zero, todaySpent), max(.zero, spent))
    }

    private var priorSpent: Decimal {
        max(.zero, spent - clampedTodaySpent)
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
            HStack(alignment: .center) {
                if let monthLabel, let onPreviousMonth, let onNextMonth {
                    InlineMonthSwitcher(
                        label: monthLabel,
                        canGoNext: canGoNextMonth,
                        onPrevious: onPreviousMonth,
                        onNext: onNextMonth
                    )
                }

                Spacer()

                statusPill
            }
            .frame(minHeight: 26)

            if let onOpenCategories {
                cardContent
                    .contentShape(Rectangle())
                    .onTapGesture { onOpenCategories() }
            } else {
                cardContent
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
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                let parts = splitHeadline
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(parts.amount)
                        .font(.appDisplay(38))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                        .foregroundStyle(AppColor.inkPrimary)

                    if !parts.suffix.isEmpty {
                        Text(parts.suffix)
                            .font(.title3.weight(.regular))
                            .foregroundStyle(AppColor.inkSecondary)
                    }

                    Spacer(minLength: 0)
                }

                heroSubline
            }

            Spacer(minLength: 0)

            barOnly
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var heroSubline: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                if isCurrentMonth {
                    Text("Today: \(formatCurrency(max(.zero, todaySpent), code: homeCurrency))")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }

                Spacer(minLength: 0)

                if cap > 0 {
                    Text("\(formatCurrency(spent, code: homeCurrency)) / \(BudgetCalculations.compactCurrency(cap, code: homeCurrency))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }

            if let subtext {
                Text(subtext)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkSecondary)
            }
        }
    }

    @ViewBuilder
    private var barOnly: some View {
        if cap > 0 {
            PacingBarView(
                spentFraction: BudgetCalculations.rawFraction(priorSpent, of: cap),
                todayFraction: BudgetCalculations.rawFraction(clampedTodaySpent, of: cap),
                reserveFraction: BudgetCalculations.rawFraction(upcomingBills, of: cap),
                paceFraction: paceFraction,
                paydayFractions: paydayFractions,
                rawFraction: rawFraction,
                useThresholds: true,
                showTodayLabel: paceFraction != nil,
                paceLabel: paceLabel,
                barHeight: 13
            )
        } else {
            Text("Tap to set budget")
                .font(.footnote)
                .foregroundStyle(AppColor.inkSecondary)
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
            Text("\(BudgetCalculations.compactCurrency(abs(flexibleLeft), code: homeCurrency)) over budget")
                .font(.appPill)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(AppColor.budgetRed)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(AppColor.budgetRedTint, in: Capsule())
        } else if isCurrentMonth, let perDayLeft {
            Text("\(BudgetCalculations.compactCurrency(perDayLeft, code: homeCurrency))/day remaining")
                .font(.appPill)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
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

    private var splitHeadline: (amount: String, suffix: String) {
        if displaySpent {
            return (formatCurrency(spent, code: homeCurrency), "Spent")
        }
        if let override = headlineOverride {
            for token in [" left", " over", " spent", " Spent"] {
                if override.hasSuffix(token) {
                    let amt = String(override.dropLast(token.count))
                    return (amt, token.trimmingCharacters(in: .whitespaces))
                }
            }
            return (override, "")
        }
        if cap <= 0 {
            return (formatCurrency(spent, code: homeCurrency), "Spent")
        }
        if flexibleLeft < 0 {
            return (formatCurrency(-flexibleLeft, code: homeCurrency), "over")
        }
        return (formatCurrency(flexibleLeft, code: homeCurrency), "left")
    }

    private var headlineText: String {
        if cap <= 0 {
            return "\(formatCurrency(spent, code: homeCurrency)) spent"
        }
        if flexibleLeft < 0 {
            return "\(formatCurrency(-flexibleLeft, code: homeCurrency)) over"
        }
        return "\(formatCurrency(flexibleLeft, code: homeCurrency)) left"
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
