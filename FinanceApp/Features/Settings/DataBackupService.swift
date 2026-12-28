import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Local-only JSON backup & restore + CSV transaction export.
/// Uses exact decimal strings to avoid binary floating-point drift.
nonisolated enum DataBackupService {

    struct KandyBackup: Codable, Sendable {
        var version: Int = 1
        var exportedAt: Date = Date()
        var categories: [CategoryDTO]
        var merchantAliases: [MerchantAliasDTO]
        var budgetRules: [BudgetRuleDTO]
        var savingsGoals: [SavingsGoalDTO]
        var recurringExpenses: [RecurringDTO]
        var transactions: [TransactionDTO]
    }

    struct CategoryDTO: Codable, Sendable {
        var id: UUID
        var name: String
        var symbolName: String
        var colorToken: String
        var isSystem: Bool
        var sortOrder: Int
    }

    struct MerchantAliasDTO: Codable, Sendable {
        var id: UUID
        var normalizedPattern: String
        var displayName: String
        var categoryName: String?
        var createdByUser: Bool
        var isAISuggested: Bool
        var matchCount: Int
        var lastUsedAt: Date
    }

    struct BudgetRuleDTO: Codable, Sendable {
        var id: UUID
        var monthlyLimit: String
        var upcomingBillsReserve: String
        var rolloverEnabled: Bool
        var showPacingTick: Bool
        var isOverallCap: Bool
        var categoryName: String?
    }

    struct ContributionDTO: Codable, Sendable {
        var id: UUID
        var amount: String
        var date: Date
        var note: String?
        var isAutoAllocation: Bool
    }

    struct SavingsGoalDTO: Codable, Sendable {
        var id: UUID
        var name: String
        var targetAmount: String
        var currentAmount: String
        var targetDate: Date?
        var autoAllocateAmount: String
        var autoAllocateDay: Int
        var lastAutoAllocatedMonthKey: String?
        var surplusSharePercent: Int
        var sortOrder: Int
        var contributions: [ContributionDTO]
    }

    struct RecurringDTO: Codable, Sendable {
        var id: UUID
        var name: String
        var amount: String
        var currencyCode: String
        var frequencyRaw: String
        var startDate: Date
        var nextDueDate: Date
        var isActive: Bool
        var categoryName: String?
    }

    struct TransactionDTO: Codable, Sendable {
        var id: UUID
        var amount: String
        var currencyCode: String
        var directionRaw: String
        var occurredAt: Date
        var rawMerchant: String
        var cleanMerchant: String
        var isPending: Bool
        var verificationStateRaw: String
        var confidenceScore: Double
        var note: String?
        var isExcludedFromTotals: Bool
        var cardHint: String?
        var hasVerifiedDate: Bool
        var convertedAmount: String?
        var convertedCurrencyCode: String?
        var exchangeRateUsed: String?
        var exchangeRateDate: String?
        var usedCurrentDayRateFallback: Bool
        var isCategoryAISuggested: Bool
        var categoryName: String?
    }

    struct RestoreSummary: Sendable {
        let transactions: Int
        let goals: Int
        let rules: Int
    }

    @MainActor
    static func makeJSONData(from context: ModelContext) throws -> Data {
        let categories = try context.fetch(FetchDescriptor<Category>())
        let aliases = try context.fetch(FetchDescriptor<MerchantAlias>())
        let rules = try context.fetch(FetchDescriptor<BudgetRule>())
        let goals = try context.fetch(FetchDescriptor<SavingsGoal>())
        let recurring = try context.fetch(FetchDescriptor<RecurringExpense>())
        let transactions = try context.fetch(FetchDescriptor<Transaction>())

        let backup = KandyBackup(
            categories: categories.map {
                CategoryDTO(id: $0.id, name: $0.name, symbolName: $0.symbolName, colorToken: $0.colorToken, isSystem: $0.isSystem, sortOrder: $0.sortOrder)
            },
            merchantAliases: aliases.map {
                MerchantAliasDTO(
                    id: $0.id,
                    normalizedPattern: $0.normalizedPattern,
                    displayName: $0.displayName,
                    categoryName: $0.defaultCategory?.name,
                    createdByUser: $0.createdByUser,
                    isAISuggested: $0.isAISuggested,
                    matchCount: $0.matchCount,
                    lastUsedAt: $0.lastUsedAt
                )
            },
            budgetRules: rules.map {
                BudgetRuleDTO(
                    id: $0.id,
                    monthlyLimit: decimalString($0.monthlyLimit),
                    upcomingBillsReserve: decimalString($0.upcomingBillsReserve),
                    rolloverEnabled: $0.rolloverEnabled,
                    showPacingTick: $0.showPacingTick,
                    isOverallCap: $0.isOverallCap,
                    categoryName: $0.category?.name
                )
            },
            savingsGoals: goals.map { goal in
                SavingsGoalDTO(
                    id: goal.id,
                    name: goal.name,
                    targetAmount: decimalString(goal.targetAmount),
                    currentAmount: decimalString(goal.currentAmount),
                    targetDate: goal.targetDate,
                    autoAllocateAmount: decimalString(goal.autoAllocateAmount),
                    autoAllocateDay: goal.autoAllocateDay,
                    lastAutoAllocatedMonthKey: goal.lastAutoAllocatedMonthKey,
                    surplusSharePercent: goal.surplusSharePercent,
                    sortOrder: goal.sortOrder,
                    contributions: (goal.contributions ?? []).map {
                        ContributionDTO(id: $0.id, amount: decimalString($0.amount), date: $0.date, note: $0.note, isAutoAllocation: $0.isAutoAllocation)
                    }
                )
            },
            recurringExpenses: recurring.map {
                RecurringDTO(
                    id: $0.id,
                    name: $0.name,
                    amount: decimalString($0.amount),
                    currencyCode: $0.currencyCode,
                    frequencyRaw: $0.frequencyRaw,
                    startDate: $0.startDate,
                    nextDueDate: $0.nextDueDate,
                    isActive: $0.isActive,
                    categoryName: $0.category?.name
                )
            },
            transactions: transactions.map {
                TransactionDTO(
                    id: $0.id,
                    amount: decimalString($0.amount),
                    currencyCode: $0.currencyCode,
                    directionRaw: $0.directionRaw,
                    occurredAt: $0.occurredAt,
                    rawMerchant: $0.rawMerchant,
                    cleanMerchant: $0.cleanMerchant,
                    isPending: $0.isPending,
                    verificationStateRaw: $0.verificationStateRaw,
                    confidenceScore: $0.confidenceScore,
                    note: $0.note,
                    isExcludedFromTotals: $0.isExcludedFromTotals,
                    cardHint: $0.cardHint,
                    hasVerifiedDate: $0.hasVerifiedDate,
                    convertedAmount: $0.convertedAmount.map(decimalString),
                    convertedCurrencyCode: $0.convertedCurrencyCode,
                    exchangeRateUsed: $0.exchangeRateUsed.map(decimalString),
                    exchangeRateDate: $0.exchangeRateDate,
                    usedCurrentDayRateFallback: $0.usedCurrentDayRateFallback,
                    isCategoryAISuggested: $0.isCategoryAISuggested,
                    categoryName: $0.category?.name
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    @MainActor
    static func makeCSVData(from context: ModelContext) throws -> Data {
        let descriptor = FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        let transactions = try context.fetch(descriptor)
        let iso = ISO8601DateFormatter()
        var lines: [String] = ["Date,Merchant,Category,Type,Amount,Currency,Status,Note"]

        for tx in transactions where tx.verificationState != .mergedArchive && tx.verificationState != .discarded {
            let row = [
                csvEscape(iso.string(from: tx.occurredAt)),
                csvEscape(tx.cleanMerchant),
                csvEscape(tx.category?.name ?? "Other"),
                csvEscape(tx.direction.displayName),
                csvEscape(decimalString(tx.amount)),
                csvEscape(tx.currencyCode),
                csvEscape(tx.originBadge),
                csvEscape(tx.note ?? "")
            ].joined(separator: ",")
            lines.append(row)
        }

        return Data(lines.joined(separator: "\n").utf8)
    }

    @MainActor
    static func restore(from data: Data, into context: ModelContext) throws -> RestoreSummary {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(KandyBackup.self, from: data)

        // Clear existing local records cleanly before re-inserting the backup.
        for item in try context.fetch(FetchDescriptor<ReviewItem>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<Transaction>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<SavingsContribution>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<SavingsGoal>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<RecurringExpense>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<BudgetRule>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<MerchantAlias>()) { context.delete(item) }
        for item in try context.fetch(FetchDescriptor<Category>()) { context.delete(item) }

        var categoriesByName: [String: Category] = [:]
        for dto in backup.categories {
            let cat = Category(id: dto.id, name: dto.name, symbolName: dto.symbolName, colorToken: dto.colorToken, isSystem: dto.isSystem, sortOrder: dto.sortOrder)
            context.insert(cat)
            categoriesByName[dto.name] = cat
        }

        for dto in backup.merchantAliases {
            let alias = MerchantAlias(
                id: dto.id,
                normalizedPattern: dto.normalizedPattern,
                displayName: dto.displayName,
                defaultCategory: dto.categoryName.flatMap { categoriesByName[$0] },
                createdByUser: dto.createdByUser,
                isAISuggested: dto.isAISuggested,
                matchCount: dto.matchCount,
                lastUsedAt: dto.lastUsedAt
            )
            context.insert(alias)
        }

        for dto in backup.budgetRules {
            let rule = BudgetRule(
                id: dto.id,
                monthlyLimit: parseDecimal(dto.monthlyLimit),
                upcomingBillsReserve: parseDecimal(dto.upcomingBillsReserve),
                rolloverEnabled: dto.rolloverEnabled,
                showPacingTick: dto.showPacingTick,
                isOverallCap: dto.isOverallCap,
                category: dto.categoryName.flatMap { categoriesByName[$0] }
            )
            context.insert(rule)
        }

        for dto in backup.savingsGoals {
            let goal = SavingsGoal(
                id: dto.id,
                name: dto.name,
                targetAmount: parseDecimal(dto.targetAmount),
                currentAmount: parseDecimal(dto.currentAmount),
                targetDate: dto.targetDate,
                autoAllocateAmount: parseDecimal(dto.autoAllocateAmount),
                autoAllocateDay: dto.autoAllocateDay,
                lastAutoAllocatedMonthKey: dto.lastAutoAllocatedMonthKey,
                surplusSharePercent: dto.surplusSharePercent,
                sortOrder: dto.sortOrder
            )
            context.insert(goal)
            for c in dto.contributions {
                context.insert(
                    SavingsContribution(
                        id: c.id,
                        amount: parseDecimal(c.amount),
                        date: c.date,
                        note: c.note,
                        isAutoAllocation: c.isAutoAllocation,
                        goal: goal
                    )
                )
            }
        }

        for dto in backup.recurringExpenses {
            let freq = RecurrenceFrequency(rawValue: dto.frequencyRaw) ?? .monthly
            context.insert(
                RecurringExpense(
                    id: dto.id,
                    name: dto.name,
                    amount: parseDecimal(dto.amount),
                    currencyCode: dto.currencyCode,
                    frequency: freq,
                    startDate: dto.startDate,
                    nextDueDate: dto.nextDueDate,
                    isActive: dto.isActive,
                    category: dto.categoryName.flatMap { categoriesByName[$0] }
                )
            )
        }

        for dto in backup.transactions {
            let tx = Transaction(
                id: dto.id,
                amount: parseDecimal(dto.amount),
                currencyCode: dto.currencyCode,
                direction: TransactionDirection(rawValue: dto.directionRaw) ?? .purchase,
                occurredAt: dto.occurredAt,
                rawMerchant: dto.rawMerchant,
                cleanMerchant: dto.cleanMerchant,
                isPending: dto.isPending,
                verificationState: VerificationState(rawValue: dto.verificationStateRaw) ?? .userConfirmed,
                confidenceScore: dto.confidenceScore,
                note: dto.note,
                isExcludedFromTotals: dto.isExcludedFromTotals,
                cardHint: dto.cardHint,
                hasVerifiedDate: dto.hasVerifiedDate,
                convertedAmount: dto.convertedAmount.map(parseDecimal),
                convertedCurrencyCode: dto.convertedCurrencyCode,
                exchangeRateUsed: dto.exchangeRateUsed.map(parseDecimal),
                exchangeRateDate: dto.exchangeRateDate,
                usedCurrentDayRateFallback: dto.usedCurrentDayRateFallback,
                isCategoryAISuggested: dto.isCategoryAISuggested,
                category: dto.categoryName.flatMap { categoriesByName[$0] }
            )
            context.insert(tx)
        }

        try context.save()
        return RestoreSummary(
            transactions: backup.transactions.count,
            goals: backup.savingsGoals.count,
            rules: backup.merchantAliases.count
        )
    }

    private static func decimalString(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).stringValue
    }

    private static func parseDecimal(_ raw: String) -> Decimal {
        Decimal(string: raw) ?? .zero
    }

    private static func csvEscape(_ field: String) -> String {
        let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
        if escaped.contains(",") || escaped.contains("\"") || escaped.contains("\n") {
            return "\"\(escaped)\""
        }
        return escaped
    }
}

/// Lightweight `FileDocument` wrapper for exporting JSON backups and CSV files.
struct ExportedDataDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
