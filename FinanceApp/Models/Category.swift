import Foundation
import SwiftData

/// Spending category entity (CloudKit-safe: defaults on all fields, no @Attribute(.unique)).
@Model
final class Category {
    var id: UUID = UUID()
    var name: String = "Other"
    var symbolName: String = "tag"
    var colorToken: String = "sage"
    var isSystem: Bool = true
    var sortOrder: Int = 99

    @Relationship(deleteRule: .nullify, inverse: \Transaction.category)
    var transactions: [Transaction]? = []

    @Relationship(deleteRule: .nullify, inverse: \MerchantAlias.defaultCategory)
    var aliases: [MerchantAlias]? = []

    @Relationship(deleteRule: .cascade, inverse: \BudgetRule.category)
    var budgetRules: [BudgetRule]? = []

    init(
        id: UUID = UUID(),
        name: String,
        symbolName: String,
        colorToken: String = "sage",
        isSystem: Bool = true,
        sortOrder: Int
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.colorToken = colorToken
        self.isSystem = isSystem
        self.sortOrder = sortOrder
    }

    static let defaultSeeds: [(name: String, symbol: String, color: String)] = [
        ("Dining", "fork.knife", "sage"),
        ("Groceries", "cart", "sage"),
        ("Coffee & Drinks", "cup.and.saucer", "sage"),
        ("Transportation", "car", "sage"),
        ("Shopping", "bag", "sage"),
        ("Entertainment", "film", "sage"),
        ("Health & Wellness", "heart", "sage"),
        ("Travel", "airplane", "sage"),
        ("Bills & Utilities", "bolt", "sage"),
        ("Subscriptions", "arrow.triangle.2.circlepath", "sage"),
        ("Personal Care", "sparkles", "sage"),
        ("Income", "arrow.down.left", "refund"),
        ("Transfers & Payments", "arrow.left.arrow.right", "muted"),
        ("Other", "tag", "muted")
    ]
}
