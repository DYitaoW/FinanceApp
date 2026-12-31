import Foundation
import SwiftData
import SwiftUI

struct ReviewItemCard: View {
    let item: ReviewItem
    let duplicateTarget: Transaction?
    let modelContainer: ModelContainer

    @Query(sort: \Category.sortOrder)
    private var categories: [Category]

    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true

    @State private var didInitFields: Bool = false
    @State private var editedMerchant: String = ""
    @State private var editedAmountText: String = ""
    @State private var editedDirection: TransactionDirection = .purchase
    @State private var editedCategoryName: String = "Other"
    @State private var isExtractingWithAI: Bool = false
    @State private var aiExtractStatus: String?
    @State private var aiExtractIsWarning: Bool = false

    private let editableDirections: [TransactionDirection] = [
        .purchase, .refund, .income, .cardPayment, .transfer, .declined
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Group {
                    if item.reason == .aiCategoryCheck {
                        Label(item.reason.badgeTitle, systemImage: "sparkles")
                    } else {
                        Text(item.reason.badgeTitle)
                    }
                }
                .font(.appPill)
                .foregroundStyle(AppColor.budgetOrange)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(AppColor.budgetOrangeTint, in: Capsule())

                Spacer()

                if let score = item.duplicateScore {
                    Text("\(Int(score))% Match")
                        .font(.appPill)
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(AppColor.sageTint, in: Capsule())
                } else if let tx = item.transaction, tx.confidenceScore > 0 {
                    Text("\(Int(tx.confidenceScore * 100))% Confidence")
                        .font(.appPill)
                        .monospacedDigit()
                        .foregroundStyle(tx.confidenceScore >= 0.80 ? AppColor.sage : AppColor.budgetOrange)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(tx.confidenceScore >= 0.80 ? AppColor.sageTint : AppColor.budgetOrangeTint, in: Capsule())
                }
            }

