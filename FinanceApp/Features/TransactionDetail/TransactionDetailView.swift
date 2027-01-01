import Foundation
import SwiftData
import SwiftUI

struct TransactionDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.cardTrackingEnabledKey) private var cardTrackingEnabled: Bool = false
    let transaction: Transaction

    @Query(sort: \Category.sortOrder)
    private var categories: [Category]

    @Query(sort: \CardAccount.displayName)
    private var allCards: [CardAccount]

    @State private var editedMerchant: String = ""
    @State private var selectedCategoryName: String = "Other"
    @State private var saveAliasRule: Bool = true
    @State private var savedFeedback: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection
                metadataCard
                TransactionSplitCard(transaction: transaction, categories: categories)
                TransactionTagsCard(transaction: transaction)
                sourcesSection
                editCard
            }
            .padding(AppMetrics.screenMargin)
        }
        .background(AppColor.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            editedMerchant = transaction.cleanMerchant
            selectedCategoryName = transaction.category?.name ?? "Other"
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(transaction.cleanMerchant)
                .font(.appScreenTitle)
                .foregroundStyle(AppColor.inkPrimary)

            Text(signedAmount)
                .font(.appDisplay(36))
                .monospacedDigit()
                .foregroundStyle(transaction.direction == .refund ? AppColor.refund : AppColor.inkPrimary)

            HStack(spacing: 8) {
                Text(transaction.verificationState.displayName)
                    .font(.appPill)
                    .foregroundStyle(transaction.verificationState == .needsReview ? AppColor.budgetOrange : AppColor.sage)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        transaction.verificationState == .needsReview ? AppColor.budgetOrangeTint : AppColor.sageTint,
                        in: Capsule()
                    )

                if transaction.isCategoryAISuggested {
                    Label("AI · Review", systemImage: "sparkles")
                        .font(.appPill)
                        .foregroundStyle(AppColor.budgetOrange)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(AppColor.budgetOrangeTint, in: Capsule())
                }

                if transaction.isExcludedFromTotals {
                    Text("Excluded")
                        .font(.appPill)
                        .foregroundStyle(AppColor.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(AppColor.inset, in: Capsule())
                }
            }
        }
    }

    private var metadataCard: some View {
        VStack(spacing: 0) {
            metadataRow("Type", transaction.direction.displayName)
            Divider().overlay(AppColor.hairline)
            metadataRow("Category", transaction.category?.name ?? "Other")
            Divider().overlay(AppColor.hairline)
            if cardTrackingEnabled && !allCards.isEmpty {
                HStack {
                    Text("Card")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                    Spacer()
                    Menu {
                        Button("Unassigned") {
                            transaction.cardAccount = nil
                            try? modelContext.save()
                        }
                        ForEach(allCards.filter { !$0.isHidden }) { card in
                            Button {
                                transaction.cardAccount = card
                                try? modelContext.save()
                            } label: {
                                if transaction.cardAccount?.id == card.id {
                                    Label(card.displayName, systemImage: "checkmark")
                                } else {
                                    Text(card.displayName)
                                }
                            }
                        }
                    } label: {
                        let cardLabel: String = {
                            guard let card = transaction.cardAccount else {
                                return "No info detected"
                            }
                            return card.trimmedGroupName ?? card.shortLabel ?? card.displayName
                        }()
                        HStack(spacing: 4) {
                            Text(cardLabel)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            } else {
                metadataRow("Card", transaction.cardAccount?.displayName ?? transaction.cardHint ?? "Unlinked")
            }
            Divider().overlay(AppColor.hairline)
            metadataRow("Date", transaction.occurredAt.formatted(date: .abbreviated, time: .shortened))
            if transaction.isConverted, let convertedCode = transaction.convertedCurrencyCode {
                Divider().overlay(AppColor.hairline)
                metadataRow("Original", formatCurrency(transaction.amount, code: transaction.currencyCode))
                if let rate = transaction.exchangeRateUsed {
                    Divider().overlay(AppColor.hairline)
                    let dateSuffix = transaction.exchangeRateDate.map { " · \($0)" } ?? ""
                    let fallbackTag = transaction.usedCurrentDayRateFallback ? " (today)" : ""
                    metadataRow("Rate", "1 \(transaction.currencyCode) = \(rate) \(convertedCode)\(dateSuffix)\(fallbackTag)")
                }
            }
            Divider().overlay(AppColor.hairline)
            metadataRow("Confidence", "\(Int(transaction.confidenceScore * 100))%")
        }
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private var sourcesSection: some View {
        let events = (transaction.sourceEvents ?? []).sorted { $0.receivedAt < $1.receivedAt }
        return VStack(alignment: .leading, spacing: 10) {
            Text("SOURCES · \(events.count)")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            ForEach(events) { event in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(event.sourceType.displayName.uppercased()) · \(event.sourceAppOrSender.uppercased())")
                            .font(.appPill)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Text(event.receivedAt.formatted(date: .omitted, time: .shortened))
                            .font(.appPill)
                            .foregroundStyle(AppColor.inkTertiary)
                    }

                    Text(event.combinedDisplayText)
                        .font(.appRawAlert)
                        .foregroundStyle(AppColor.inkPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if events.count > 1 {
                        Button("Undo Merge") {
                            Task {
                                let coordinator = IngestionCoordinator(modelContainer: modelContext.container)
                                try? await coordinator.undoMerge(transactionID: transaction.id, eventID: event.id)
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(AppColor.terracotta)
                        .padding(.top, 2)
                    }
                }
                .padding(12)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
            }
        }
    }

    private var editCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("EDIT")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            TextField("Merchant", text: $editedMerchant)
                .padding(12)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

            Picker("Category", selection: $selectedCategoryName) {
                ForEach(categories) { category in
                    Text(category.name).tag(category.name)
                }
            }
            .tint(AppColor.sage)

            AppToggleRow(title: "Remember rule", isOn: $saveAliasRule)

            Button {
                Task {
                    let coordinator = IngestionCoordinator(modelContainer: modelContext.container)
                    try? await coordinator.updateTransactionAndSaveAlias(
                        transactionID: transaction.id,
                        cleanMerchant: editedMerchant,
                        categoryName: selectedCategoryName,
                        saveAlias: saveAliasRule
                    )
                    savedFeedback = "Saved"
                }
            } label: {
                Text("Save")
                    .font(.appMerchant)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: AppMetrics.buttonMinHeight)
                    .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
            }

            if let savedFeedback {
                Text(savedFeedback)
                    .font(.footnote)
                    .foregroundStyle(AppColor.sage)
            }
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private var signedAmount: String {
        let displayAmount = transaction.convertedAmount ?? transaction.amount
        let displayCode = transaction.convertedAmount != nil ? (transaction.convertedCurrencyCode ?? transaction.currencyCode) : transaction.currencyCode
        let base = formatCurrency(displayAmount, code: displayCode)
        return transaction.direction == .refund ? "+\(base)" : "-\(base)"
    }

    private func metadataRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.footnote)
                .foregroundStyle(AppColor.inkSecondary)
            Spacer()
            Text(value)
                .font(.footnote.weight(.medium))
                .foregroundStyle(AppColor.inkPrimary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

#Preview("Light") {
    let container = PreviewFixtures.populatedContainer()
    let tx = (try? container.mainContext.fetch(FetchDescriptor<Transaction>()).first)
    return NavigationStack {
        if let tx {
            TransactionDetailView(transaction: tx)
        }
    }
    .modelContainer(container)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let container = PreviewFixtures.populatedContainer()
    let tx = (try? container.mainContext.fetch(FetchDescriptor<Transaction>()).first)
    return NavigationStack {
        if let tx {
            TransactionDetailView(transaction: tx)
        }
    }
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
