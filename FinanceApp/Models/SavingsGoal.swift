import Foundation
import SwiftData

/// Manual or auto-allocated long-term savings goal tracked locally (no bank login required).
/// Persists across every month until reached.
/// CloudKit-safe: defaults on all fields, no @Attribute(.unique).
@Model
final class SavingsGoal {
    var id: UUID = UUID()
    var name: String = ""
    var targetAmount: Decimal = Decimal.zero
    var currentAmount: Decimal = Decimal.zero
    var targetDate: Date?
    var autoAllocateAmount: Decimal = Decimal.zero
    var autoAllocateDay: Int = 1
    var lastAutoAllocatedMonthKey: String?
    /// Optional share (0–100) of month-end overall budget surplus allocated to this goal.
    var surplusSharePercent: Int = 0
    var sortOrder: Int = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \SavingsContribution.goal)
    var contributions: [SavingsContribution]? = []

    init(
        id: UUID = UUID(),
        name: String,
        targetAmount: Decimal,
        currentAmount: Decimal = Decimal.zero,
        targetDate: Date? = nil,
        autoAllocateAmount: Decimal = Decimal.zero,
        autoAllocateDay: Int = 1,
        lastAutoAllocatedMonthKey: String? = nil,
        surplusSharePercent: Int = 0,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.targetAmount = targetAmount
        self.currentAmount = currentAmount
        self.targetDate = targetDate
        self.autoAllocateAmount = autoAllocateAmount
        self.autoAllocateDay = autoAllocateDay
        self.lastAutoAllocatedMonthKey = lastAutoAllocatedMonthKey
        self.surplusSharePercent = max(0, min(100, surplusSharePercent))
        self.sortOrder = sortOrder
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var isReached: Bool {
        targetAmount > 0 && currentAmount >= targetAmount
    }

    var progressFraction: Double {
        guard targetAmount > 0 else { return 0 }
        let ratio = NSDecimalNumber(decimal: currentAmount / targetAmount).doubleValue
        return max(0, min(1, ratio))
    }
}
