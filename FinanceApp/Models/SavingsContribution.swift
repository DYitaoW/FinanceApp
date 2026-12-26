import Foundation
import SwiftData

/// Individual deposit/allocation record powering Savings Goal history and undo.
/// CloudKit-safe: defaults on all fields, no @Attribute(.unique).
@Model
final class SavingsContribution {
    var id: UUID = UUID()
    var amount: Decimal = Decimal.zero
    var date: Date = Date()
    var note: String?
    var isAutoAllocation: Bool = false

    var goal: SavingsGoal?

    init(
        id: UUID = UUID(),
        amount: Decimal,
        date: Date = Date(),
        note: String? = nil,
        isAutoAllocation: Bool = false,
        goal: SavingsGoal? = nil
    ) {
        self.id = id
        self.amount = amount
        self.date = date
        self.note = note
        self.isAutoAllocation = isAutoAllocation
        self.goal = goal
    }
}
