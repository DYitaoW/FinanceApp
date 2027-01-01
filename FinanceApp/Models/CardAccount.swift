import Foundation
import SwiftData

/// Loosely tracked card/account linked by Wallet pass name and/or last-4 digits.
/// No account numbers or bank credentials are ever stored.
@Model
final class CardAccount {
    var id: UUID = UUID()
    var displayName: String = "Unknown Card"
    var groupName: String?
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
        groupName: String? = nil,
        issuerName: String? = nil,
        last4: String? = nil,
        walletPassName: String? = nil,
        accountType: String = "credit",
        isHidden: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.groupName = groupName
        self.issuerName = issuerName
        self.last4 = last4
        self.walletPassName = walletPassName
        self.accountType = accountType
        self.isHidden = isHidden
    }

    /// Trimmed group name when assigned, otherwise `nil`.
    var trimmedGroupName: String? {
        guard let raw = groupName?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return raw
    }

    /// Normalized case-insensitive key used to roll multiple cards into one result.
    var normalizedGroupKey: String? {
        trimmedGroupName?.lowercased()
    }

    /// Display label for transaction rows, review cards, and spending summaries:
    /// prefers the user's card group name, otherwise `displayName` with any raw
    /// `••XXXX` / `**XXXX` last-4 digits stripped.
    var shortLabel: String? {
        if let group = trimmedGroupName {
            return group
        }
        let stripped = displayName
            .replacingOccurrences(of: #"\s*(?:••|\*{2,4})\s*\d{4}\b"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if stripped.isEmpty || stripped.lowercased() == "card" {
            return nil
        }
        return stripped
    }
}
