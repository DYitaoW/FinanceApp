import Foundation
import SwiftData
import SwiftUI

/// Lists soft-removed transactions so accidental swipes can be restored.
struct RecentlyRemovedView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(
        filter: #Predicate<Transaction> { $0.verificationStateRaw == "discarded" },
        sort: \Transaction.updatedAt,
        order: .reverse
    )
    private var removedTransactions: [Transaction]

    var body: some View {
        List {
            if removedTransactions.isEmpty {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AppColor.inset)
                            .frame(width: 36, height: 36)
                        Image(systemName: "trash")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                    }

                    Text("None removed")
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)

                    Spacer()
                }
                .padding(AppMetrics.cardPadding)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
                .listRowInsets(EdgeInsets(top: 12, leading: AppMetrics.screenMargin, bottom: 12, trailing: AppMetrics.screenMargin))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                ForEach(removedTransactions) { tx in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tx.cleanMerchant)
                                .font(.appMerchant)
                                .foregroundStyle(AppColor.inkPrimary)
                                .lineLimit(1)

                            Text("\(tx.occurredAt.formatted(.dateTime.month(.abbreviated).day())) · \(formatCurrency(tx.amount, code: tx.currencyCode))")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkSecondary)
                        }

                        Spacer()

                        Button("Restore") {
                            restore(tx)
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppColor.sageTint, in: Capsule())
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .listRowInsets(EdgeInsets(top: 4, leading: AppMetrics.screenMargin, bottom: 4, trailing: AppMetrics.screenMargin))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            deleteForever(tx)
                        } label: {
                            Label("Delete", systemImage: "trash.fill")
                        }
                        .tint(AppColor.terracotta)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppColor.canvas)
        .navigationTitle("Recently Removed")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func restore(_ tx: Transaction) {
        let id = tx.id
        let container = modelContext.container
        Task {
            let coordinator = IngestionCoordinator(modelContainer: container)
            try? await coordinator.restoreTransaction(id: id)
        }
    }

    private func deleteForever(_ tx: Transaction) {
        let id = tx.id
        let container = modelContext.container
        Task {
            let coordinator = IngestionCoordinator(modelContainer: container)
            try? await coordinator.permanentlyDeleteTransaction(id: id)
        }
    }
}

#Preview("Light") {
    NavigationStack {
        RecentlyRemovedView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        RecentlyRemovedView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
