import Foundation
import SwiftData
import SwiftUI

/// Single unified History screen shared across all root tabs (`Home`, `Insights`, `Transactions`, `Assistant`).
/// Uses the clean Insights month row design and includes/excludes sections based on `mode`:
/// - `.home`: `Recently Removed` + year/month rows → opens `CategoryBudgetsView` for that month.
/// - `.insights`: year/month rows only → opens pushed `InsightsView` snapshot for that month.
/// - `.transactions`: `Recently Removed` + year/month rows → opens `MonthLedgerView` for that month.
/// - `.assistant`: dedicated `Chat History` view.
struct HistoryView: View {
    enum Mode: Hashable {
        case home
        case insights
        case transactions
        case assistant

        var navigationTitle: String {
            self == .assistant ? "Chat History" : "History"
        }

        var showsRecentlyRemoved: Bool {
            self == .home || self == .transactions
        }
    }

    let mode: Mode
    var onSelectAssistantThread: ((UUID) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @State private var allTransactions: [Transaction] = []
    @State private var assistantThreads: [AssistantThread] = []
    @State private var removedCount: Int = 0
    @State private var yearSections: [MonthlyHistoryBuilder.YearSection] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if mode == .assistant {
                    if assistantThreads.isEmpty {
                        assistantEmptyState
                    } else {
                        assistantThreadList
                    }
                } else {
                    if mode.showsRecentlyRemoved {
                        recentlyRemovedCard
                    }

                    if yearSections.isEmpty {
                        emptyHistoryCard
                    } else {
                        ForEach(yearSections) { section in
                            yearSectionCard(section)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle(mode.navigationTitle)
        .task {
            loadData()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    // MARK: - Sections

    private var recentlyRemovedCard: some View {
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
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
    }

    private func yearSectionCard(_ section: MonthlyHistoryBuilder.YearSection) -> some View {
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
                        destination(for: entry)
                    } label: {
                        monthRow(entry)
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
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

    /// Clean unified month row design adopted from Insights History.
    private func monthRow(_ entry: MonthlyHistoryBuilder.MonthEntry) -> some View {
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
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func destination(for entry: MonthlyHistoryBuilder.MonthEntry) -> some View {
        switch mode {
        case .home:
            CategoryBudgetsView(
                period: BudgetCalculations.currentCalendarPeriod(monthOffset: entry.monthOffset),
                homeCurrency: homeCurrency
            )
        case .insights:
            InsightsView(initialPeriodOffset: entry.monthOffset, isPushedSnapshot: true)
        case .transactions:
            MonthLedgerView(monthStart: entry.monthStart)
        case .assistant:
            EmptyView()
        }
    }

    private var emptyHistoryCard: some View {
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
    }

    private var assistantThreadList: some View {
        VStack(spacing: 0) {
            ForEach(Array(assistantThreads.enumerated()), id: \.element.id) { index, thread in
                HStack(spacing: 12) {
                    Button {
                        if let onSelectAssistantThread {
                            onSelectAssistantThread(thread.id)
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image("KandyBotIcon")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 36, height: 36)
                                .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(thread.title)
                                    .font(.appMerchant)
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .lineLimit(1)
                                Text(thread.updatedAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                                    .font(.caption2)
                                    .foregroundStyle(AppColor.inkSecondary)
                            }

                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        assistantThreads.removeAll { $0.id == thread.id }
                        modelContext.delete(thread)
                        try? modelContext.save()
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete chat")

                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                if index < assistantThreads.count - 1 {
                    Divider().overlay(AppColor.hairline).padding(.leading, 62)
                }
            }
        }
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func loadData() {
        if mode == .assistant {
            let desc = FetchDescriptor<AssistantThread>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
            assistantThreads = (try? modelContext.fetch(desc)) ?? []
        } else {
            let desc = FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
            let fetched = (try? modelContext.fetch(desc)) ?? []
            allTransactions = fetched
            removedCount = fetched.filter { $0.verificationState == .discarded }.count
            yearSections = MonthlyHistoryBuilder.yearSections(
                transactions: fetched,
                homeCurrency: homeCurrency,
                includeCurrentMonth: true
            )
        }
    }

    private var assistantEmptyState: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppColor.inset)
                    .frame(width: 38, height: 38)
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(AppColor.inkSecondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("No past chats yet")
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                Text("Your private on-device Assistant conversations will appear here.")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            Spacer()
        }
        .padding(AppMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

#Preview("Home Light") {
    NavigationStack {
        HistoryView(mode: .home)
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Insights Warm Dark") {
    NavigationStack {
        HistoryView(mode: .insights)
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
