import Foundation
import SwiftUI

/// Compact row card displaying a manually tracked recurring bill/expense.
struct RecurringExpenseRow: View {
    let expense: RecurringExpense
    let homeCurrency: String
    let onToggleActive: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppColor.inset)
                    .frame(width: 34, height: 34)
                Image(systemName: expense.category?.symbolName ?? "repeat")
                    .font(.footnote)
                    .foregroundStyle(expense.isActive ? AppColor.inkPrimary : AppColor.inkTertiary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(expense.name)
                    .font(.appMerchant)
                    .foregroundStyle(expense.isActive ? AppColor.inkPrimary : AppColor.inkSecondary)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(AppColor.inkTertiary)
            }

            Spacer()

            Text(BudgetCalculations.compactCurrency(expense.amount, code: expense.currencyCode))
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(expense.isActive ? AppColor.inkPrimary : AppColor.inkSecondary)

            Menu {
                Button(expense.isActive ? "Pause" : "Resume", systemImage: expense.isActive ? "pause" : "play") {
                    onToggleActive()
                }
                Button("Delete", systemImage: "trash", role: .destructive) {
                    onDelete()
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppColor.inkTertiary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
        .opacity(expense.isActive ? 1.0 : 0.6)
    }

    private var subtitle: String {
        if !expense.isActive {
            return "\(expense.frequency.displayName) · Paused"
        }
        return "\(expense.frequency.displayName) · Next \(expense.nextDueDate.formatted(.dateTime.month(.abbreviated).day()))"
    }
}

#Preview("Light") {
    let active = RecurringExpense(name: "Rent", amount: 1850, frequency: .monthly, nextDueDate: Date().addingTimeInterval(86400 * 5))
    let paused = RecurringExpense(name: "Cloud Storage", amount: 10, frequency: .monthly, nextDueDate: Date().addingTimeInterval(86400 * 12), isActive: false)
    return VStack(spacing: 10) {
        RecurringExpenseRow(expense: active, homeCurrency: "USD", onToggleActive: {}, onDelete: {})
        RecurringExpenseRow(expense: paused, homeCurrency: "USD", onToggleActive: {}, onDelete: {})
    }
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let active = RecurringExpense(name: "Rent", amount: 1850, frequency: .monthly, nextDueDate: Date().addingTimeInterval(86400 * 5))
    return RecurringExpenseRow(expense: active, homeCurrency: "USD", onToggleActive: {}, onDelete: {})
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
