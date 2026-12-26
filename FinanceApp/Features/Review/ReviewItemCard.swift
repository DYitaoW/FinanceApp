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
                    Text(formatCurrency(tx.amount, code: tx.currencyCode))
                        .font(.appCardAmount)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }

                if let duplicateTarget {
                    Divider().overlay(AppColor.hairline)
                    HStack {
                        Text("\(duplicateTarget.cleanMerchant) · \(duplicateTarget.primarySourceBadge)")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Text(formatCurrency(duplicateTarget.amount, code: duplicateTarget.currencyCode))
                            .font(.footnote.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                    }

                    actionButtons(
                        primary: "Merge",
                        secondary: "Keep Both",
                        onPrimary: { await run { try await $0.mergeDuplicate(reviewItemID: item.id) } },
                        onSecondary: { await run { try await $0.keepBothDuplicates(reviewItemID: item.id) } }
                    )
                } else {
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
