import Foundation
import SwiftData
import SwiftUI

/// Multi-year Transactions history powered by `MonthlyHistoryBuilder` (shared with Budget & Insights),
/// plus `RecentlyRemovedView`.
struct LedgerHistoryView: View {
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    private var removedCount: Int {
        allTransactions.filter { $0.verificationState == .discarded }.count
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
                // Recently Removed link
                NavigationLink {
                    RecentlyRemovedView()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(removedCount > 0 ? AppColor.terracottaTint : AppColor.inset)
                                .frame(width: 36, height: 36)
                            Image(systemName: "trash")
                                .font(.footnote)
                                .foregroundStyle(removedCount > 0 ? AppColor.terracotta : AppColor.inkSecondary)
                        }

                        Text("Recently Removed")
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)

                        Spacer()

                        if removedCount > 0 {
                            Text("\(removedCount)")
                                .font(.appPill)
                                .foregroundStyle(AppColor.terracotta)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(AppColor.terracottaTint, in: Capsule())
                        }

                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                    .padding(14)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                }
                .buttonStyle(.plain)

                if yearSections.isEmpty {
                    Text("No history yet")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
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
                                    NavigationLink {
                                        MonthLedgerView(monthStart: entry.monthStart)
                                    } label: {
                                        HStack {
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

                                            Text(BudgetCalculations.compactCurrency(entry.totalSpent, code: homeCurrency))
                                                .font(.appMerchant)
                                                .monospacedDigit()
                                                .foregroundStyle(AppColor.inkPrimary)

                                            Image(systemName: "chevron.right")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(AppColor.inkTertiary)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 12)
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
}

#Preview("Light") {
    NavigationStack {
        LedgerHistoryView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        LedgerHistoryView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
