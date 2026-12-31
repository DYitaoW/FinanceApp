import Foundation
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct ReviewInboxView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(
        filter: #Predicate<ReviewItem> { $0.statusRaw == "open" },
        sort: \ReviewItem.createdAt,
        order: .reverse
    )
    private var openItems: [ReviewItem]

    @Query private var allTransactions: [Transaction]

    private var visibleItems: [ReviewItem] {
        ReviewItem.visibleOpenItems(from: openItems)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !visibleItems.isEmpty {
                    Text("\(visibleItems.count) open")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                }

                if visibleItems.isEmpty {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppColor.sageTint)
                                .frame(width: 36, height: 36)
                            Image(systemName: "checkmark")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AppColor.sage)
                        }

                        Text("All caught up")
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)

                        Spacer()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.cardPadding)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                } else {
                    ForEach(visibleItems) { item in
                        ReviewItemCard(
                            item: item,
                            duplicateTarget: lookupTransaction(id: item.candidateDuplicateID),
                            modelContainer: modelContext.container
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let coordinator = IngestionCoordinator(modelContainer: modelContext.container)
            _ = try? await coordinator.cleanupOrphanedReviewItems()
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    #if canImport(UIKit)
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    #endif
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(AppColor.sage)
            }
        }
    }

    private func lookupTransaction(id: UUID?) -> Transaction? {
        guard let id else { return nil }
        return allTransactions.first {
            $0.id == id && $0.verificationState != .discarded && $0.verificationState != .mergedArchive
        }
    }
}

#Preview("Light") {
    NavigationStack {
        ReviewInboxView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Empty — Light") {
    NavigationStack {
        ReviewInboxView()
    }
    .modelContainer(PersistenceController(inMemory: true).container)
    .preferredColorScheme(.light)
}

#Preview("Empty — Warm Dark") {
    NavigationStack {
        ReviewInboxView()
    }
    .modelContainer(PersistenceController(inMemory: true).container)
    .preferredColorScheme(.dark)
}
