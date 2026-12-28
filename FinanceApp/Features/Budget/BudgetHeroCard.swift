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
    var openReviewsCount: Int = 0
    var onOpenReview: (() -> Void)?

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
            if let monthLabel, let onPreviousMonth, let onNextMonth {
                HStack(alignment: .center) {
                    InlineMonthSwitcher(
                        label: monthLabel,
                        canGoNext: canGoNextMonth,
                        onPrevious: onPreviousMonth,
                        onNext: onNextMonth
                    )

                    Spacer()

                    statusPill
                }

                cardContent
                    .contentShape(Rectangle())
                    .onTapGesture { onOpenCategories?() }

                if openReviewsCount > 0 {
                    reviewWarningRow
                }
            } else {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headlineOverride ?? headlineText)
                            .font(.appDisplay(38))
                            .monospacedDigit()
                            .foregroundStyle((isHeadlineOver ?? isOver) ? AppColor.budgetRed : AppColor.inkPrimary)

                        if isCurrentMonth {
                            Text("Today: \(BudgetCalculations.compactCurrency(max(.zero, todaySpent), code: homeCurrency))")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.todaySpend)
                        }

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

                if openReviewsCount > 0 {
                    reviewWarningRow
                }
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

                if isCurrentMonth {
                    Text("Today: \(BudgetCalculations.compactCurrency(max(.zero, todaySpent), code: homeCurrency))")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.todaySpend)
                }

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

    private var reviewWarningRow: some View {
        Button {
            onOpenReview?()
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(AppColor.budgetOrange)
                    .frame(width: 7, height: 7)
                Text("\(openReviewsCount) need review")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                Spacer()
                Text("Review")
                    .font(.appPill)
                    .foregroundStyle(AppColor.budgetOrange)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColor.budgetOrange)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(AppColor.budgetOrangeTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var barAndLegend: some View {
        if cap > 0 {
            PacingBarView(
                spentFraction: BudgetCalculations.ratio(priorSpent, of: cap),
                todayFraction: BudgetCalculations.ratio(clampedTodaySpent, of: cap),
                reserveFraction: BudgetCalculations.ratio(upcomingBills, of: cap),
                paceFraction: paceFraction,
                paydayFractions: paydayFractions,
                rawFraction: rawFraction,
                useThresholds: true,
                showTodayLabel: paceFraction != nil,
                paceLabel: paceLabel,
                barHeight: 13
            )

            HStack(spacing: 10) {
                legendDot(color: statusColor, text: "Spent \(BudgetCalculations.compactCurrency(spent, code: homeCurrency))")
                if clampedTodaySpent > 0 {
                    legendDot(color: AppColor.todaySpend, text: "Today \(BudgetCalculations.compactCurrency(clampedTodaySpent, code: homeCurrency))")
                }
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
            .minimumScaleFactor(0.75)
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
