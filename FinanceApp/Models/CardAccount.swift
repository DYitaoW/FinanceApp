import Foundation
import SwiftData

/// Loosely tracked card/account linked by Wallet pass name and/or last-4 digits.
/// No account numbers or bank credentials are ever stored.
@Model
final class CardAccount {
    var id: UUID = UUID()
    var displayName: String = "Unknown Card"
    var issuerName: String?
    var last4: String?
    var walletPassName: String?
    var accountType: String = "credit"
    var isHidden: Bool = false

    @Relationship(deleteRule: .nullify, inverse: \Transaction.cardAccount)
    var transactions: [Transaction]? = []

    init(
        id: UUID = UUID(),
        displayName: String,
        issuerName: String? = nil,
        last4: String? = nil,
        walletPassName: String? = nil,
        accountType: String = "credit",
        isHidden: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.issuerName = issuerName
        self.last4 = last4
        self.walletPassName = walletPassName
        self.accountType = accountType
        self.isHidden = isHidden
    }

    var shortLabel: String {
        if let last4, !last4.isEmpty {
            return "••\(last4)"
        }
        return displayName
    }
}
