import SwiftData
import SwiftUI

/// Detail screen for a single card/account: monthly spend summary, metadata editing,
/// merge-duplicate action, category breakdown, and recent linked transactions.
struct CardAccountDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Bindable var card: CardAccount
    @Query(sort: \CardAccount.displayName) private var allCards: [CardAccount]

    @State private var showingDeleteConfirm: Bool = false
    @State private var showingNewGroupAlert: Bool = false
    @State private var newGroupDraft: String = ""
    @State private var statusMessage: String?

    private var otherCards: [CardAccount] {
        allCards.filter { $0.id != card.id }
    }

    private var existingGroups: [String] {
        CardAccountDetector.existingGroupNames(from: allCards)
    }

    private var currentPeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: 0)
    }

    private var cardTransactions: [Transaction] {
        (card.transactions ?? []).sorted { $0.occurredAt > $1.occurredAt }
    }

    private var monthTransactions: [Transaction] {
        cardTransactions.filter {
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
                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.sage)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                }

                // Hero Card Summary
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(CardAccountDetector.typeDisplayName(card.accountType).uppercased(), systemImage: CardAccountDetector.symbolName(for: card.accountType))
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                        Spacer()
                        if let last4 = card.last4, !last4.isEmpty {
                            Text("••\(last4)")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkSecondary)
                        }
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

                    Text("\(monthTransactions.count) \(monthTransactions.count == 1 ? "charge" : "charges") this month · \(cardTransactions.count) total linked")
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

                // Top Categories on This Card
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

                // Edit Account Metadata
                VStack(alignment: .leading, spacing: 6) {
                    Text("ACCOUNT DETAILS")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                        .padding(.leading, 4)

                    VStack(spacing: 0) {
                        editRow("Display Name") {
                            TextField("Set a custom name", text: $card.displayName)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                        if let pass = card.walletPassName,
                           !pass.isEmpty,
                           pass.caseInsensitiveCompare(card.displayName) != .orderedSame {
                            HStack {
                                Text("Detected as \(pass)")
                                    .font(.caption2)
                                    .foregroundStyle(AppColor.inkTertiary)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 8)
                        }
                        Divider().overlay(AppColor.hairline)
                        HStack {
                            Text("Group")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Menu {
                                Button {
                                    card.groupName = nil
                                    try? modelContext.save()
                                } label: {
                                    if card.trimmedGroupName == nil {
                                        Label("None (Separate)", systemImage: "checkmark")
                                    } else {
                                        Text("None (Separate)")
                                    }
                                }
                                if !existingGroups.isEmpty {
                                    Divider()
                                    ForEach(existingGroups, id: \.self) { group in
                                        Button {
                                            card.groupName = group
                                            try? modelContext.save()
                                        } label: {
                                            if card.trimmedGroupName?.caseInsensitiveCompare(group) == .orderedSame {
                                                Label(group, systemImage: "checkmark")
                                            } else {
                                                Text(group)
                                            }
                                        }
                                    }
                                }
                                Divider()
                                Button {
                                    newGroupDraft = ""
                                    showingNewGroupAlert = true
                                } label: {
                                    Label("New Group…", systemImage: "plus")
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(card.trimmedGroupName ?? "None")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(card.trimmedGroupName == nil ? AppColor.inkSecondary : AppColor.sage)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption2)
                                        .foregroundStyle(AppColor.inkTertiary)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        Divider().overlay(AppColor.hairline)
                        editRow("Issuer") {
                            TextField("Optional", text: Binding(
                                get: { card.issuerName ?? "" },
                                set: { card.issuerName = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
                            ))
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                        }
                        Divider().overlay(AppColor.hairline)
                        editRow("Last 4") {
                            TextField("Optional", text: Binding(
                                get: { card.last4 ?? "" },
                                set: {
                                    let digits = String($0.filter(\.isNumber).suffix(4))
                                    card.last4 = digits.isEmpty ? nil : digits
                                }
                            ))
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                        }
                        Divider().overlay(AppColor.hairline)
                        editRow("Wallet pass") {
                            TextField("Optional", text: Binding(
                                get: { card.walletPassName ?? "" },
                                set: { card.walletPassName = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
                            ))
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                        }
                        Divider().overlay(AppColor.hairline)
                        HStack {
                            Text("Type")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Picker("Type", selection: $card.accountType) {
                                ForEach(CardAccountDetector.accountTypes, id: \.self) { t in
                                    Text(CardAccountDetector.typeDisplayName(t)).tag(t)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(AppColor.inkPrimary)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        Divider().overlay(AppColor.hairline)
                        AppToggleRow(title: "Hide from Insights", isOn: $card.isHidden)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 46)
                    }
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                }

                // Merge Duplicate Card & Delete
                HStack(spacing: 10) {
                    if !otherCards.isEmpty {
                        Menu {
                            ForEach(otherCards) { target in
                                Button(target.displayName) {
                                    mergeInto(target)
                                }
                            }
                        } label: {
                            Label("Merge Into…", systemImage: "arrow.triangle.merge")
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
                    }

                    Button(role: .destructive) {
                        showingDeleteConfirm = true
                    } label: {
                        Text("Remove")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.budgetRed)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .background(AppColor.budgetRedTint, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                }

                // Recent Linked Transactions
                if !cardTransactions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("RECENT TRANSACTIONS")
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.leading, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(cardTransactions.prefix(20).enumerated()), id: \.element.id) { idx, tx in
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

                                if idx < min(20, cardTransactions.count) - 1 {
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
        .navigationTitle(card.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            try? modelContext.save()
        }
        .alert("New Group", isPresented: $showingNewGroupAlert) {
            TextField("e.g., Chase Sapphire", text: $newGroupDraft)
            Button("Assign") {
                let trimmed = newGroupDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                card.groupName = trimmed
                try? modelContext.save()
                statusMessage = "Grouped under \(trimmed)."
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Accounts with the same group name combine into one spending row.")
        }
        .alert("Remove Account?", isPresented: $showingDeleteConfirm) {
            Button("Remove", role: .destructive) {
                modelContext.delete(card)
                try? modelContext.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Transactions stay intact and simply become unassigned.")
        }
    }

    private func editRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(AppColor.inkSecondary)
            Spacer()
            content()
                .font(.footnote.weight(.medium))
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 46)
    }

    private func mergeInto(_ target: CardAccount) {
        do {
            try CardAccountDetector.merge(source: card, into: target, in: modelContext)
            dismiss()
        } catch {
            statusMessage = "Merge failed: \(error.localizedDescription)"
        }
    }
}

#Preview("Light") {
    NavigationStack {
        CardAccountDetailView(card: CardAccount(displayName: "Sapphire ••4821", issuerName: "Chase", last4: "4821"))
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        CardAccountDetailView(card: CardAccount(displayName: "Sapphire ••4821", issuerName: "Chase", last4: "4821"))
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.dark)
}
