import Foundation
import SwiftData

/// On-device helper that auto-detects, links, merges, and summarizes spending
/// across `CardAccount` records using only local `cardHint` and Wallet pass metadata.
@MainActor
enum CardAccountDetector {
    struct DetectionResult: Sendable {
        let linkedCount: Int
        let createdCount: Int

        var summaryText: String {
            if linkedCount == 0 && createdCount == 0 {
                return "All transactions with card hints are already linked."
            }
            let txWord = linkedCount == 1 ? "transaction" : "transactions"
            let cardWord = createdCount == 1 ? "account" : "accounts"
            if createdCount > 0 {
                return "Linked \(linkedCount) \(txWord) and detected \(createdCount) new \(cardWord)."
            }
            return "Linked \(linkedCount) \(txWord) to existing accounts."
        }
    }

    struct CardSpendRow: Identifiable, Codable, Sendable {
        let id: UUID?
        let name: String
        let subtitle: String
        let symbolName: String
        let spent: Decimal
        let purchaseCount: Int
        let share: Double
        let isUnassigned: Bool
        var groupKey: String? = nil
        var memberCardIDs: [UUID]? = nil
    }

    static func existingGroupNames(from cards: [CardAccount]) -> [String] {
        var seen: [String: String] = [:]
        for card in cards {
            guard let name = card.trimmedGroupName else { continue }
            let key = name.lowercased()
            if seen[key] == nil {
                seen[key] = name
            }
        }
        return seen.values.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static let accountTypes: [String] = ["credit", "debit", "checking", "savings", "cash"]

    static func typeDisplayName(_ raw: String) -> String {
        switch raw.lowercased() {
        case "credit": "Credit"
        case "debit": "Debit"
        case "checking": "Checking"
        case "savings": "Savings"
        case "cash": "Cash"
        default: raw.capitalized
        }
    }

    static func symbolName(for raw: String) -> String {
        switch raw.lowercased() {
        case "credit": "creditcard"
        case "debit": "creditcard.and.123"
        case "checking": "building.columns"
        case "savings": "banknote"
        case "cash": "wallet.pass"
        default: "creditcard"
        }
    }

    /// Scans all unlinked transactions and associates them with matching existing or newly
    /// created `CardAccount` records from `cardHint`, `structuredCardName`, or `sourceAppOrSender`.
    static func detectAndLink(in context: ModelContext) throws -> DetectionResult {
        let allTransactions = try context.fetch(FetchDescriptor<Transaction>())
        var cards = try context.fetch(FetchDescriptor<CardAccount>())
        var linkedCount = 0
        var createdCount = 0

        for tx in allTransactions where tx.cardAccount == nil {
            let structuredPass = tx.sourceEvents?.compactMap(\.structuredCardName).first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            let hint = tx.cardHint?.trimmingCharacters(in: .whitespacesAndNewlines)
            let last4 = extractLast4(from: hint) ?? extractLast4(from: structuredPass)
            let issuerCandidate = tx.sourceEvents?.first(where: { $0.sourceType != .wallet })?.sourceAppOrSender
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            guard last4 != nil || (structuredPass?.isEmpty == false) else { continue }

            // Match existing card by last4 first, then case-insensitive Wallet pass name
            if let last4, let match = cards.first(where: { $0.last4 == last4 }) {
                if match.walletPassName == nil, let structuredPass { match.walletPassName = structuredPass }
                if match.issuerName == nil, !issuerCandidate.isEmpty, issuerCandidate != "Apple Wallet" {
                    match.issuerName = issuerCandidate
                }
                tx.cardAccount = match
                linkedCount += 1
                continue
            }

            if let structuredPass,
               let match = cards.first(where: { $0.walletPassName?.caseInsensitiveCompare(structuredPass) == .orderedSame }) {
                if match.last4 == nil, let last4 { match.last4 = last4 }
                tx.cardAccount = match
                linkedCount += 1
                continue
            }

            // Otherwise create a new CardAccount cleanly
            let displayName: String
            if let structuredPass, !structuredPass.isEmpty {
                displayName = structuredPass
            } else if let last4 {
                displayName = (!issuerCandidate.isEmpty && issuerCandidate != "Apple Wallet")
                    ? "\(issuerCandidate) ••\(last4)"
                    : "Card ••\(last4)"
            } else {
                continue
            }

            let created = CardAccount(
                displayName: displayName,
                issuerName: (!issuerCandidate.isEmpty && issuerCandidate != "Apple Wallet") ? issuerCandidate : nil,
                last4: last4,
                walletPassName: structuredPass,
                accountType: "credit"
            )
            context.insert(created)
            cards.append(created)
            tx.cardAccount = created
            createdCount += 1
            linkedCount += 1
        }

        if linkedCount > 0 || createdCount > 0 {
            try context.save()
        }
        return DetectionResult(linkedCount: linkedCount, createdCount: createdCount)
    }

    /// Reassigns all transactions from `source` to `target`, copies any missing identifier fields,
    /// and deletes `source` safely.
    static func merge(source: CardAccount, into target: CardAccount, in context: ModelContext) throws {
        guard source.id != target.id else { return }
        let sourceID = source.id
        let allTx = try context.fetch(FetchDescriptor<Transaction>())
        for tx in allTx where tx.cardAccount?.id == sourceID {
            tx.cardAccount = target
        }
        if target.last4 == nil, let l4 = source.last4, !l4.isEmpty { target.last4 = l4 }
        if target.walletPassName == nil, let wp = source.walletPassName, !wp.isEmpty { target.walletPassName = wp }
        if target.issuerName == nil, let iss = source.issuerName, !iss.isEmpty { target.issuerName = iss }
        if target.trimmedGroupName == nil, let grp = source.trimmedGroupName { target.groupName = grp }
        context.delete(source)
        try context.save()
    }

    /// Computes spending rows per card/account (or per user-defined group) for a period,
    /// plus an optional `Unassigned` row.
    static func spendingRows(
        cards: [CardAccount],
        transactions: [Transaction],
        period: BudgetCalculations.BudgetPeriod,
        homeCurrency: String,
        includeUnassigned: Bool = true
    ) -> [CardSpendRow] {
        var totalsByID: [UUID: Decimal] = [:]
        var countsByID: [UUID: Int] = [:]
        var unassignedTotal = Decimal.zero
        var unassignedCount = 0

        for tx in transactions where tx.isCountedInSpending && tx.occurredAt >= period.start && tx.occurredAt < period.end {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            if let card = tx.cardAccount {
                totalsByID[card.id, default: .zero] += amt
                countsByID[card.id, default: 0] += 1
            } else {
                unassignedTotal += amt
                unassignedCount += 1
            }
        }

        let visibleCards = cards.filter { !$0.isHidden }
        let grandTotal = max(
            .zero,
            visibleCards.reduce(Decimal.zero) { $0 + max(.zero, totalsByID[$1.id] ?? .zero) }
            + (includeUnassigned ? max(.zero, unassignedTotal) : .zero)
        )

        var groupedMembers: [String: [CardAccount]] = [:]
        var groupDisplayNames: [String: String] = [:]
        var ungroupedCards: [CardAccount] = []

        for card in visibleCards {
            if let key = card.normalizedGroupKey, let name = card.trimmedGroupName {
                groupedMembers[key, default: []].append(card)
                if groupDisplayNames[key] == nil {
                    groupDisplayNames[key] = name
                }
            } else {
                ungroupedCards.append(card)
            }
        }

        var rows: [CardSpendRow] = []

        for (key, members) in groupedMembers {
            let spent = members.reduce(Decimal.zero) { $0 + max(.zero, totalsByID[$1.id] ?? .zero) }
            let count = members.reduce(0) { $0 + (countsByID[$1.id] ?? 0) }
            guard spent > 0 || count > 0 else { continue }
            let share = grandTotal > 0 ? NSDecimalNumber(decimal: spent / grandTotal).doubleValue : 0
            let primarySymbol = members.count == 1 ? symbolName(for: members[0].accountType) : "rectangle.stack"
            rows.append(CardSpendRow(
                id: members.count == 1 ? members[0].id : nil,
                name: groupDisplayNames[key] ?? "Group",
                subtitle: "",
                symbolName: primarySymbol,
                spent: spent,
                purchaseCount: count,
                share: share,
                isUnassigned: false,
                groupKey: key,
                memberCardIDs: members.map(\.id)
            ))
        }

        for card in ungroupedCards {
            let spent = max(.zero, totalsByID[card.id] ?? .zero)
            let count = countsByID[card.id] ?? 0
            guard spent > 0 || count > 0 else { continue }
            let share = grandTotal > 0 ? NSDecimalNumber(decimal: spent / grandTotal).doubleValue : 0
            let typeLabel = typeDisplayName(card.accountType)
            let sub = card.last4.map { !$0.isEmpty ? "\(typeLabel) · ••\($0)" : typeLabel } ?? typeLabel
            rows.append(CardSpendRow(
                id: card.id,
                name: card.displayName,
                subtitle: sub,
                symbolName: symbolName(for: card.accountType),
                spent: spent,
                purchaseCount: count,
                share: share,
                isUnassigned: false,
                groupKey: nil,
                memberCardIDs: [card.id]
            ))
        }

        rows.sort { $0.spent > $1.spent }

        if includeUnassigned && unassignedTotal > 0 {
            let share = grandTotal > 0 ? NSDecimalNumber(decimal: unassignedTotal / grandTotal).doubleValue : 0
            rows.append(CardSpendRow(
                id: nil,
                name: "Unassigned",
                subtitle: "Cash or no card detected",
                symbolName: "questionmark.circle",
                spent: unassignedTotal,
                purchaseCount: unassignedCount,
                share: share,
                isUnassigned: true,
                groupKey: nil,
                memberCardIDs: nil
            ))
        }

        return rows
    }

    static func extractLast4(from text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        guard let range = text.range(of: #"\b\d{4}\b"#, options: .regularExpression) else { return nil }
        return String(text[range])
    }
}
