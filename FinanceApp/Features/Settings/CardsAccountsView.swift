import SwiftData
import SwiftUI

/// Settings subpage for optional card/account detection and management.
/// Lets users toggle tracking on/off, auto-detect cards from existing alerts,
/// add manual accounts (e.g., Cash), and view monthly spending per card.
struct CardsAccountsView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.cardTrackingEnabledKey) private var cardTrackingEnabled: Bool = false
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Query(sort: \CardAccount.displayName) private var cards: [CardAccount]
    @Query(sort: \Transaction.occurredAt, order: .reverse) private var transactions: [Transaction]

    @State private var statusMessage: String?
    @State private var showingAddSheet: Bool = false
    @State private var showingGroupSheet: Bool = false
    @State private var newName: String = ""
    @State private var newGroup: String = ""
    @State private var newIssuer: String = ""
    @State private var newLast4: String = ""
    @State private var newType: String = "credit"
    @State private var groupSheetName: String = ""
    @State private var selectedGroupCardIDs: Set<UUID> = []

    private var existingGroups: [String] {
        CardAccountDetector.existingGroupNames(from: cards)
    }

    private var groupedEntries: [(key: String, name: String, members: [CardAccount])] {
        var map: [String: (name: String, members: [CardAccount])] = [:]
        for card in cards {
            guard let key = card.normalizedGroupKey, let name = card.trimmedGroupName else { continue }
            if var existing = map[key] {
                existing.members.append(card)
                map[key] = existing
            } else {
                map[key] = (name: name, members: [card])
            }
        }
        return map
            .map { (key: $0.key, name: $0.value.name, members: $0.value.members) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var currentPeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: 0)
    }

    private var monthlyRows: [CardAccountDetector.CardSpendRow] {
        CardAccountDetector.spendingRows(
            cards: cards,
            transactions: transactions,
            period: currentPeriod,
            homeCurrency: homeCurrency,
            includeUnassigned: true
        )
    }

    private var unassignedCount: Int {
        transactions.filter { $0.isCountedInSpending && $0.cardAccount == nil }.count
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

                // Toggle Card
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppColor.inset)
                                .frame(width: 36, height: 36)
                            Image(systemName: "creditcard")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(cardTrackingEnabled ? AppColor.sage : AppColor.inkPrimary)
                        }

                        AppToggleRow(title: "Track by card & account", isOn: $cardTrackingEnabled)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                Text("Optional. When turned on, Kandy detects cards from last-4 digits and Apple Wallet pass names locally—no bank logins, no full card numbers.")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(.horizontal, 4)

                // Action Buttons: Auto-detect from history & combine into groups
                VStack(spacing: 8) {
                    Button {
                        runDetection()
                    } label: {
                        Label("Detect from Existing Transactions", systemImage: "wand.and.stars")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    if cards.count >= 2 {
                        Button {
                            groupSheetName = ""
                            selectedGroupCardIDs = []
                            showingGroupSheet = true
                        } label: {
                            Label("Group Accounts", systemImage: "rectangle.stack.badge.plus")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AppColor.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 42)
                                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous)
                                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Current Month Breakdown
                if cardTrackingEnabled && !monthlyRows.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("THIS MONTH · \(currentPeriod.label.uppercased())")
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.leading, 4)

                        CardBreakdownCard(rows: monthlyRows, cards: cards, homeCurrency: homeCurrency)
                    }
                }

                // Groups Section (shown when any cards are mapped to a group)
                if !groupedEntries.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("GROUPS · \(groupedEntries.count)")
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.leading, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(groupedEntries.enumerated()), id: \.element.key) { idx, group in
                                NavigationLink {
                                    CardGroupDetailView(groupKey: group.key, initialName: group.name)
                                } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(AppColor.sageTint)
                                                .frame(width: 36, height: 36)
                                            Image(systemName: "rectangle.stack")
                                                .font(.footnote.weight(.medium))
                                                .foregroundStyle(AppColor.sage)
                                        }

                                        Text(group.name)
                                            .font(.appMerchant)
                                            .foregroundStyle(AppColor.inkPrimary)
                                            .lineLimit(1)

                                        Spacer(minLength: 8)

                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(AppColor.inkTertiary)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                                .buttonStyle(.plain)

                                if idx < groupedEntries.count - 1 {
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
                }

                // All Accounts List
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("ACCOUNTS · \(cards.count)")
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.leading, 4)
                        Spacer()
                        if cards.count >= 2 {
                            Button {
                                groupSheetName = ""
                                selectedGroupCardIDs = []
                                showingGroupSheet = true
                            } label: {
                                Label("Group", systemImage: "rectangle.stack.badge.plus")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppColor.sage)
                            }
                            .buttonStyle(.plain)
                        } else if unassignedCount > 0 {
                            Text("\(unassignedCount) unassigned")
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }

                    if cards.isEmpty {
                        Text("No cards or accounts yet. Turn on tracking and tap Detect, or add one manually.")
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
                            ForEach(Array(cards.enumerated()), id: \.element.id) { idx, card in
                                NavigationLink {
                                    CardAccountDetailView(card: card)
                                } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(AppColor.inset)
                                                .frame(width: 36, height: 36)
                                            Image(systemName: CardAccountDetector.symbolName(for: card.accountType))
                                                .font(.footnote.weight(.medium))
                                                .foregroundStyle(card.isHidden ? AppColor.inkTertiary : AppColor.inkPrimary)
                                        }

                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(card.displayName)
                                                    .font(.appMerchant)
                                                    .foregroundStyle(card.isHidden ? AppColor.inkSecondary : AppColor.inkPrimary)
                                                    .lineLimit(1)
                                                if card.isHidden {
                                                    Text("Hidden")
                                                        .font(.caption2)
                                                        .foregroundStyle(AppColor.inkTertiary)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 1)
                                                        .background(AppColor.inset, in: Capsule())
                                                }
                                                if let groupName = card.trimmedGroupName {
                                                    Text(groupName)
                                                        .font(.caption2.weight(.medium))
                                                        .foregroundStyle(AppColor.sage)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 1)
                                                        .background(AppColor.sageTint, in: Capsule())
                                                        .lineLimit(1)
                                                }
                                            }
                                            let subtitleParts = [
                                                CardAccountDetector.typeDisplayName(card.accountType),
                                                card.last4.flatMap { $0.isEmpty ? nil : "••\($0)" },
                                                card.issuerName
                                            ].compactMap { $0 }
                                            Text(subtitleParts.joined(separator: " · "))
                                                .font(.caption2)
                                                .foregroundStyle(AppColor.inkSecondary)
                                                .lineLimit(1)
                                        }

                                        Spacer(minLength: 8)

                                        Text("\(card.transactions?.count ?? 0)")
                                            .font(.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(AppColor.inkTertiary)

                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(AppColor.inkTertiary)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                                .buttonStyle(.plain)

                                if idx < cards.count - 1 {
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
                }
            }
            .padding(AppMetrics.screenMargin)
        }
        .background(AppColor.canvas)
        .navigationTitle("Cards & Accounts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    resetAddForm()
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                }
                .accessibilityLabel("Add card or account")
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            addCardSheet
        }
        .sheet(isPresented: $showingGroupSheet) {
            groupCardsSheet
        }
    }

    private var groupCardsSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(spacing: 0) {
                        fieldRow("Group Name") {
                            TextField("e.g., Chase Sapphire", text: $groupSheetName)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                        if !existingGroups.isEmpty {
                            Divider().overlay(AppColor.hairline)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(existingGroups, id: \.self) { existing in
                                        Button {
                                            groupSheetName = existing
                                        } label: {
                                            Text(existing)
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(groupSheetName.caseInsensitiveCompare(existing) == .orderedSame ? .white : AppColor.inkPrimary)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(
                                                    groupSheetName.caseInsensitiveCompare(existing) == .orderedSame ? AppColor.sage : AppColor.inset,
                                                    in: Capsule()
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                            }
                        }
                    }
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )

                    Text("SELECT ACCOUNTS TO COMBINE")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                        .padding(.leading, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(cards.enumerated()), id: \.element.id) { idx, card in
                            let isSelected = selectedGroupCardIDs.contains(card.id)
                            Button {
                                if isSelected {
                                    selectedGroupCardIDs.remove(card.id)
                                } else {
                                    selectedGroupCardIDs.insert(card.id)
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(isSelected ? AppColor.sage : AppColor.inkTertiary)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(card.displayName)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(AppColor.inkPrimary)
                                            .lineLimit(1)
                                        let sub = [
                                            CardAccountDetector.typeDisplayName(card.accountType),
                                            card.last4.flatMap { $0.isEmpty ? nil : "••\($0)" },
                                            card.trimmedGroupName.map { "in \($0)" }
                                        ].compactMap { $0 }.joined(separator: " · ")
                                        Text(sub)
                                            .font(.caption2)
                                            .foregroundStyle(AppColor.inkSecondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if idx < cards.count - 1 {
                                Divider().overlay(AppColor.hairline).padding(.leading, 46)
                            }
                        }
                    }
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )

                    let canApply = !groupSheetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && !selectedGroupCardIDs.isEmpty
                    Button {
                        applyGroupSelection()
                    } label: {
                        Text("Combine Into Single Result")
                            .font(.appMerchant)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppMetrics.buttonMinHeight)
                            .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .disabled(!canApply)
                    .opacity(canApply ? 1 : 0.5)
                }
                .padding(AppMetrics.screenMargin)
            }
            .background(AppColor.canvas)
            .navigationTitle("Group Accounts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingGroupSheet = false }
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(AppColor.canvas)
    }

    private var addCardSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 0) {
                        fieldRow("Name") {
                            TextField("e.g., Cash Wallet", text: $newName)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                        Divider().overlay(AppColor.hairline)
                        fieldRow("Group") {
                            TextField("Optional", text: $newGroup)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                        Divider().overlay(AppColor.hairline)
                        fieldRow("Issuer") {
                            TextField("Optional (Chase, Amex)", text: $newIssuer)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                        Divider().overlay(AppColor.hairline)
                        fieldRow("Last 4") {
                            TextField("Optional", text: $newLast4)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                        Divider().overlay(AppColor.hairline)
                        HStack {
                            Text("Type")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Picker("Type", selection: $newType) {
                                ForEach(CardAccountDetector.accountTypes, id: \.self) { t in
                                    Text(CardAccountDetector.typeDisplayName(t)).tag(t)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(AppColor.inkPrimary)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                    }
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )

                    Button {
                        saveNewCard()
                    } label: {
                        Text("Save Account")
                            .font(.appMerchant)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppMetrics.buttonMinHeight)
                            .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
                }
                .padding(AppMetrics.screenMargin)
            }
            .background(AppColor.canvas)
            .navigationTitle("Add Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingAddSheet = false }
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }
        }
        .presentationDetents([.height(410)])
        .presentationBackground(AppColor.canvas)
    }

    private func fieldRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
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

    private func runDetection() {
        cardTrackingEnabled = true
        do {
            let result = try CardAccountDetector.detectAndLink(in: modelContext)
            statusMessage = result.summaryText
        } catch {
            statusMessage = "Could not detect accounts: \(error.localizedDescription)"
        }
    }

    private func resetAddForm() {
        newName = ""
        newGroup = ""
        newIssuer = ""
        newLast4 = ""
        newType = "credit"
    }

    private func applyGroupSelection() {
        let trimmed = groupSheetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !selectedGroupCardIDs.isEmpty else { return }
        var count = 0
        for card in cards where selectedGroupCardIDs.contains(card.id) {
            card.groupName = trimmed
            count += 1
        }
        try? modelContext.save()
        showingGroupSheet = false
        let word = count == 1 ? "account" : "accounts"
        statusMessage = "Grouped \(count) \(word) under \(trimmed)."
    }

    private func saveNewCard() {
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        let trimmedGroup = newGroup.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = String(newLast4.filter(\.isNumber).suffix(4))
        let trimmedIssuer = newIssuer.trimmingCharacters(in: .whitespacesAndNewlines)
        let card = CardAccount(
            displayName: trimmedName,
            groupName: trimmedGroup.isEmpty ? nil : trimmedGroup,
            issuerName: trimmedIssuer.isEmpty ? nil : trimmedIssuer,
            last4: digits.isEmpty ? nil : digits,
            accountType: newType
        )
        modelContext.insert(card)
        try? modelContext.save()
        cardTrackingEnabled = true
        showingAddSheet = false
        statusMessage = "Added \(trimmedName)."
    }
}

#Preview("Light") {
    NavigationStack {
        CardsAccountsView()
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        CardsAccountsView()
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.dark)
}
