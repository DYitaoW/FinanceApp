import Foundation
import SwiftUI

/// Compact "Coming Up" card highlighting imminent recurring payments and bills estimate.
struct ComingUpCard: View {
    let upcomingItems: [RecurringExpense]
    let billsEstimateRemaining: Decimal
    let homeCurrency: String
    var showChevron: Bool = true
    var referenceDate: Date = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColor.inkSecondary)

                Text("Coming up")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColor.inkSecondary)

                Spacer()

                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            if upcomingItems.isEmpty {
                Divider()
                    .overlay(AppColor.hairline)

                HStack(spacing: 10) {
                    Text(billsEstimateRemaining > 0 ? "Bills & Utilities estimate" : "No upcoming bills")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)

                    Spacer()

                    if billsEstimateRemaining > 0 {
                        Text(BudgetCalculations.compactCurrency(billsEstimateRemaining, code: homeCurrency))
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                    } else {
                        Text("None Detected")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            } else {
                ForEach(upcomingItems) { expense in
                    Divider()
                        .overlay(AppColor.hairline)

                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppColor.inset)
                                .frame(width: 28, height: 28)
                            Image(systemName: expense.category?.symbolName ?? "repeat")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(expense.name)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .lineLimit(1)

                            Text(dueLabel(for: expense.nextDueDate))
                                .font(.caption2)
                                .foregroundStyle(isDueSoon(expense.nextDueDate) ? AppColor.budgetOrange : AppColor.inkTertiary)
                        }

                        Spacer(minLength: 8)

                        Text(BudgetCalculations.compactCurrency(expense.amount, code: expense.currencyCode))
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                }

                if billsEstimateRemaining > 0 {
                    Divider()
                        .overlay(AppColor.hairline)

                    HStack {
                        Text("Bills estimate remaining")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkTertiary)
                        Spacer()
                        Text(BudgetCalculations.compactCurrency(billsEstimateRemaining, code: homeCurrency))
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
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

    private func daysUntil(_ dueDate: Date) -> Int {
        let cal = Calendar.current
        let start = cal.startOfDay(for: referenceDate)
        let target = cal.startOfDay(for: dueDate)
        return cal.dateComponents([.day], from: start, to: target).day ?? 0
    }

    private func isDueSoon(_ dueDate: Date) -> Bool {
        daysUntil(dueDate) <= 2
    }

    private func dueLabel(for dueDate: Date) -> String {
        let days = daysUntil(dueDate)
        if days <= 0 { return "Due today" }
        if days == 1 { return "Tomorrow" }
        if days <= 7 { return "In \(days) days" }
        return dueDate.formatted(.dateTime.month(.abbreviated).day())
    }
}

#Preview("Light") {
    let rent = RecurringExpense(name: "Rent", amount: 1850, frequency: .monthly, nextDueDate: Date().addingTimeInterval(86400 * 2))
    let spotify = RecurringExpense(name: "Spotify", amount: 11.99, frequency: .monthly, nextDueDate: Date().addingTimeInterval(86400 * 6))
    return ComingUpCard(upcomingItems: [rent, spotify], billsEstimateRemaining: 120, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let empty: [RecurringExpense] = []
    return ComingUpCard(upcomingItems: empty, billsEstimateRemaining: 240, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
