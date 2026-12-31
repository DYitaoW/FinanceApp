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

    @State private var monthOffset: Int = 0
    @State private var didInitOffset: Bool = false
    @State private var selectedFilter: TransactionFilter = .all
    @State private var searchText: String = ""

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: monthOffset)
    }

    private var monthTransactions: [Transaction] {
        allTransactions.filter {
            $0.verificationState != .mergedArchive
                && $0.verificationState != .discarded
                && $0.occurredAt >= activePeriod.start
                && $0.occurredAt < activePeriod.end
        }
    }

    private var filteredTransactions: [Transaction] {
        monthTransactions.filter {
            selectedFilter.matches($0, homeCurrency: homeCurrency, query: searchText)
        }
    }

    private var spentToday: Decimal {
        let calendar = Calendar.current
        let now = Date()
        return allTransactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending, calendar.isDate(tx.occurredAt, inSameDayAs: now) else { return partial }
            guard let amount = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
            return partial + amount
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
        let dict = Dictionary(grouping: filteredTransactions) { calendar.startOfDay(for: $0.occurredAt) }
        return dict
            .sorted { $0.key > $1.key }
            .map { (day: $0.key, items: $0.value) }
    }

    var body: some View {
        List {
            summaryCard
                .listRowInsets(EdgeInsets(top: 12, leading: AppMetrics.screenMargin, bottom: 10, trailing: AppMetrics.screenMargin))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            TransactionFilterBar(selection: $selectedFilter, searchText: $searchText)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 6, trailing: 0))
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
                    .listRowInsets(EdgeInsets(top: 4, leading: AppMetrics.screenMargin, bottom: 16, trailing: AppMetrics.screenMargin))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(groupedByDay, id: \.day) { section in
                    Section {
                        ForEach(Array(section.items.enumerated()), id: \.element.id) { idx, tx in
                            let isFirst = (idx == 0)
                            let isLast = (idx == section.items.count - 1)
                            let shape = UnevenRoundedRectangle(
                                topLeadingRadius: isFirst ? AppMetrics.cardRadius : 0,
                                bottomLeadingRadius: isLast ? AppMetrics.cardRadius : 0,
                                bottomTrailingRadius: isLast ? AppMetrics.cardRadius : 0,
                                topTrailingRadius: isFirst ? AppMetrics.cardRadius : 0,
                                style: .continuous
                            )

                            NavigationLink {
                                TransactionDetailView(transaction: tx)
                            } label: {
                                VStack(spacing: 0) {
                                    LedgerRowView(transaction: tx)
                                    if !isLast {
                                        Divider()
                                            .overlay(AppColor.hairline)
                                            .padding(.leading, 62)
                                    }
                                }
                            }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .buttonStyle(.plain)
                            .background(AppColor.surface, in: shape)
                            .overlay(
                                shape.stroke(AppColor.hairline, lineWidth: isFirst && isLast ? AppMetrics.hairlineWidth : 0)
                            )
                            .listRowInsets(EdgeInsets(
                                top: 0,
                                leading: AppMetrics.screenMargin,
                                bottom: isLast ? 10 : 0,
                                trailing: AppMetrics.screenMargin
                            ))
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
                            .padding(.leading, AppMetrics.screenMargin + 4)
                            .padding(.top, 6)
                            .padding(.bottom, 4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppColor.canvas)
                            .listRowInsets(EdgeInsets())
                    }
                }
            }
        }
        .listStyle(.plain)
        .listSectionSpacing(0)
        .environment(\.defaultMinListHeaderHeight, 0)
        .scrollContentBackground(.hidden)
        .background(AppColor.canvas)
        .navigationTitle("Transactions")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !didInitOffset else { return }
            let calendar = Calendar.current
            let currentStart = BudgetCalculations.monthStart(for: Date(), calendar: calendar)
            let targetStart = BudgetCalculations.monthStart(for: monthStart, calendar: calendar)
            let diff = calendar.dateComponents([.month], from: currentStart, to: targetStart).month ?? 0
            monthOffset = min(0, diff)
            didInitOffset = true
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                InlineMonthSwitcher(
                    label: activePeriod.label,
                    canGoNext: !activePeriod.isCurrent,
                    onPrevious: { monthOffset -= 1 },
                    onNext: { monthOffset = min(0, monthOffset + 1) }
                )

                Spacer()
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(formatCurrency(monthlySummary.total, code: homeCurrency))
                    .font(.appDisplay(38))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(AppColor.inkPrimary)

                Text("Spent")
                    .font(.title3.weight(.regular))
                    .foregroundStyle(AppColor.inkSecondary)

                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if activePeriod.isCurrent {
                    Text("Today: \(formatCurrency(spentToday, code: homeCurrency))")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }

                Spacer(minLength: 8)

                Text(monthTransactions.count == 1 ? "1 Transaction Found" : "\(monthTransactions.count) Transactions Found")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)

                if monthlySummary.pendingFXCount > 0 {
                    Text("· \(monthlySummary.pendingFXCount) pending FX")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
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
