import Foundation
import SwiftData
import SwiftUI

/// Multi-year budget history powered by `MonthlyHistoryBuilder` (shared with Transactions & Insights).
/// Tapping any month jumps `BudgetView` directly to that month's offset.
struct BudgetHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    let onSelectMonthOffset: (Int) -> Void

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query private var budgetRules: [BudgetRule]

    private var monthlyCap: Decimal {
        budgetRules.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
    }

    private var yearSections: [MonthlyHistoryBuilder.YearSection] {
        MonthlyHistoryBuilder.yearSections(
            transactions: allTransactions,
            homeCurrency: homeCurrency,
            includeCurrentMonth: true
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if yearSections.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No history yet")
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)
                        Text("Past months and years appear here as you track.")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.cardPadding)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                } else {
                    ForEach(yearSections) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(String(section.year))
                                    .font(.appSectionHeader)
                                    .tracking(0.8)
                                    .foregroundStyle(AppColor.inkTertiary)

                                Spacer()

                                Text("\(BudgetCalculations.compactCurrency(section.totalSpent, code: homeCurrency)) · \(section.months.count) mo")
                                    .font(.caption.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkSecondary)
                            }
                            .padding(.horizontal, 4)

                            VStack(spacing: 0) {
                                ForEach(Array(section.months.enumerated()), id: \.element.id) { idx, entry in
                                    Button {
                                        onSelectMonthOffset(entry.monthOffset)
                                        dismiss()
                                    } label: {
                                        monthRow(entry)
                                    }
                                    .buttonStyle(.plain)

                                    if idx < section.months.count - 1 {
                                        Divider()
                                            .overlay(AppColor.hairline)
                                            .padding(.leading, 14)
                                    }
                                }
                            }
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func monthRow(_ entry: MonthlyHistoryBuilder.MonthEntry) -> some View {
        let isOver = monthlyCap > 0 && entry.totalSpent > monthlyCap
        let statusColor: Color = isOver ? AppColor.budgetRed : (monthlyCap > 0 ? AppColor.sage : AppColor.inkPrimary)

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.monthStart.formatted(.dateTime.month(.wide)))
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)

                    if entry.isCurrentMonth {
                        Text("Current")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(AppColor.sage)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppColor.sageTint, in: Capsule())
                    }
                }

                Text(entry.transactionCount == 1 ? "1 Transaction Found" : "\(entry.transactionCount) Transactions Found")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(BudgetCalculations.compactCurrency(entry.totalSpent, code: homeCurrency))
                    .font(.appMerchant)
                    .monospacedDigit()
                    .foregroundStyle(statusColor)

                if monthlyCap > 0 {
                    let delta = monthlyCap - entry.totalSpent
                    Text(delta >= 0
                         ? "\(BudgetCalculations.compactCurrency(delta, code: homeCurrency)) left"
                         : "\(BudgetCalculations.compactCurrency(-delta, code: homeCurrency)) over")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(delta >= 0 ? AppColor.sage : AppColor.budgetRed)
                }
            }

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AppColor.inkTertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

#Preview("Light") {
    NavigationStack {
        BudgetHistoryView { _ in }
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        BudgetHistoryView { _ in }
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
