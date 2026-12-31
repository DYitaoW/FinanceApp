import Foundation
import SwiftData

/// CloudKit-safe persisted chat conversation for the on-device Assistant.
@Model
final class AssistantThread {
    var id: UUID = UUID()
    var title: String = "New Chat"
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var messagesData: Data?
    var compactSummary: String?

    init(
        id: UUID = UUID(),
        title: String = "New Chat",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        messages: [AssistantChatMessage] = [],
        compactSummary: String? = nil
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messagesData = try? JSONEncoder().encode(messages)
        self.compactSummary = compactSummary
    }

    var messages: [AssistantChatMessage] {
        get {
            guard let messagesData else { return [] }
            return (try? JSONDecoder().decode([AssistantChatMessage].self, from: messagesData)) ?? []
        }
        set {
            messagesData = try? JSONEncoder().encode(newValue)
            updatedAt = Date()
        }
    }

    var previewText: String {
        messages.first(where: { $0.role == .user })?.text ?? "Conversation"
    }
}

/// Single persisted chat message with optional verified SwiftUI result cards.
nonisolated struct AssistantChatMessage: Identifiable, Codable, Sendable, Equatable {
    enum Role: String, Codable, Sendable {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    var text: String
    var cards: [AssistantResultCard]
    var followUps: [String]
    let timestamp: Date

    init(
        id: UUID = UUID(),
        role: Role,
        text: String,
        cards: [AssistantResultCard] = [],
        followUps: [String] = [],
        timestamp: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.cards = cards
        self.followUps = followUps
        self.timestamp = timestamp
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.role = try container.decode(Role.self, forKey: .role)
        self.text = try container.decode(String.self, forKey: .text)
        self.cards = try container.decodeIfPresent([AssistantResultCard].self, forKey: .cards) ?? []
        self.followUps = try container.decodeIfPresent([String].self, forKey: .followUps) ?? []
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
    }
}

/// Structured, exact-math card rendered underneath an Assistant reply.
nonisolated enum AssistantResultCard: Identifiable, Codable, Sendable, Equatable {
    case spendingSummary(SpendingSummaryCardData)
    case comparison(ComparisonCardData)
    case topMerchants(TopMerchantsCardData)
    case budgetStatus(BudgetStatusCardData)
    case savingsGoals([SavingsGoalItemData])
    case recurringBills(RecurringBillsCardData)
    case transactionMatches(TransactionMatchesCardData)
    case draftExpense(DraftExpenseCardData)
    case tripSummary(TripSummaryCardData)
    case unusualCharges(UnusualChargesCardData)
    case goalProjection(GoalProjectionCardData)
    case draftMerchantRule(DraftMerchantRuleCardData)
    case draftSavingsContribution(DraftSavingsContributionCardData)
    case draftBudgetUpdate(DraftBudgetUpdateCardData)

    var id: UUID {
        switch self {
        case .spendingSummary(let d): d.id
        case .comparison(let d): d.id
        case .topMerchants(let d): d.id
        case .budgetStatus(let d): d.id
        case .savingsGoals(let items): items.first?.id ?? UUID()
        case .recurringBills(let d): d.id
        case .transactionMatches(let d): d.id
        case .draftExpense(let d): d.id
        case .tripSummary(let d): d.id
        case .unusualCharges(let d): d.id
        case .goalProjection(let d): d.id
        case .draftMerchantRule(let d): d.id
        case .draftSavingsContribution(let d): d.id
        case .draftBudgetUpdate(let d): d.id
        }
    }

    nonisolated struct SpendingSummaryCardData: Codable, Sendable, Equatable {
        let id: UUID
        let title: String
        let periodLabel: String
        let netSpent: Decimal
        let purchases: Decimal
        let refunds: Decimal
        let transactionCount: Int
        let dailyAverage: Decimal?
        let currencyCode: String
    }

    nonisolated struct ComparisonCardData: Codable, Sendable, Equatable {
        let id: UUID
        let title: String
        let currentLabel: String
        let currentAmount: Decimal
        let previousLabel: String
        let previousAmount: Decimal
        let delta: Decimal
        let percentChange: Double?
        let currencyCode: String
    }

    nonisolated struct MerchantItemData: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let total: Decimal
        let visits: Int
    }

    nonisolated struct TopMerchantsCardData: Codable, Sendable, Equatable {
        let id: UUID
        let title: String
        let periodLabel: String
        let currencyCode: String
        let items: [MerchantItemData]
    }

    nonisolated struct BudgetStatusCardData: Codable, Sendable, Equatable {
        let id: UUID
        let title: String
        let periodLabel: String
        let spent: Decimal
        let upcomingBills: Decimal
        let limit: Decimal
        let remaining: Decimal
        let perDayLeft: Decimal?
        let currencyCode: String
        let isOverall: Bool
    }

    nonisolated struct SavingsGoalItemData: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let current: Decimal
        let target: Decimal
        let remaining: Decimal
        let progressFraction: Double
        let targetDateLabel: String?
        let currencyCode: String
    }

    nonisolated struct RecurringBillItemData: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let amount: Decimal
        let frequencyLabel: String
        let nextDueLabel: String
        let currencyCode: String
    }

    nonisolated struct RecurringBillsCardData: Codable, Sendable, Equatable {
        let id: UUID
        let monthlyEstimate: Decimal
        let currencyCode: String
        let items: [RecurringBillItemData]
    }

    nonisolated struct TransactionMatchItemData: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let merchant: String
        let amount: Decimal
        let directionRaw: String
        let categoryName: String
        let dateLabel: String
        let currencyCode: String
    }

    nonisolated struct TransactionMatchesCardData: Codable, Sendable, Equatable {
        let id: UUID
        let title: String
        let totalMatched: Decimal
        let totalCount: Int
        let currencyCode: String
        let items: [TransactionMatchItemData]
    }

    nonisolated struct DraftExpenseCardData: Codable, Sendable, Equatable {
        let id: UUID
        var merchant: String
        var amount: Decimal
        var currencyCode: String
        var directionRaw: String
        var categoryName: String
        var occurredAt: Date
        var note: String?
        var isSaved: Bool
        var isDismissed: Bool
    }

    nonisolated struct TripSummaryCardData: Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let dateRangeLabel: String
        let statusLabel: String
        let spent: Decimal
        let budget: Decimal
        let remaining: Decimal
        let perDayLeft: Decimal?
        let transactionCount: Int
        let currencyCode: String
    }

    nonisolated struct UnusualChargeItemData: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let merchant: String
        let categoryName: String
        let amount: Decimal
        let medianAmount: Decimal
        let dateLabel: String
        let currencyCode: String
    }

    nonisolated struct UnusualChargesCardData: Codable, Sendable, Equatable {
        let id: UUID
        let periodLabel: String
        let items: [UnusualChargeItemData]
    }

    nonisolated struct GoalProjectionCardData: Codable, Sendable, Equatable {
        let id: UUID
        let goalName: String
        let remaining: Decimal
        let monthlyContribution: Decimal
        let monthsToGoal: Int
        let projectedDateLabel: String
        let currencyCode: String
    }

    nonisolated struct DraftMerchantRuleCardData: Codable, Sendable, Equatable {
        let id: UUID
        let merchantPattern: String
        let displayName: String
        let categoryName: String
        var isSaved: Bool
        var isDismissed: Bool
    }

    nonisolated struct DraftSavingsContributionCardData: Codable, Sendable, Equatable {
        let id: UUID
        let goalID: UUID
        let goalName: String
        let amount: Decimal
        let currencyCode: String
        var isSaved: Bool
        var isDismissed: Bool
    }

    nonisolated struct DraftBudgetUpdateCardData: Codable, Sendable, Equatable {
        let id: UUID
        let categoryName: String
        let currentLimit: Decimal
        let newLimit: Decimal
        let currencyCode: String
        var isSaved: Bool
        var isDismissed: Bool
    }
}
