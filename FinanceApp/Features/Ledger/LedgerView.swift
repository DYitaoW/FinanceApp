import Foundation
import SwiftData
import SwiftUI

struct LedgerView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query(filter: #Predicate<ReviewItem> { $0.statusRaw == "open" })
    private var openReviews: [ReviewItem]

    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @State private var monthOffset: Int = 0
    @State private var selectedFilter: TransactionFilter = .all
    @State private var searchText: String = ""

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: monthOffset)
    }

    private var currentMonthTransactions: [Transaction] {
        allTransactions.filter {
            $0.verificationState != .mergedArchive
                && $0.verificationState != .discarded
                && $0.occurredAt >= activePeriod.start
                && $0.occurredAt < activePeriod.end
        }
    }

    private var filteredTransactions: [Transaction] {
        currentMonthTransactions.filter {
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

        for tx in currentMonthTransactions where tx.isCountedInSpending {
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
        NavigationStack {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, AppMetrics.screenMargin)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    .background(AppColor.canvas)

                List {
                    summaryCard
                        .listRowInsets(EdgeInsets(top: 0, leading: AppMetrics.screenMargin, bottom: 12, trailing: AppMetrics.screenMargin))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)

                    if !openReviews.isEmpty {
                        reviewRow
                            .listRowInsets(EdgeInsets(top: 0, leading: AppMetrics.screenMargin, bottom: 12, trailing: AppMetrics.screenMargin))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }

                    TransactionFilterBar(selection: $selectedFilter, searchText: $searchText)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 12, trailing: 0))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)

                    if groupedByDay.isEmpty {
                        emptyState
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
                                Text(dayLabel(section.day))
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
            }
            .background(AppColor.canvas)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        HStack {
            Text("Transactions")
                .font(.appScreenTitle)
                .foregroundStyle(AppColor.inkPrimary)

            Spacer()

            NavigationLink {
                LedgerHistoryView()
            } label: {
                Label("History", systemImage: "clock.arrow.circlepath")
                    .font(.appPill)
                    .foregroundStyle(AppColor.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(AppColor.surface, in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
            }
            .navigationLinkIndicatorVisibility(.hidden)
            .buttonStyle(.plain)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                InlineMonthSwitcher(
                    label: activePeriod.label,
                    canGoNext: !activePeriod.isCurrent,
                    onPrevious: { monthOffset -= 1 },
                    onNext: { monthOffset = min(0, monthOffset + 1) }
                )

                Spacer()

                Text("SPENT")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)
            }

            Text(formatCurrency(monthlySummary.total, code: homeCurrency))
                .font(.appDisplay(40))
                .monospacedDigit()
                .foregroundStyle(AppColor.inkPrimary)

            HStack(spacing: 10) {
                if activePeriod.isCurrent {
                    Text("Today: \(formatCurrency(spentToday, code: homeCurrency))")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)

                    Text("·")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkTertiary)
                }

                Text(currentMonthTransactions.count == 1 ? "1 Transaction Found" : "\(currentMonthTransactions.count) Transactions Found")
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
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppMetrics.heroPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private var reviewRow: some View {
        NavigationLink {
            ReviewInboxView()
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(AppColor.budgetOrange)
                    .frame(width: 8, height: 8)
                Text("\(openReviews.count) need review")
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                Spacer()
                Text("Review")
                    .font(.appPill)
                    .foregroundStyle(AppColor.budgetOrange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(AppColor.budgetOrangeTint, in: Capsule())
            }
            .padding(.horizontal, AppMetrics.cardPadding)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.budgetOrange.opacity(0.35), lineWidth: AppMetrics.hairlineWidth)
            )
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("No purchases yet")
                .font(.appMerchant)
                .foregroundStyle(AppColor.inkPrimary)
            Text("Connect or test in Settings.")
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
    }

    private func dayLabel(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "TODAY" }
        if Calendar.current.isDateInYesterday(date) { return "YESTERDAY" }
        return date.formatted(.dateTime.month(.abbreviated).day()).uppercased()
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
    LedgerView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    LedgerView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
