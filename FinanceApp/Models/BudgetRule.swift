import Foundation
import SwiftData

/// Monthly spending budget rule (CloudKit-safe: defaults on all fields, no @Attribute(.unique)).
/// When `isOverallCap == true`, represents the user's overall monthly cap and optional bills reserve.
@Model
final class BudgetRule {
    var id: UUID = UUID()
    var monthlyLimit: Decimal = Decimal.zero
    var upcomingBillsReserve: Decimal = Decimal.zero
    var rolloverEnabled: Bool = false
    var isOverallCap: Bool = false
    var updatedAt: Date = Date()

    var category: Category?

    init(
        id: UUID = UUID(),
        monthlyLimit: Decimal,
        upcomingBillsReserve: Decimal = Decimal.zero,
        rolloverEnabled: Bool = false,
        isOverallCap: Bool = false,
        category: Category? = nil
    ) {
        self.id = id
        self.monthlyLimit = monthlyLimit
        self.upcomingBillsReserve = upcomingBillsReserve
        self.rolloverEnabled = rolloverEnabled
        self.isOverallCap = isOverallCap
        self.category = category
        self.updatedAt = Date()
    }
}