            if let tx = item.transaction {
                if let duplicateTarget {
                    transactionComparisonBlock(label: "NEW", transaction: tx)

                    transactionComparisonBlock(label: "EXISTING MATCH", transaction: duplicateTarget)

                    actionButtons(
                        primary: "Keep Both",
                        secondary: "Ignore Duplicate",
                        onPrimary: { await run { try await $0.keepBothDuplicates(reviewItemID: item.id) } },
                        onSecondary: { await run { try await $0.mergeDuplicate(reviewItemID: item.id) } }
                    )
                } else {
                    if let raw = tx.sourceEvents?.first?.combinedDisplayText {
                        Text(raw)
                            .font(.appRawAlert)
                            .foregroundStyle(AppColor.inkPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                    }

                    // Editable fields before approving
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Text("Name")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkSecondary)
                            TextField("Merchant", text: $editedMerchant)
                                .font(.footnote.weight(.medium))
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(AppColor.inkPrimary)
                                .autocorrectionDisabled()
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 40)

                        Divider().overlay(AppColor.hairline)

                        HStack(spacing: 8) {
                            Text("Amount")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Text(BudgetCalculations.currencySymbol(for: tx.currencyCode))
                                .font(.caption)
                                .foregroundStyle(AppColor.inkTertiary)
                            TextField("0.00", text: $editedAmountText)
                                .keyboardType(.decimalPad)
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(amountColor(for: editedDirection))
                                .frame(minWidth: 80)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 40)

                        Divider().overlay(AppColor.hairline)

                        HStack(spacing: 8) {
                            Text("Type")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Picker("Type", selection: $editedDirection) {
                                ForEach(editableDirections, id: \.self) { dir in
                                    Text(dir.displayName).tag(dir)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(AppColor.inkPrimary)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 40)

                        if !categories.isEmpty {
                            Divider().overlay(AppColor.hairline)

                            HStack(spacing: 8) {
                                Text("Category")
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkSecondary)
                                Spacer()
                                Picker("Category", selection: $editedCategoryName) {
                                    ForEach(categories) { category in
                                        Text(category.name).tag(category.name)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(AppColor.inkPrimary)
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                        }
                    }
                    .background(AppColor.inset.opacity(0.6), in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

                    if let detail = item.detailMessage, !detail.isEmpty {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(AppColor.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if let aiExtractStatus {
                        Text(aiExtractStatus)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(aiExtractIsWarning ? AppColor.budgetOrange : AppColor.sage)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if aiFeaturesEnabled,
                       FoundationModelConfidenceChecker.isAvailable,
                       let event = tx.sourceEvents?.first {
                        Button {
                            Task { await extractWithAI(tx: tx, event: event) }
                        } label: {
                            HStack(spacing: 6) {
                                if isExtractingWithAI {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text("Extracting…")
                                } else {
                                    Image(systemName: "sparkles")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppColor.sage)
                                    Text("Extract with AI")
                                }
                            }
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 40)
                            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(isExtractingWithAI)
                    }

                    actionButtons(
                        primary: "Approve",
                        secondary: "Ignore",
                        onPrimary: {
                            let parsedAmount = DecimalParser.parseExactDecimal(editedAmountText)
                            await run {
                                try await $0.confirmReviewItem(
                                    id: item.id,
                                    editedMerchant: editedMerchant,
                                    editedAmount: parsedAmount,
                                    editedDirection: editedDirection,
                                    editedCategoryName: editedCategoryName
                                )
                            }
                        },
                        onSecondary: { await run { try await $0.discardReviewItem(id: item.id) } }
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("This item was already processed or removed.")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)

                    Button {
                        Task { await run { try await $0.discardReviewItem(id: item.id) } }
                    } label: {
                        Text("Dismiss")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 40)
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
        .onAppear {
            guard !didInitFields, let tx = item.transaction else { return }
            editedMerchant = tx.cleanMerchant
            editedAmountText = tx.amount > 0 ? NSDecimalNumber(decimal: tx.amount).stringValue : ""
            editedDirection = tx.direction == .nonTransaction ? .purchase : tx.direction
            let preferredCategory = tx.category?.name ?? "Other"
            if categories.contains(where: { $0.name == preferredCategory }) {
                editedCategoryName = preferredCategory
            } else {
                editedCategoryName = categories.first?.name ?? "Other"
            }
            didInitFields = true
        }
    }

    private func transactionComparisonBlock(label: String, transaction: Transaction) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(label)
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(label == "NEW" ? AppColor.budgetOrange : AppColor.sage)

                Spacer()

                Text(transaction.occurredAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkTertiary)
            }

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(transaction.cleanMerchant)
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(transaction.originBadge)
                            .font(.appPill)
                            .foregroundStyle(transaction.originBadge == "Reviewed" ? AppColor.sage : AppColor.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(transaction.originBadge == "Reviewed" ? AppColor.sageTint : AppColor.surface, in: Capsule())

                        if let cardLabel = transaction.cardAccount?.shortLabel {
                            Text(cardLabel)
                                .font(.appPill)
                                .foregroundStyle(AppColor.inkTertiary)
                        }

                        if transaction.isPending {
                            Text("Pending")
                                .font(.appPill)
                                .foregroundStyle(AppColor.terracotta)
                        }
                    }
                }

                Spacer()

                Text(signedAmount(for: transaction))
                    .font(.appCardAmount)
                    .monospacedDigit()
                    .foregroundStyle(amountColor(for: transaction))
            }

            if let raw = transaction.sourceEvents?.first?.combinedDisplayText {
                Text(raw)
                    .font(.appRawAlert)
                    .foregroundStyle(AppColor.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(12)
        .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
    }

    private func signedAmount(for tx: Transaction) -> String {
        let formatted = formatCurrency(tx.amount, code: tx.currencyCode)
        switch tx.direction {
        case .refund, .income: return "+\(formatted)"
        case .purchase: return "-\(formatted)"
        default: return formatted
        }
    }

    private func amountColor(for tx: Transaction) -> Color {
        if tx.direction == .refund || tx.direction == .income { return AppColor.refund }
        if tx.isExcludedFromTotals { return AppColor.inkTertiary }
        if tx.direction == .purchase { return AppColor.budgetRed }
        return AppColor.inkPrimary
    }

    private func amountColor(for direction: TransactionDirection) -> Color {
        if direction == .refund || direction == .income { return AppColor.refund }
        if direction == .purchase { return AppColor.budgetRed }
        return AppColor.inkSecondary
    }

    private func actionButtons(
        primary: String,
        secondary: String,
        onPrimary: @escaping () async -> Void,
        onSecondary: @escaping () async -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Button {
                Task { await onPrimary() }
            } label: {
                Text(primary)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
            }

            Button {
                Task { await onSecondary() }
            } label: {
                Text(secondary)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
            }
        }
    }

    private func extractWithAI(tx: Transaction, event: RawCaptureEvent) async {
        isExtractingWithAI = true
        aiExtractStatus = nil
        aiExtractIsWarning = false
        defer { isExtractingWithAI = false }

        let cleaned = BoilerplateStripper.clean(event.rawBody)
        let sourceText = cleaned.isEmpty ? event.combinedDisplayText : cleaned
        guard let extracted = await FoundationModelConfidenceChecker.extractDetails(
            cleanedText: sourceText,
            sourceApp: event.sourceAppOrSender,
            rawTitle: event.title
        ) else {
            aiExtractStatus = "Couldn't extract details from this alert."
            aiExtractIsWarning = true
            return
        }

        guard extracted.isRealTransaction else {
            let reason = extracted.note.isEmpty ? "promo, balance, or non-transaction" : extracted.note
            aiExtractStatus = "AI flagged: \(reason)"
            aiExtractIsWarning = true
            return
        }

        var updatedFields: [String] = []

        if let aiMerchant = extracted.merchant, !aiMerchant.isEmpty {
            let catalogMatch = MerchantCategorizer.match(for: aiMerchant)
            let displayName = catalogMatch.canonicalName ?? MerchantNormalizer.cleanDisplayName(for: aiMerchant)
            editedMerchant = displayName
            updatedFields.append("name")

            if catalogMatch.category != "Other",
               categories.contains(where: { $0.name == catalogMatch.category }) {
                editedCategoryName = catalogMatch.category
                updatedFields.append("category")
            } else if let aiCat = await FoundationModelCategorizer.suggest(
                rawMerchant: aiMerchant,
                amount: extracted.amount ?? tx.amount,
                currencyCode: extracted.currencyCode ?? tx.currencyCode,
                contextSnippet: sourceText,
                sourceApp: event.sourceAppOrSender,
                cardHint: tx.cardHint,
                rawTitle: event.title,
                occurredAt: tx.occurredAt,
                availableCategories: categories.map(\.name)
            ), categories.contains(where: { $0.name == aiCat.categoryName }) {
                editedCategoryName = aiCat.categoryName
                updatedFields.append("category")
            }
        }

        if let aiAmount = extracted.amount, aiAmount > 0 {
            editedAmountText = NSDecimalNumber(decimal: aiAmount).stringValue
            updatedFields.append("amount")
        }

        if let aiDirection = extracted.direction, editableDirections.contains(aiDirection) {
            editedDirection = aiDirection
            updatedFields.append("type")
        }

        if updatedFields.isEmpty {
            aiExtractStatus = "No clearer details found."
            aiExtractIsWarning = true
        } else {
            aiExtractStatus = "Updated \(updatedFields.joined(separator: ", ")) via AI — review and tap Approve."
            aiExtractIsWarning = false
        }
    }

    private func run(_ operation: (IngestionCoordinator) async throws -> Void) async {
        let coordinator = IngestionCoordinator(modelContainer: modelContainer)
        try? await operation(coordinator)
    }
}

#Preview("Light") {
    let container = PreviewFixtures.populatedContainer()
    let item = try? container.mainContext.fetch(FetchDescriptor<ReviewItem>()).first
    return Group {
        if let item {
            ReviewItemCard(item: item, duplicateTarget: nil, modelContainer: container)
                .padding()
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .modelContainer(container)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let container = PreviewFixtures.populatedContainer()
    let item = try? container.mainContext.fetch(FetchDescriptor<ReviewItem>()).first
    return Group {
        if let item {
            ReviewItemCard(item: item, duplicateTarget: nil, modelContainer: container)
                .padding()
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
