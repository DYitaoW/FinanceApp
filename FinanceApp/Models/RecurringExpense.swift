import Foundation
import SwiftData

/// Manually entered recurring bill or payment (rent, utilities, cash, ACH, etc.)
/// that may not arrive via credit card notifications.
/// CloudKit-safe: defaults on all fields, no @Attribute(.unique).
@Model
final class RecurringExpense {
    var id: UUID = UUID()
    var name: String = ""
    var amount: Decimal = Decimal.zero
    var currencyCode: String = "USD"
    var frequencyRaw: String = RecurrenceFrequency.monthly.rawValue
    var startDate: Date = Date()
    var nextDueDate: Date = Date()
    var isActive: Bool = true
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var category: Category?

    init(
        id: UUID = UUID(),
        name: String,
        amount: Decimal,
        currencyCode: String = "USD",
        frequency: RecurrenceFrequency = .monthly,
        startDate: Date = Date(),
        nextDueDate: Date? = nil,
        isActive: Bool = true,
        category: Category? = nil
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.currencyCode = currencyCode.uppercased()
        self.frequencyRaw = frequency.rawValue
        self.startDate = startDate
        self.nextDueDate = nextDueDate ?? startDate
        self.isActive = isActive
        self.category = category
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var frequency: RecurrenceFrequency {
        get { RecurrenceFrequency(rawValue: frequencyRaw) ?? .monthly }
        set { frequencyRaw = newValue.rawValue }
    }
}
