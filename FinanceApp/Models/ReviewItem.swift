import Foundation
import SwiftData

/// Queued review context attached to a Transaction needing user confirmation or dedup decision.
@Model
final class ReviewItem {
    var id: UUID = UUID()
    var reasonRaw: String = ReviewReason.lowConfidence.rawValue
    var detailMessage: String?
    var candidateDuplicateID: UUID?
    var duplicateScore: Double?
    var statusRaw: String = ReviewStatus.open.rawValue
    var createdAt: Date = Date()
    var resolvedAt: Date?

    var transaction: Transaction?

    init(
        id: UUID = UUID(),
        reason: ReviewReason,
        detailMessage: String? = nil,
        candidateDuplicateID: UUID? = nil,
        duplicateScore: Double? = nil,
        status: ReviewStatus = .open,
        createdAt: Date = Date(),
        transaction: Transaction? = nil
    ) {
        self.id = id
        self.reasonRaw = reason.rawValue
        self.detailMessage = detailMessage
        self.candidateDuplicateID = candidateDuplicateID
        self.duplicateScore = duplicateScore
        self.statusRaw = status.rawValue
        self.createdAt = createdAt
        self.transaction = transaction
    }

    var reason: ReviewReason {
        get { ReviewReason(rawValue: reasonRaw) ?? .lowConfidence }
        set { reasonRaw = newValue.rawValue }
    }

    var status: ReviewStatus {
        get { ReviewStatus(rawValue: statusRaw) ?? .open }
        set { statusRaw = newValue.rawValue }
    }

    /// True only when this review item is open and attached to a live, non-archived transaction.
    var isActionable: Bool {
        guard status == .open, let tx = transaction else { return false }
        return tx.verificationState != .discarded && tx.verificationState != .mergedArchive
    }

    /// Filters out orphaned/archived/discarded review items and collapses duplicate open
    /// review entries pointing to the same transaction (keeping the newest item).
    static func visibleOpenItems(from items: [ReviewItem]) -> [ReviewItem] {
        var seenTransactionIDs = Set<UUID>()
        let sorted = items
            .filter(\.isActionable)
            .sorted { $0.createdAt > $1.createdAt }

        var result: [ReviewItem] = []
        result.reserveCapacity(sorted.count)
        for item in sorted {
            guard let txID = item.transaction?.id else { continue }
            if seenTransactionIDs.insert(txID).inserted {
                result.append(item)
            }
        }
        return result
    }
}
