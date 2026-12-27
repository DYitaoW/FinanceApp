import Foundation
import SwiftData
import SwiftUI

/// Shows previous months (linking to `MonthLedgerView`) and `RecentlyRemovedView`.
struct LedgerHistoryView: View {
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    private var removedCount: Int {
        allTransactions.filter { $0.verificationState == .discarded }.count
    }

    private var previousMonths: [(monthStart: Date, total: Decimal, count: Int)] {
        let calendar = Calendar.current
        let now = Date()

        let visible = allTransactions.filter {
            $0.verificationState != .mergedArchive
                && $0.verificationState != .discarded
                && !calendar.isDate($0.occurredAt, equalTo: now, toGranularity: .month)
        }

        let grouped = Dictionary(grouping: visible) { tx -> Date in
            let comps = calendar.dateComponents([.year, .month], from: tx.occurredAt)
            return calendar.date(from: comps) ?? tx.occurredAt
        }

        return grouped
            .sorted { $0.key > $1.key }
            .map { monthStart, items in
                let total = items
                    .filter(\.isCountedInSpending)
                    .compactMap { $0.signedSpendingAmount(in: homeCurrency) }
                    .reduce(Decimal.zero, +)
                return (monthStart: monthStart, total: total, count: items.count)
            }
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

                // Previous Months
                VStack(alignment: .leading, spacing: 8) {
                    Text("PREVIOUS MONTHS")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                        .padding(.horizontal, 4)

                    if previousMonths.isEmpty {
                        Text("No previous months")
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
                        VStack(spacing: 0) {
                            ForEach(Array(previousMonths.enumerated()), id: \.element.monthStart) { idx, entry in
                                NavigationLink {
                                    MonthLedgerView(monthStart: entry.monthStart)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.monthStart.formatted(.dateTime.month(.wide).year()))
                                                .font(.appMerchant)
                                                .foregroundStyle(AppColor.inkPrimary)
                                            Text(entry.count == 1 ? "1 Transaction Found" : "\(entry.count) Transactions Found")
                                                .font(.caption)
                                                .foregroundStyle(AppColor.inkSecondary)
                                        }

                                        Spacer()

                                        Text(formatCurrency(entry.total, code: homeCurrency))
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

                                if idx < previousMonths.count - 1 {
                                    Divider().overlay(AppColor.hairline)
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
