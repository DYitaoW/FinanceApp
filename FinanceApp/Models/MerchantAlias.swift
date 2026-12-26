import Foundation
import SwiftData

/// Local memory mapping raw merchant descriptors to clean names & default categories.
/// Uniqueness of `normalizedPattern` is enforced in code (CloudKit-safe).
@Model
final class MerchantAlias {
    var id: UUID = UUID()
    var normalizedPattern: String = ""
    var displayName: String = ""
    var createdByUser: Bool = false
    var isAISuggested: Bool = false
    var matchCount: Int = 0
    var lastUsedAt: Date = Date()

    var defaultCategory: Category?

    @Relationship(deleteRule: .nullify, inverse: \Transaction.merchantAlias)
    var transactions: [Transaction]? = []

    init(
        id: UUID = UUID(),
        normalizedPattern: String,
        displayName: String,
        defaultCategory: Category? = nil,
        createdByUser: Bool = false,
        isAISuggested: Bool = false,
        matchCount: Int = 1,
        lastUsedAt: Date = Date()
    ) {
        self.id = id
        self.normalizedPattern = normalizedPattern
        self.displayName = displayName
        self.defaultCategory = defaultCategory
        self.createdByUser = createdByUser
        self.isAISuggested = isAISuggested
        self.matchCount = matchCount
        self.lastUsedAt = lastUsedAt
    }
}
