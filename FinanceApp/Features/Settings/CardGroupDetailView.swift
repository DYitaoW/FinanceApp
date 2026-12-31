import SwiftData
import SwiftUI

/// Combined detail view for cards/accounts mapped to the same user-defined group name.
/// Lets users inspect aggregated spending, rename the group, add/remove members, and jump into any card.
struct CardGroupDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    let groupKey: String
    let initialName: String

    @Query(sort: \CardAccount.displayName) private var allCards: [CardAccount]

    @State private var groupTitle: String
    @State private var showingRenameAlert: Bool = false
    @State private var renameDraft: String = ""
    @State private var showingUngroupConfirm: Bool = false

    init(groupKey: String, initialName: String) {
        self.groupKey = groupKey
        self.initialName = initialName
        self._groupTitle = State(initialValue: initialName)
    }

    private var currentKey: String {
        groupTitle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var memberCards: [CardAccount] {
        allCards.filter { $0.normalizedGroupKey == currentKey }
    }

    private var availableToAdd: [CardAccount] {
        allCards.filter { $0.normalizedGroupKey != currentKey }
    }

    private var currentPeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: 0)
    }

    private var combinedTransactions: [Transaction] {
        memberCards
            .flatMap { $0.transactions ?? [] }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    private var monthTransactions: [Transaction] {
        combinedTransactions.filter {
            $0.isCountedInSpending && $0.occurredAt >= currentPeriod.start && $0.occurredAt < currentPeriod.end
        }
    }

    private var monthSpent: Decimal {
        monthTransactions.reduce(Decimal.zero) { partial, tx in
            partial + (tx.signedSpendingAmount(in: homeCurrency) ?? .zero)
        }
    }

    private var topCategories: [(name: String, amount: Decimal)] {
        var buckets: [String: Decimal] = [:]
        for tx in monthTransactions {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            buckets[tx.category?.name ?? "Other", default: .zero] += amt
        }
        return buckets
            .filter { $0.value > 0 }
            .sorted { $0.value > $1.value }
            .prefix(5)
            .map { (name: $0.key, amount: $0.value) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Hero Combined Summary
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("GROUPED ACCOUNT", systemImage: "rectangle.stack")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                        Spacer()
                        Text("\(memberCards.count) \(memberCards.count == 1 ? "card" : "cards")")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(BudgetCalculations.compactCurrency(monthSpent, code: homeCurrency))
                            .font(.appDisplay(36))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                        Text("spent · \(currentPeriod.label)")
                            .font(.subheadline)
                            .foregroundStyle(AppColor.inkSecondary)
                    }

                    Text("\(monthTransactions.count) \(monthTransactions.count == 1 ? "charge" : "charges") this month · \(combinedTransactions.count) total linked")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)
                }
                .padding(AppMetrics.heroPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                // Member Accounts
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("INCLUDED ACCOUNTS")
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.leading, 4)
                        Spacer()
                        if !availableToAdd.isEmpty {
                            Menu {
                                ForEach(availableToAdd) { card in
                                    Button {
                                        card.groupName = groupTitle
                                        try? modelContext.save()
                                    } label: {
                                        if let last4 = card.last4, !last4.isEmpty {
                                            Text("\(card.displayName) (••\(last4))")
                                        } else {
                                            Text(card.displayName)
                                        }
                                    }
                                }
                            } label: {
                                Label("Add", systemImage: "plus")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppColor.sage)
                            }
                        }
                    }

                    if memberCards.isEmpty {
                        Text("No accounts remain in this group.")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(memberCards.enumerated()), id: \.element.id) { idx, card in
                                HStack(spacing: 10) {
                                    NavigationLink {
                                        CardAccountDetailView(card: card)
                                    } label: {
                                        HStack(spacing: 10) {
                                            ZStack {
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .fill(AppColor.inset)
                                                    .frame(width: 32, height: 32)
                                                Image(systemName: CardAccountDetector.symbolName(for: card.accountType))
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(AppColor.inkPrimary)
                                            }

                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(card.displayName)
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundStyle(AppColor.inkPrimary)
                                                    .lineLimit(1)
                                                let subtitleParts = [
                                                    CardAccountDetector.typeDisplayName(card.accountType),
                                                    card.last4.flatMap { $0.isEmpty ? nil : "••\($0)" }
                                                ].compactMap { $0 }
                                                Text(subtitleParts.joined(separator: " · "))
                                                    .font(.caption2)
                                                    .foregroundStyle(AppColor.inkSecondary)
                                            }
                                            Spacer(minLength: 4)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .navigationLinkIndicatorVisibility(.hidden)
                                    .buttonStyle(.plain)

                                    Button {
                                        card.groupName = nil
                                        try? modelContext.save()
                                    } label: {
                                        Image(systemName: "minus.circle")
                                            .font(.body)
                                            .foregroundStyle(AppColor.inkTertiary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Remove \(card.displayName) from group")
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)

                                if idx < memberCards.count - 1 {
                                    Divider().overlay(AppColor.hairline).padding(.leading, 56)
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

                // Group Actions
                HStack(spacing: 10) {
                    Button {
                        renameDraft = groupTitle
                        showingRenameAlert = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.inkPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                    }
                    .buttonStyle(.plain)

                    Button(role: .destructive) {
                        showingUngroupConfirm = true
                    } label: {
                        Text("Ungroup All")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.budgetRed)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .background(AppColor.budgetRedTint, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(memberCards.isEmpty)
                    .opacity(memberCards.isEmpty ? 0.5 : 1)
                }

                // Top Categories
                if !topCategories.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("CATEGORIES THIS MONTH")
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.leading, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(topCategories.enumerated()), id: \.offset) { idx, item in
                                HStack {
                                    Text(item.name)
                                        .font(.subheadline)
                                        .foregroundStyle(AppColor.inkPrimary)
                                    Spacer()
                                    Text(BudgetCalculations.compactCurrency(item.amount, code: homeCurrency))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(AppColor.inkPrimary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                if idx < topCategories.count - 1 {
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

                // Recent Transactions
                if !combinedTransactions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("RECENT TRANSACTIONS")
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.leading, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(combinedTransactions.prefix(20).enumerated()), id: \.element.id) { idx, tx in
                                NavigationLink {
                                    TransactionDetailView(transaction: tx)
                                } label: {
                                    LedgerRowView(transaction: tx)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .contentShape(Rectangle())
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                                .buttonStyle(.plain)

                                if idx < min(20, combinedTransactions.count) - 1 {
                                    Divider().overlay(AppColor.hairline).padding(.leading, 56)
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
            .padding(AppMetrics.screenMargin)
        }
        .background(AppColor.canvas)
        .navigationTitle(groupTitle)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Rename Group", isPresented: $showingRenameAlert) {
            TextField("Group name", text: $renameDraft)
            Button("Save") {
                let trimmed = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                for card in memberCards {
                    card.groupName = trimmed
                }
                groupTitle = trimmed
                try? modelContext.save()
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Ungroup All Accounts?", isPresented: $showingUngroupConfirm) {
            Button("Ungroup", role: .destructive) {
                for card in memberCards {
                    card.groupName = nil
                }
                try? modelContext.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Accounts and transactions stay intact and will appear separately again.")
        }
    }
}

#Preview("Light") {
    NavigationStack {
        CardGroupDetailView(groupKey: "chase sapphire", initialName: "Chase Sapphire")
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        CardGroupDetailView(groupKey: "chase sapphire", initialName: "Chase Sapphire")
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.dark)
}
