import Foundation
import SwiftData

/// Immutable write-ahead audit record written immediately when a capture signal arrives.
/// Uniqueness of `idempotencyKey` is enforced in code (CloudKit-safe).
@Model
final class RawCaptureEvent {
    var id: UUID = UUID()
    var idempotencyKey: String = ""
    var sourceTypeRaw: String = CaptureSourceType.notification.rawValue
    var sourceAppOrSender: String = ""
    var title: String?
    var rawBody: String = ""
    var structuredAmount: Decimal?
    var structuredCurrency: String?
    var structuredMerchant: String?
    var structuredCardName: String?
    var receivedAt: Date = Date()
    var processingStatusRaw: String = ProcessingStatus.pending.rawValue
    var filterReason: String?
    var parserVersion: String = "pending"

    var linkedTransaction: Transaction?

    init(
        id: UUID = UUID(),
        idempotencyKey: String,
        sourceType: CaptureSourceType,
        sourceAppOrSender: String,
        title: String? = nil,
        rawBody: String,
        structuredAmount: Decimal? = nil,
        structuredCurrency: String? = nil,
        structuredMerchant: String? = nil,
        structuredCardName: String? = nil,
        receivedAt: Date = Date(),
        processingStatus: ProcessingStatus = .pending,
        filterReason: String? = nil,
        parserVersion: String = "pending"
    ) {
        self.id = id
        self.idempotencyKey = idempotencyKey
        self.sourceTypeRaw = sourceType.rawValue
        self.sourceAppOrSender = sourceAppOrSender
        self.title = title
        self.rawBody = rawBody
        self.structuredAmount = structuredAmount
        self.structuredCurrency = structuredCurrency
        self.structuredMerchant = structuredMerchant
        self.structuredCardName = structuredCardName
        self.receivedAt = receivedAt
        self.processingStatusRaw = processingStatus.rawValue
        self.filterReason = filterReason
        self.parserVersion = parserVersion
    }

    var sourceType: CaptureSourceType {
        get { CaptureSourceType(rawValue: sourceTypeRaw) ?? .notification }
        set { sourceTypeRaw = newValue.rawValue }
    }

    var processingStatus: ProcessingStatus {
        get { ProcessingStatus(rawValue: processingStatusRaw) ?? .pending }
        set { processingStatusRaw = newValue.rawValue }
    }

    var combinedDisplayText: String {
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(title)\n\(rawBody)"
        }
        return rawBody
    }
}
