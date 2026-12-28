import Foundation
import SwiftData
import SwiftUI

struct LedgerView: View {
    @Environment(\.modelContext) private var modelContext

    @Binding var focusedDay: Date?

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query(filter: #Predicate<ReviewItem> { $0.statusRaw == "open" })
    private var openReviews: [ReviewItem]

    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @State private var monthOffset: Int = 0
    @State private var selectedFilter: TransactionFilter = .all
    @State private var searchText: String = ""
    @State private var highlightedDay: Date?

    init(focusedDay: Binding<Date?> = .constant(nil)) {
        _focusedDay = focusedDay
    }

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

                ScrollViewReader { scrollProxy in
                    List {
                    summaryCard
                        .listRowInsets(EdgeInsets(top: AppMetrics.screenMargin, leading: AppMetrics.screenMargin, bottom: 10, trailing: AppMetrics.screenMargin))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)

                    if !openReviews.isEmpty {
                        NavigationLink {
                            ReviewInboxView()
                        } label: {
                            NeedsReviewBanner(count: openReviews.count)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 0, leading: AppMetrics.screenMargin, bottom: 10, trailing: AppMetrics.screenMargin))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }

                    TransactionFilterBar(selection: $selectedFilter, searchText: $searchText)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 6, trailing: 0))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)

                    if groupedByDay.isEmpty {
                        emptyState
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
                                let isHighlighted = highlightedDay.map { Calendar.current.isDate($0, inSameDayAs: section.day) } ?? false
                                HStack {
                                    Text(dayLabel(section.day))
                                        .font(.appSectionHeader)
                                        .tracking(0.8)
                                        .foregroundStyle(isHighlighted ? AppColor.todaySpend : AppColor.inkTertiary)
                                    Spacer()
                                }
                                .padding(.leading, AppMetrics.screenMargin + 4)
                                .padding(.trailing, AppMetrics.screenMargin)
                                .padding(.top, 6)
                                .padding(.bottom, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(isHighlighted ? AppColor.todaySpend.opacity(0.08) : AppColor.canvas)
                                .listRowInsets(EdgeInsets())
                                .id(section.day)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .listSectionSpacing(0)
                .environment(\.defaultMinListHeaderHeight, 0)
                .scrollContentBackground(.hidden)
                .background(AppColor.canvas)
                .onAppear {
                    handleFocusedDay(scrollProxy: scrollProxy)
                }
                .onChange(of: focusedDay) { _, _ in
                    handleFocusedDay(scrollProxy: scrollProxy)
                }
                }
            }
            .background(AppColor.canvas)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func handleFocusedDay(scrollProxy: ScrollViewProxy) {
        guard let targetDate = focusedDay else { return }
        let cal = Calendar.current
        let targetDay = cal.startOfDay(for: targetDate)
        let currentMonthStart = BudgetCalculations.monthStart(for: Date(), calendar: cal)
        let targetMonthStart = BudgetCalculations.monthStart(for: targetDay, calendar: cal)
        let monthDiff = cal.dateComponents([.month], from: currentMonthStart, to: targetMonthStart).month ?? 0

        monthOffset = min(0, monthDiff)
        selectedFilter = .all
        searchText = ""
        highlightedDay = targetDay
        focusedDay = nil

        Task {
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.easeInOut(duration: 0.3)) {
                scrollProxy.scrollTo(targetDay, anchor: .top)
            }
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(.easeOut(duration: 0.35)) {
                if highlightedDay == targetDay {
                    highlightedDay = nil
                }
            }
        }
    }

    private var header: some View {
        TabHeaderView("Transactions") {
            NavigationLink {
                LedgerHistoryView()
            } label: {
                TabHeaderIcon(systemName: "clock.arrow.circlepath")
            }
            .navigationLinkIndicatorVisibility(.hidden)
            .buttonStyle(.plain)
            .accessibilityLabel("Transaction history")

            TabHeaderSettingsButton()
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
                .font(.appDisplay(38))
                .monospacedDigit()
                .foregroundStyle(AppColor.inkPrimary)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if activePeriod.isCurrent {
                    Text("Today: \(formatCurrency(spentToday, code: homeCurrency))")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }

                Spacer(minLength: 8)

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
        .padding(AppMetrics.heroPadding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: AppMetrics.heroHeight)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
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
