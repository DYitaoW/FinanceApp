import Foundation
import SwiftData
import SwiftUI

struct LedgerView: View {
    @Environment(\.modelContext) private var modelContext

    @Binding var focusedDay: Date?

    @Query(filter: #Predicate<ReviewItem> { $0.statusRaw == "open" })
    private var openReviews: [ReviewItem]

    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true
    @State private var monthOffset: Int = 0
    @State private var selectedFilter: TransactionFilter = .all
    @State private var searchText: String = ""
    @State private var highlightedDay: Date?
    @State private var showingAddExpense: Bool = false
    @State private var showingReceiptScanner: Bool = false
    @State private var activeDestination: LedgerDestination?

    // Cached month-bounded data so tab switching and opening the header Menu stay instant.
    @State private var currentMonthTransactions: [Transaction] = []
    @State private var groupedByDay: [(day: Date, items: [Transaction])] = []
    @State private var spentToday: Decimal = .zero
    @State private var monthlySummary: (total: Decimal, pendingFXCount: Int) = (.zero, 0)
    @State private var cachedTransactionCount: Int? = nil
    @State private var loadedDataVersion: Int = -1
    @State private var loadedMonthKey: String = ""
    @State private var refreshNonce: Int = 0
    @State private var isAIAvailable: Bool = AIModelRuntime.cachedIsAvailable

    private enum LedgerDestination: Hashable {
        case importStatement
        case assistant
        case settings
    }

    private var showAssistantMenuItem: Bool {
        aiFeaturesEnabled && isAIAvailable
    }

    init(focusedDay: Binding<Date?> = .constant(nil)) {
        _focusedDay = focusedDay
    }

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: monthOffset)
    }

    private var ledgerCacheKey: String {
        "\(activePeriod.key)|\(homeCurrency)"
    }

    private var fetchKey: String {
        "\(ledgerCacheKey)|\(refreshNonce)"
    }

    private var filterKey: String {
        "\(selectedFilter.rawValue)|\(searchText)"
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                List {
                    summaryCard
                        .listRowInsets(EdgeInsets(top: AppMetrics.screenMargin, leading: AppMetrics.screenMargin, bottom: 10, trailing: AppMetrics.screenMargin))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)

                    let visibleReviewCount = ReviewItem.visibleOpenItems(from: openReviews).count
                    if visibleReviewCount > 0 {
                        NavigationLink {
                            ReviewInboxView()
                        } label: {
                            NeedsReviewBanner(count: visibleReviewCount)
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
                    if let cachedHero = AppSummaryCache.loadLedgerSummary(key: ledgerCacheKey),
                       currentMonthTransactions.isEmpty {
                        monthlySummary = (cachedHero.total, cachedHero.pendingFXCount)
                        spentToday = cachedHero.todaySpent
                        cachedTransactionCount = cachedHero.transactionCount
                    }
                    if loadedDataVersion != AppSummaryCache.currentDataVersion || loadedMonthKey != ledgerCacheKey {
                        refreshNonce &+= 1
                    }
                    handleFocusedDay(scrollProxy: scrollProxy)
                }
                .onChange(of: focusedDay) { _, _ in
                    handleFocusedDay(scrollProxy: scrollProxy)
                }
                .task(id: fetchKey) {
                    Task.detached(priority: .utility) {
                        let liveAI = AIModelRuntime.refreshAvailabilityCache()
                        await MainActor.run {
                            if liveAI != isAIAvailable { isAIAvailable = liveAI }
                        }
                    }
                    loadMonthTransactions()
                }
                .onChange(of: filterKey) { _, _ in
                    rebuildGroupedRows()
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    header
                }
                }
            .background(AppColor.canvas)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingAddExpense, onDismiss: { refreshNonce &+= 1 }) {
                AddExpenseSheet(defaultDate: Date(), homeCurrency: homeCurrency)
            }
            .sheet(isPresented: $showingReceiptScanner, onDismiss: { refreshNonce &+= 1 }) {
                ReceiptScannerSheet(homeCurrency: homeCurrency)
            }
            .navigationDestination(item: $activeDestination) { destination in
                switch destination {
                case .importStatement:
                    StatementImportView()
                case .assistant:
                    AssistantView(isPushed: true)
                case .settings:
                    SettingsView()
                }
            }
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
                HistoryView(mode: .transactions)
            } label: {
                TabHeaderIcon(systemName: "clock.arrow.circlepath")
            }
            .navigationLinkIndicatorVisibility(.hidden)
            .buttonStyle(.plain)
            .accessibilityLabel("Transaction history")

            Menu {
                Section {
                    Button("Add Expense", systemImage: "plus.circle") {
                        showingAddExpense = true
                    }
                    Button("Scan Receipt", systemImage: "doc.text.viewfinder") {
                        showingReceiptScanner = true
                    }
                    Button("Import CSV / PDF", systemImage: "doc.badge.plus") {
                        activeDestination = .importStatement
                    }
                }

                Section {
                    if showAssistantMenuItem {
                        Button("Assistant", systemImage: "dog") {
                            activeDestination = .assistant
                        }
                    }
                    Button("Settings", systemImage: "gearshape") {
                        activeDestination = .settings
                    }
                }
            } label: {
                TabHeaderIcon(systemName: "slider.horizontal.3")
            }
            .menuOrder(.fixed)
            .accessibilityLabel("Transactions controls and settings")
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                InlineMonthSwitcher(
                    label: activePeriod.label,
                    canGoNext: !activePeriod.isCurrent,
                    onPrevious: { monthOffset -= 1 },
                    onNext: { monthOffset = min(0, monthOffset + 1) }
                )

                Spacer()
            }
            .frame(minHeight: 26)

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

                let displayCount = cachedTransactionCount ?? currentMonthTransactions.count
                Text(displayCount == 1 ? "1 Transaction Found" : "\(displayCount) Transactions Found")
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

    private func loadMonthTransactions() {
        let period = activePeriod
        let start = period.start
        let end = period.end
        let descriptor = FetchDescriptor<Transaction>(
            predicate: #Predicate<Transaction> { tx in
                tx.occurredAt >= start && tx.occurredAt < end
            },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        let fetched = ((try? modelContext.fetch(descriptor)) ?? []).filter {
            $0.verificationState != .mergedArchive && $0.verificationState != .discarded
        }

        var total = Decimal.zero
        var pendingFX = 0
        var todayTotal = Decimal.zero
        let calendar = Calendar.current
        let now = Date()

        for tx in fetched where tx.isCountedInSpending {
            if let converted = tx.signedSpendingAmount(in: homeCurrency) {
                total += converted
                if period.isCurrent && calendar.isDate(tx.occurredAt, inSameDayAs: now) {
                    todayTotal += converted
                }
            } else {
                pendingFX += 1
            }
        }

        currentMonthTransactions = fetched
        monthlySummary = (total, pendingFX)
        spentToday = todayTotal
        cachedTransactionCount = fetched.count
        let currentVersion = AppSummaryCache.currentDataVersion
        loadedDataVersion = currentVersion
        loadedMonthKey = ledgerCacheKey
        AppSummaryCache.saveLedgerSummary(
            .init(
                dataVersion: currentVersion,
                cachedAt: Date(),
                total: total,
                pendingFXCount: pendingFX,
                todaySpent: todayTotal,
                transactionCount: fetched.count
            ),
            for: ledgerCacheKey
        )
        rebuildGroupedRows(from: fetched)
    }

    private func rebuildGroupedRows(from source: [Transaction]? = nil) {
        let list = source ?? currentMonthTransactions
        let filtered = list.filter {
            selectedFilter.matches($0, homeCurrency: homeCurrency, query: searchText)
        }
        let calendar = Calendar.current
        let dict = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.occurredAt) }
        groupedByDay = dict
            .sorted { $0.key > $1.key }
            .map { (day: $0.key, items: $0.value) }
    }

    private func remove(_ tx: Transaction) {
        let id = tx.id
        currentMonthTransactions.removeAll { $0.id == id }
        cachedTransactionCount = currentMonthTransactions.count
        rebuildGroupedRows()
        let container = modelContext.container
        Task {
            let coordinator = IngestionCoordinator(modelContainer: container)
            try? await coordinator.softRemoveTransaction(id: id)
            await MainActor.run {
                refreshNonce &+= 1
            }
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
