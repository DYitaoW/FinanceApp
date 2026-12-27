import Foundation
import SwiftData
import SwiftUI

/// Displays the full ledger for any selected month with swipe-left removal.
struct MonthLedgerView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    let monthStart: Date

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    private var monthTransactions: [Transaction] {
        let calendar = Calendar.current
        return allTransactions.filter {
            $0.verificationState != .mergedArchive
                && $0.verificationState != .discarded
                && calendar.isDate($0.occurredAt, equalTo: monthStart, toGranularity: .month)
        }
    }

    private var monthlySummary: (total: Decimal, pendingFXCount: Int) {
        var total = Decimal.zero
        var pendingFX = 0
        for tx in monthTransactions where tx.isCountedInSpending {
            if let converted = tx.signedSpendingAmount(in: homeCurrency) {
                total += converted
            } else {
                pendingFX += 1
            }
        }
        return (total, pendingFX)
    }

    private var groupedByDay: [(day: Date, items: [Transaction])] {
        let calendar = Calendar.current
        let dict = Dictionary(grouping: monthTransactions) { calendar.startOfDay(for: $0.occurredAt) }
        return dict
            .sorted { $0.key > $1.key }
            .map { (day: $0.key, items: $0.value) }
    }

    var body: some View {
        List {
            summaryCard
                .listRowInsets(EdgeInsets(top: 12, leading: AppMetrics.screenMargin, bottom: 16, trailing: AppMetrics.screenMargin))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if groupedByDay.isEmpty {
                Text("No purchases")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.cardPadding)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .listRowInsets(EdgeInsets(top: 0, leading: AppMetrics.screenMargin, bottom: 16, trailing: AppMetrics.screenMargin))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(groupedByDay, id: \.day) { section in
                    Section {
                        ForEach(section.items) { tx in
                            NavigationLink {
                                TransactionDetailView(transaction: tx)
                            } label: {
                                LedgerRowView(transaction: tx)
                            }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .buttonStyle(.plain)
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                            .listRowInsets(EdgeInsets(top: 3, leading: AppMetrics.screenMargin, bottom: 3, trailing: AppMetrics.screenMargin))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    remove(tx)
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                                .tint(AppColor.terracotta)
                            }
                        }
                    } header: {
                        Text(section.day.formatted(.dateTime.month(.abbreviated).day()).uppercased())
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.horizontal, AppMetrics.screenMargin - 16)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppColor.canvas)
        .navigationTitle(monthStart.formatted(.dateTime.month(.wide).year()))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SPENT")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            Text(formatCurrency(monthlySummary.total, code: homeCurrency))
                .font(.appDisplay(36))
                .monospacedDigit()
                .foregroundStyle(AppColor.inkPrimary)

            HStack(spacing: 8) {
                Text(monthTransactions.count == 1 ? "1 Transaction Found" : "\(monthTransactions.count) Transactions Found")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)

                if monthlySummary.pendingFXCount > 0 {
                    Text("· \(monthlySummary.pendingFXCount) pending FX")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkTertiary)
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

    private func remove(_ tx: Transaction) {
        let id = tx.id
        let container = modelContext.container
        Task {
            let coordinator = IngestionCoordinator(modelContainer: container)
            try? await coordinator.softRemoveTransaction(id: id)
        }
    }
}

#Preview("Light") {
    let prev = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    return NavigationStack {
        MonthLedgerView(monthStart: prev)
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let prev = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    return NavigationStack {
        MonthLedgerView(monthStart: prev)
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
