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
}
