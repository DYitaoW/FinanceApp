import Foundation
import SwiftData
import SwiftUI

struct ReviewItemCard: View {
    let item: ReviewItem
    let duplicateTarget: Transaction?
    let modelContainer: ModelContainer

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
                .foregroundStyle(AppColor.terracotta)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(AppColor.terracottaTint, in: Capsule())

                Spacer()

                if let score = item.duplicateScore {
                    Text("\(Int(score))% Match")
                        .font(.appPill)
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(AppColor.sageTint, in: Capsule())
                }
            }

            if let tx = item.transaction {
                if let duplicateTarget {
                    transactionComparisonBlock(label: "NEW", transaction: tx)

                    transactionComparisonBlock(label: "EXISTING MATCH", transaction: duplicateTarget)

                    actionButtons(
                        primary: "Ignore Duplicate",
                        secondary: "Keep Both",
                        onPrimary: { await run { try await $0.mergeDuplicate(reviewItemID: item.id) } },
                        onSecondary: { await run { try await $0.keepBothDuplicates(reviewItemID: item.id) } }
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

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tx.cleanMerchant)
                                .font(.appMerchant)
                                .foregroundStyle(AppColor.inkPrimary)
                            Text(tx.direction.displayName)
                                .font(.caption)
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                        Spacer()
                        Text(signedAmount(for: tx))
                            .font(.appCardAmount)
                            .monospacedDigit()
                            .foregroundStyle(amountColor(for: tx))
                    }

                    actionButtons(
                        primary: "Approve",
                        secondary: "Ignore",
                        onPrimary: { await run { try await $0.confirmReviewItem(id: item.id) } },
                        onSecondary: { await run { try await $0.discardReviewItem(id: item.id) } }
                    )
                }
            }
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func transactionComparisonBlock(label: String, transaction: Transaction) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(label)
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(label == "NEW" ? AppColor.terracotta : AppColor.sage)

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
