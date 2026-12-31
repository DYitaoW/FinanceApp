import CryptoKit
import Foundation
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

/// Serializes all capture ingestion, deduplication, and review resolution actions
/// against SwiftData so concurrent Shortcuts bursts cannot race or double-insert.
@ModelActor
actor IngestionCoordinator {
    private let extractor: any TransactionExtracting = RegexExtractor()

    // MARK: - Seeding

    func seedDefaultCategoriesIfNeeded() throws {
        let catDescriptor = FetchDescriptor<Category>()
        var categories = try modelContext.fetch(catDescriptor)
        var didChange = false

        if categories.isEmpty {
            for (index, seed) in Category.defaultSeeds.enumerated() {
                let category = Category(
                    name: seed.name,
                    symbolName: seed.symbol,
                    colorToken: seed.color,
                    isSystem: true,
                    sortOrder: index
                )
                modelContext.insert(category)
                categories.append(category)
            }
            didChange = true
        }

        // Migrate away from deprecated "Subscriptions" category on existing installs.
        if let deprecated = categories.first(where: { $0.name == "Subscriptions" }) {
            let fallback = categories.first(where: { $0.name == "Bills & Utilities" })
                ?? categories.first(where: { $0.name == "Other" })

            let transactions = try modelContext.fetch(FetchDescriptor<Transaction>())
            for tx in transactions where tx.category?.id == deprecated.id {
                tx.category = fallback
            }
            let aliases = try modelContext.fetch(FetchDescriptor<MerchantAlias>())
            for alias in aliases where alias.defaultCategory?.id == deprecated.id {
                alias.defaultCategory = fallback
            }
            let recurring = try modelContext.fetch(FetchDescriptor<RecurringExpense>())
            for item in recurring where item.category?.id == deprecated.id {
                item.category = fallback
            }

            categories.removeAll { $0.id == deprecated.id }
            modelContext.delete(deprecated)
            didChange = true
        }

        // Seed default Unlimited BudgetRules (monthlyLimit == 0) for every spending category.
        let existingRules = try modelContext.fetch(FetchDescriptor<BudgetRule>())
        if !existingRules.contains(where: \.isOverallCap) {
            modelContext.insert(BudgetRule(monthlyLimit: .zero, isOverallCap: true))
            didChange = true
        }

        let coveredCategoryIDs = Set(existingRules.compactMap { $0.category?.id })
        for category in categories {
            guard category.name != "Income" && category.name != "Transfers & Payments" else { continue }
            guard !coveredCategoryIDs.contains(category.id) else { continue }
            modelContext.insert(BudgetRule(monthlyLimit: .zero, category: category))
            didChange = true
        }

        // Unify any legacy Overall `upcomingBillsReserve` into the `Bills & Utilities` budget rule.
        if let overall = existingRules.first(where: \.isOverallCap), overall.upcomingBillsReserve > 0 {
            if let billsCat = categories.first(where: { $0.name == "Bills & Utilities" }),
               let billsRule = existingRules.first(where: { $0.category?.id == billsCat.id }),
               billsRule.monthlyLimit <= 0 {
                billsRule.monthlyLimit = overall.upcomingBillsReserve
                billsRule.updatedAt = Date()
            }
            overall.upcomingBillsReserve = .zero
            overall.updatedAt = Date()
            didChange = true
        }

        if didChange {
            try modelContext.save()
        }
    }

    /// Runs local monthly auto-allocations for SavingsGoals once per month once the configured day arrives.
    /// Stops automatically once a goal reaches its target amount.
    func applyDueAutoAllocationsIfNeeded(now: Date = Date()) throws -> Int {
        let calendar = Calendar.current
        let dayOfMonth = calendar.component(.day, from: now)
        let monthKey = BudgetCalculations.monthKey(from: now, calendar: calendar)

        let goals = try modelContext.fetch(FetchDescriptor<SavingsGoal>())
        var appliedCount = 0

        for goal in goals {
            guard goal.autoAllocateAmount > 0 else { continue }
            guard !goal.isReached else { continue }
            guard dayOfMonth >= max(1, min(28, goal.autoAllocateDay)) else { continue }
            guard goal.lastAutoAllocatedMonthKey != monthKey else { continue }

            let remaining = goal.targetAmount - goal.currentAmount
            let actualAmount = min(goal.autoAllocateAmount, remaining)
            guard actualAmount > 0 else { continue }

            let contribution = SavingsContribution(
                amount: actualAmount,
                date: now,
                note: "Monthly auto-allocation",
                isAutoAllocation: true,
                goal: goal
            )
            modelContext.insert(contribution)
            goal.currentAmount += actualAmount
            goal.lastAutoAllocatedMonthKey = monthKey
            goal.updatedAt = now
            appliedCount += 1
        }

        if appliedCount > 0 {
            try modelContext.save()
        }
        return appliedCount
    }

    /// Allocates the previous completed month's leftover overall budget surplus into
    /// SavingsGoals configured with `surplusSharePercent > 0`. Runs at most once per month.
    func applyMonthEndSurplusIfNeeded(
        now: Date = Date(),
        homeCurrency: String = AppPreferences.defaultCurrencyCode
    ) throws -> Int {
        guard UserDefaults.standard.bool(forKey: AppPreferences.surplusAutoSaveEnabledKey) else {
            return 0
        }

        let calendar = Calendar.current
        let prevPeriod = BudgetCalculations.currentCalendarPeriod(monthOffset: -1, now: now, calendar: calendar)
        let lastProcessed = UserDefaults.standard.string(forKey: AppPreferences.lastSurplusProcessedMonthKey)
        guard lastProcessed != prevPeriod.key else { return 0 }

        let rules = try modelContext.fetch(FetchDescriptor<BudgetRule>())
        guard let overallCap = rules.first(where: \.isOverallCap)?.monthlyLimit, overallCap > 0 else {
            return 0
        }

        let transactions = try modelContext.fetch(FetchDescriptor<Transaction>())
        let hasActivity = transactions.contains {
            $0.isCountedInSpending && $0.occurredAt >= prevPeriod.start && $0.occurredAt < prevPeriod.end
        }
        let isUnlocked = AppPreferences.unlockedMonthKeys().contains(prevPeriod.key)
        guard hasActivity || isUnlocked else {
            UserDefaults.standard.set(prevPeriod.key, forKey: AppPreferences.lastSurplusProcessedMonthKey)
            return 0
        }

        let spent = BudgetCalculations.spendingTotal(
            transactions: transactions,
            in: prevPeriod,
            homeCurrency: homeCurrency
        )
        let surplus = overallCap - spent
        guard surplus > 0 else {
            UserDefaults.standard.set(prevPeriod.key, forKey: AppPreferences.lastSurplusProcessedMonthKey)
            return 0
        }

        let goals = try modelContext.fetch(FetchDescriptor<SavingsGoal>(sortBy: [SortDescriptor(\.sortOrder)]))
        let candidates = goals.compactMap { goal -> BudgetCalculations.SurplusCandidate? in
            guard !goal.isReached, goal.surplusSharePercent > 0 else { return nil }
            let remaining = goal.targetAmount - goal.currentAmount
            guard remaining > 0 else { return nil }
            return BudgetCalculations.SurplusCandidate(
                id: goal.id,
                remainingTarget: remaining,
                sharePercent: goal.surplusSharePercent
            )
        }

        let allocations = BudgetCalculations.surplusAllocations(surplus: surplus, candidates: candidates)
        let goalsByID = Dictionary(uniqueKeysWithValues: goals.map { ($0.id, $0) })
        var appliedCount = 0

        for allocation in allocations {
            guard let goal = goalsByID[allocation.goalID] else { continue }
            let contribution = SavingsContribution(
                amount: allocation.amount,
                date: now,
                note: "Monthly surplus (\(prevPeriod.label))",
                isAutoAllocation: true,
                goal: goal
            )
            modelContext.insert(contribution)
            goal.currentAmount += allocation.amount
            goal.updatedAt = now
            appliedCount += 1
        }

        UserDefaults.standard.set(prevPeriod.key, forKey: AppPreferences.lastSurplusProcessedMonthKey)
        if appliedCount > 0 {
            try modelContext.save()
        }
        return appliedCount
    }

    /// Materializes due RecurringExpense occurrences into confirmed Transactions up through today.
    func applyDueRecurringExpensesIfNeeded(now: Date = Date()) throws -> Int {
        let calendar = Calendar.current
        let endOfToday = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: now) ?? now
        let expenses = try modelContext.fetch(FetchDescriptor<RecurringExpense>())
        var generated = 0

        for expense in expenses where expense.isActive && expense.amount > 0 {
            var guardCount = 0
            while expense.nextDueDate <= endOfToday && guardCount < 24 {
                let tx = Transaction(
                    amount: expense.amount,
                    currencyCode: expense.currencyCode,
                    direction: .purchase,
                    occurredAt: expense.nextDueDate,
                    rawMerchant: expense.name,
                    cleanMerchant: expense.name,
                    verificationState: .userConfirmed,
                    confidenceScore: 1.0,
                    note: "Recurring · \(expense.frequency.displayName)",
                    hasVerifiedDate: true,
                    category: expense.category
                )
                modelContext.insert(tx)
                expense.nextDueDate = expense.frequency.nextDate(after: expense.nextDueDate, calendar: calendar)
                expense.updatedAt = now
                generated += 1
                guardCount += 1
            }
        }

        if generated > 0 {
            try modelContext.save()
        }
        return generated
    }

    // MARK: - Main Ingestion Pipeline

    @MainActor
    private static func isAppActive() -> Bool {
        #if canImport(UIKit)
        return UIApplication.shared.applicationState == .active
        #else
        return true
        #endif
    }

    func ingest(
        _ payload: CapturePayload,
        defaultCurrency: String = AppPreferences.defaultCurrencyCode,
        allowOnDeviceAI: Bool? = nil
    ) async -> IngestionResult {
        do {
            try seedDefaultCategoriesIfNeeded()

            let resolvedAllowAI: Bool
            if let allowOnDeviceAI {
                resolvedAllowAI = allowOnDeviceAI
            } else {
                resolvedAllowAI = await Self.isAppActive()
            }

            let idempotencyKey = Self.makeIdempotencyKey(for: payload)

            // [1] Idempotency check (enforced in code for CloudKit compatibility).
            let dupDescriptor = FetchDescriptor<RawCaptureEvent>(
                predicate: #Predicate { $0.idempotencyKey == idempotencyKey }
            )
            if let existingEvent = try modelContext.fetch(dupDescriptor).first {
                return IngestionResult(
                    rawEventID: existingEvent.id,
                    transactionID: existingEvent.linkedTransaction?.id,
                    outcome: .duplicateRawIgnored,
                    message: "Identical capture already recorded."
                )
            }

            // [2] Write-ahead save of immutable RawCaptureEvent BEFORE heavier work.
            let rawEvent = RawCaptureEvent(
                idempotencyKey: idempotencyKey,
                sourceType: payload.sourceType,
                sourceAppOrSender: payload.sourceAppOrSender,
                title: payload.title,
                rawBody: payload.rawBody,
                structuredAmount: payload.structuredAmount,
                structuredCurrency: payload.structuredCurrency,
                structuredMerchant: payload.structuredMerchant,
                structuredCardName: payload.structuredCardName,
                receivedAt: payload.receivedAt,
                processingStatus: .pending
            )
            modelContext.insert(rawEvent)
            try modelContext.save()

            let result = try await processRawEvent(
                rawEvent,
                payload: payload,
                defaultCurrency: defaultCurrency,
                allowOnDeviceAI: resolvedAllowAI
            )
            // Update widgets immediately when a real transaction is created or updated
            // (e.g. background Wallet tap or notification alert), never for filtered/duplicate items.
            if result.transactionID != nil,
               result.outcome != .filteredOut,
               result.outcome != .duplicateRawIgnored {
                WidgetSnapshotStore.buildAndSaveNow(container: modelContext.container)
            }
            return result
        } catch {
            return IngestionResult(
                rawEventID: nil,
                transactionID: nil,
                outcome: .failed,
                message: "Ingestion failed: \(error.localizedDescription)"
            )
        }
    }

    func reprocessPendingEvents(defaultCurrency: String = AppPreferences.defaultCurrencyCode) async -> Int {
        let pendingRaw = ProcessingStatus.pending.rawValue
        let failedRaw = ProcessingStatus.failed.rawValue
        let descriptor = FetchDescriptor<RawCaptureEvent>(
            predicate: #Predicate { $0.processingStatusRaw == pendingRaw || $0.processingStatusRaw == failedRaw },
            sortBy: [SortDescriptor(\.receivedAt)]
        )
        guard let events = try? modelContext.fetch(descriptor) else { return 0 }

        var processed = 0
        for event in events {
            let payload = CapturePayload(
                sourceType: event.sourceType,
                sourceAppOrSender: event.sourceAppOrSender,
                title: event.title,
                rawBody: event.rawBody,
                structuredAmount: event.structuredAmount,
                structuredCurrency: event.structuredCurrency,
                structuredMerchant: event.structuredMerchant,
                structuredCardName: event.structuredCardName,
                receivedAt: event.receivedAt
            )
            if (try? await processRawEvent(event, payload: payload, defaultCurrency: defaultCurrency)) != nil {
                processed += 1
            }
        }
        return processed
    }

    func pruneExpiredFilteredEvents(olderThanDays days: Int = 30) throws -> Int {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) else { return 0 }
        let filteredRaw = ProcessingStatus.filteredOut.rawValue
        let descriptor = FetchDescriptor<RawCaptureEvent>(
            predicate: #Predicate { $0.processingStatusRaw == filteredRaw && $0.receivedAt < cutoff }
        )
        let expired = try modelContext.fetch(descriptor)
        for event in expired {
            modelContext.delete(event)
        }
        if !expired.isEmpty {
            try modelContext.save()
        }
        return expired.count
    }

    /// Converts ONLY foreign transactions that do not yet have a snapshot for `defaultCurrency`.
    /// Existing snapshots are never overwritten on future days.
    func backfillMissingConversions(defaultCurrency: String = AppPreferences.defaultCurrencyCode) async -> Int {
        let target = defaultCurrency.uppercased()
        let descriptor = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.currencyCode != target }
        )
        guard let candidates = try? modelContext.fetch(descriptor) else { return 0 }

        var convertedCount = 0
        for tx in candidates {
            guard tx.amount > 0 else { continue }
            guard tx.convertedCurrencyCode != target || tx.convertedAmount == nil else { continue }

            if let snapshot = await ExchangeRateService.shared.convert(
                amount: tx.amount,
                from: tx.currencyCode,
                to: target,
                occurredAt: tx.occurredAt,
                hasVerifiedDate: tx.hasVerifiedDate
            ) {
                tx.convertedAmount = snapshot.convertedAmount
                tx.convertedCurrencyCode = snapshot.convertedCurrencyCode
                tx.exchangeRateUsed = snapshot.ratePerUnit
                tx.exchangeRateDate = snapshot.rateDate
                tx.usedCurrentDayRateFallback = snapshot.usedFallback
                tx.updatedAt = Date()
                convertedCount += 1
            }
        }
        if convertedCount > 0 {
            try? modelContext.save()
        }
        return convertedCount
    }

    // MARK: - User Review & Audit Actions

    func confirmReviewItem(
        id reviewItemID: UUID,
        editedMerchant: String? = nil,
        editedAmount: Decimal? = nil,
        editedDirection: TransactionDirection? = nil,
        editedCategoryName: String? = nil
    ) throws {
        guard let item = try fetchReviewItem(id: reviewItemID) else { return }
        item.status = .resolved
        item.resolvedAt = Date()
        if let tx = item.transaction {
            closeSiblingOpenReviewItems(for: tx, status: .resolved, resolvedAt: item.resolvedAt ?? Date(), excludingID: item.id)
            if let editedMerchant {
                let trimmed = editedMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    tx.cleanMerchant = trimmed
                }
            }
            if let editedAmount, editedAmount >= 0 {
                tx.amount = editedAmount
            }
            if let editedDirection {
                tx.direction = editedDirection
                tx.isExcludedFromTotals = editedDirection.defaultExcludedFromTotals
            }
            if let editedCategoryName, let resolvedCategory = try fetchCategory(named: editedCategoryName) {
                tx.category = resolvedCategory
            }

            tx.verificationState = .userConfirmed
            tx.isCategoryAISuggested = false
            tx.updatedAt = Date()

            // Auto-learn merchants after 2 manual approvals of the same pattern,
            // but NEVER bind a rule to the notification's sender/bank app name.
            let senderNorm = MerchantNormalizer.normalizedPattern(for: tx.sourceEvents?.first?.sourceAppOrSender ?? "")
            let pattern = MerchantNormalizer.normalizedPattern(for: tx.rawMerchant.isEmpty ? tx.cleanMerchant : tx.rawMerchant)
            let isSenderFallback = !senderNorm.isEmpty && pattern == senderNorm
            if !pattern.isEmpty && !isSenderFallback {
                let count = Self.incrementAutoLearnCount(for: pattern)
                if let alias = tx.merchantAlias {
                    if count >= 2 || editedCategoryName != nil || editedMerchant != nil {
                        alias.displayName = tx.cleanMerchant
                        if let cat = tx.category {
                            alias.defaultCategory = cat
                        }
                        alias.isAISuggested = false
                        alias.createdByUser = true
                        alias.lastUsedAt = Date()
                    }
                } else if count >= 2 {
                    let existing = try fetchAlias(pattern: pattern)
                    if let existing {
                        existing.displayName = tx.cleanMerchant
                        existing.defaultCategory = tx.category ?? existing.defaultCategory
                        existing.isAISuggested = false
                        existing.createdByUser = true
                        existing.matchCount += 1
                        existing.lastUsedAt = Date()
                        tx.merchantAlias = existing
                    } else {
                        let learned = MerchantAlias(
                            normalizedPattern: pattern,
                            displayName: tx.cleanMerchant,
                            defaultCategory: tx.category,
                            createdByUser: true,
                            isAISuggested: false
                        )
                        modelContext.insert(learned)
                        tx.merchantAlias = learned
                    }
                }
            }
        }
        try modelContext.save()
    }

    private static let autoLearnKey = "app.autoLearn.merchantApprovals"

    private static func incrementAutoLearnCount(for pattern: String) -> Int {
        var counts = (UserDefaults.standard.dictionary(forKey: autoLearnKey) as? [String: Int]) ?? [:]
        let next = (counts[pattern] ?? 0) + 1
        counts[pattern] = next
        UserDefaults.standard.set(counts, forKey: autoLearnKey)
        return next
    }

    func discardReviewItem(id reviewItemID: UUID) throws {
        guard let item = try fetchReviewItem(id: reviewItemID) else { return }
        item.status = .dismissed
        item.resolvedAt = Date()
        if let tx = item.transaction {
            tx.verificationState = .discarded
            tx.isExcludedFromTotals = true
            tx.updatedAt = Date()
            if let events = tx.sourceEvents {
                for event in events {
                    event.processingStatus = .ignoredByUser
                }
            }
            closeSiblingOpenReviewItems(for: tx, status: .dismissed, resolvedAt: item.resolvedAt ?? Date(), excludingID: item.id)
            try clearDuplicateReferences(to: tx.id)
        }
        try modelContext.save()
    }

    func mergeDuplicate(reviewItemID: UUID) throws {
        guard let item = try fetchReviewItem(id: reviewItemID) else { return }
        let now = Date()
        guard let incomingTx = item.transaction else {
            item.status = .dismissed
            item.resolvedAt = now
            try modelContext.save()
            return
        }
        guard let targetID = item.candidateDuplicateID,
              let targetTx = try fetchTransaction(id: targetID),
              targetTx.verificationState != .discarded,
              targetTx.verificationState != .mergedArchive else {
            // Target was already removed or archived; clear the stale link instead of leaving an unresolvable item.
            item.candidateDuplicateID = nil
            item.duplicateScore = nil
            try modelContext.save()
            return
        }

        // Move all source events from incomingTx into targetTx.
        if let events = incomingTx.sourceEvents {
            for event in events {
                event.linkedTransaction = targetTx
                event.processingStatus = .merged
            }
        }

        // Update finalized fields safely without overwriting userConfirmed data.
        if targetTx.verificationState != .userConfirmed {
            if targetTx.isPending && !incomingTx.isPending {
                targetTx.isPending = false
                targetTx.amount = incomingTx.amount
            }
            if targetTx.cardAccount == nil, let incomingCard = incomingTx.cardAccount {
                targetTx.cardAccount = incomingCard
            }
            if incomingTx.highestSourcePriority > targetTx.highestSourcePriority {
                targetTx.highestSourcePriority = incomingTx.highestSourcePriority
            }
        }
        targetTx.verificationState = .userConfirmed
        targetTx.updatedAt = now

        incomingTx.verificationState = .mergedArchive
        incomingTx.isExcludedFromTotals = true
        incomingTx.updatedAt = now

        item.status = .resolved
        item.resolvedAt = now
        closeSiblingOpenReviewItems(for: incomingTx, status: .resolved, resolvedAt: now, excludingID: item.id)
        closeSiblingOpenReviewItems(for: targetTx, status: .resolved, resolvedAt: now, excludingID: item.id)
        try clearDuplicateReferences(to: incomingTx.id)
        try modelContext.save()
    }

    func keepBothDuplicates(reviewItemID: UUID) throws {
        guard let item = try fetchReviewItem(id: reviewItemID) else { return }
        let now = Date()
        item.status = .resolved
        item.resolvedAt = now
        if let tx = item.transaction {
            tx.verificationState = .userConfirmed
            tx.updatedAt = now
            closeSiblingOpenReviewItems(for: tx, status: .resolved, resolvedAt: now, excludingID: item.id)
        }
        try modelContext.save()
    }

    func softRemoveTransaction(id transactionID: UUID) throws {
        guard let tx = try fetchTransaction(id: transactionID) else { return }
        let now = Date()
        tx.verificationState = .discarded
        tx.isExcludedFromTotals = true
        tx.updatedAt = now
        closeSiblingOpenReviewItems(for: tx, status: .dismissed, resolvedAt: now, excludingID: nil)
        try clearDuplicateReferences(to: tx.id)
        try modelContext.save()
    }

    func restoreTransaction(id transactionID: UUID) throws {
        guard let tx = try fetchTransaction(id: transactionID) else { return }
        tx.verificationState = .userConfirmed
        tx.isExcludedFromTotals = tx.direction.defaultExcludedFromTotals
        tx.updatedAt = Date()
        try modelContext.save()
    }

    func permanentlyDeleteTransaction(id transactionID: UUID) throws {
        guard let tx = try fetchTransaction(id: transactionID) else { return }
        try clearDuplicateReferences(to: tx.id)
        modelContext.delete(tx)
        try modelContext.save()
    }

    /// Dismisses orphaned, archived, discarded, or duplicate open ReviewItems and clears
    /// stale `candidateDuplicateID` pointers so Review never shows blank cards.
    @discardableResult
    func cleanupOrphanedReviewItems() throws -> Int {
        let openRaw = ReviewStatus.open.rawValue
        let openItems = try modelContext.fetch(
            FetchDescriptor<ReviewItem>(
                predicate: #Predicate { $0.statusRaw == openRaw },
                sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
            )
        )
        guard !openItems.isEmpty else { return 0 }

        let allTxs = try modelContext.fetch(FetchDescriptor<Transaction>())
        let liveTxIDs = Set(
            allTxs
                .filter { $0.verificationState != .discarded && $0.verificationState != .mergedArchive }
                .map(\.id)
        )

        var seenTxIDs = Set<UUID>()
        var changed = 0
        let now = Date()

        for item in openItems {
            guard let tx = item.transaction,
                  tx.verificationState != .discarded,
                  tx.verificationState != .mergedArchive else {
                item.status = .dismissed
                item.resolvedAt = now
                changed += 1
                continue
            }

            if !seenTxIDs.insert(tx.id).inserted {
                item.status = .dismissed
                item.resolvedAt = now
                changed += 1
                continue
            }

            if let targetID = item.candidateDuplicateID, !liveTxIDs.contains(targetID) {
                item.candidateDuplicateID = nil
                item.duplicateScore = nil
                changed += 1
            }
        }

        if changed > 0 {
            try modelContext.save()
        }
        return changed
    }

    private func closeSiblingOpenReviewItems(
        for tx: Transaction,
        status: ReviewStatus,
        resolvedAt: Date,
        excludingID: UUID?
    ) {
        guard let items = tx.reviewItems else { return }
        for sibling in items where sibling.status == .open && sibling.id != excludingID {
            sibling.status = status
            sibling.resolvedAt = resolvedAt
        }
    }

    private func clearDuplicateReferences(to deletedOrArchivedID: UUID) throws {
        let openRaw = ReviewStatus.open.rawValue
        let descriptor = FetchDescriptor<ReviewItem>(
            predicate: #Predicate { $0.statusRaw == openRaw && $0.candidateDuplicateID == deletedOrArchivedID }
        )
        let referencing = try modelContext.fetch(descriptor)
        for ref in referencing {
            ref.candidateDuplicateID = nil
            ref.duplicateScore = nil
        }
    }

    func undoMerge(transactionID: UUID, eventID: UUID) async throws {
        guard let tx = try fetchTransaction(id: transactionID),
              let event = tx.sourceEvents?.first(where: { $0.id == eventID }),
              (tx.sourceEvents?.count ?? 0) > 1 else { return }

        event.linkedTransaction = nil
        event.processingStatus = .pending
        tx.updatedAt = Date()
        try modelContext.save()

        let payload = CapturePayload(
            sourceType: event.sourceType,
            sourceAppOrSender: event.sourceAppOrSender,
            title: event.title,
            rawBody: event.rawBody,
            structuredAmount: event.structuredAmount,
            structuredCurrency: event.structuredCurrency,
            structuredMerchant: event.structuredMerchant,
            structuredCardName: event.structuredCardName,
            receivedAt: event.receivedAt
        )
        // Force creation as standalone transaction in Needs Review for safety.
        _ = try await processRawEvent(event, payload: payload, defaultCurrency: tx.currencyCode, skipAutoMerge: true)
    }

    func rescueFilteredEvent(id eventID: UUID) async throws -> IngestionResult? {
        let descriptor = FetchDescriptor<RawCaptureEvent>(predicate: #Predicate { $0.id == eventID })
        guard let event = try modelContext.fetch(descriptor).first else { return nil }

        event.processingStatus = .pending
        event.filterReason = nil
        try modelContext.save()

        let payload = CapturePayload(
            sourceType: event.sourceType,
            sourceAppOrSender: event.sourceAppOrSender,
            title: event.title,
            rawBody: event.rawBody,
            structuredAmount: event.structuredAmount,
            structuredCurrency: event.structuredCurrency,
            structuredMerchant: event.structuredMerchant,
            structuredCardName: event.structuredCardName,
            receivedAt: event.receivedAt
        )
        return try await processRawEvent(event, payload: payload, defaultCurrency: AppPreferences.defaultCurrencyCode, forceBypassPreFilter: true)
    }

    func updateTransactionAndSaveAlias(
        transactionID: UUID,
        cleanMerchant: String,
        categoryName: String?,
        saveAlias: Bool
    ) throws {
        guard let tx = try fetchTransaction(id: transactionID) else { return }
        let trimmedMerchant = cleanMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedMerchant.isEmpty {
            tx.cleanMerchant = trimmedMerchant
        }

        let resolvedCategory = try fetchCategory(named: categoryName)
        if let resolvedCategory {
            tx.category = resolvedCategory
        }

        tx.verificationState = .userConfirmed
        tx.isCategoryAISuggested = false
        tx.updatedAt = Date()

        // Close any open review items on this transaction.
        if let items = tx.reviewItems {
            for item in items where item.status == .open {
                item.status = .resolved
                item.resolvedAt = Date()
            }
        }

        if let existingLinked = tx.merchantAlias {
            existingLinked.isAISuggested = false
        }

        let senderNorm = MerchantNormalizer.normalizedPattern(for: tx.sourceEvents?.first?.sourceAppOrSender ?? "")
        if saveAlias && !tx.rawMerchant.isEmpty && !trimmedMerchant.isEmpty {
            let pattern = MerchantNormalizer.normalizedPattern(for: tx.rawMerchant)
            let isSenderFallback = !senderNorm.isEmpty && pattern == senderNorm
            if !pattern.isEmpty && !isSenderFallback {
                let aliasDescriptor = FetchDescriptor<MerchantAlias>(
                    predicate: #Predicate { $0.normalizedPattern == pattern }
                )
                if let existing = try modelContext.fetch(aliasDescriptor).first {
                    existing.displayName = trimmedMerchant
                    existing.defaultCategory = resolvedCategory ?? existing.defaultCategory
                    existing.createdByUser = true
                    existing.isAISuggested = false
                    existing.matchCount += 1
                    existing.lastUsedAt = Date()
                    tx.merchantAlias = existing
                } else {
                    let alias = MerchantAlias(
                        normalizedPattern: pattern,
                        displayName: trimmedMerchant,
                        defaultCategory: resolvedCategory,
                        createdByUser: true,
                        isAISuggested: false
                    )
                    modelContext.insert(alias)
                    tx.merchantAlias = alias
                }
            }
        }

        try modelContext.save()
    }

    // MARK: - Internal Processing

    /// Runs on-device Apple Intelligence categorization and confidence double-checks
    /// exclusively when the app is opened in the foreground, for captures saved quickly
    /// in the background while avoiding Shortcuts/App Intent timeouts.
    func enrichPendingTransactionsWithAI(limit: Int = 10) async -> Int {
        guard AppPreferences.isAIFeaturesEnabled, FoundationModelCategorizer.isAvailable else {
            return 0
        }

        let checkedIDs = AppPreferences.aiCheckedTransactionIDs()
        var descriptor = FetchDescriptor<Transaction>(
            sortBy: [SortDescriptor(\Transaction.occurredAt, order: .reverse)]
        )
        descriptor.fetchLimit = 100
        guard let allTransactions = try? modelContext.fetch(descriptor) else { return 0 }

        var processedCount = 0
        for tx in allTransactions where processedCount < limit {
            guard tx.verificationState != .mergedArchive && tx.verificationState != .discarded else { continue }
            guard !checkedIDs.contains(tx.id.uuidString) else { continue }

            let primaryEvent = tx.sourceEvents?.first
            let rawText = primaryEvent?.rawBody ?? tx.rawMerchant
            let isStructuredWallet = (primaryEvent?.sourceType == .wallet && primaryEvent?.structuredAmount != nil)
            let needsCategoryCheck = (tx.category?.name == "Other")
                && tx.merchantAlias == nil
                && (tx.direction == .purchase || tx.direction == .refund)
            let needsConfidenceCheck = !isStructuredWallet && tx.amount > 0 && tx.verificationState != .userConfirmed

            guard needsCategoryCheck || needsConfidenceCheck else {
                AppPreferences.markTransactionAIChecked(tx.id)
                continue
            }

            if needsCategoryCheck,
               let aiGuess = await FoundationModelCategorizer.suggest(
                   rawMerchant: tx.rawMerchant.isEmpty ? tx.cleanMerchant : tx.rawMerchant,
                   amount: tx.amount,
                   currencyCode: tx.currencyCode,
                   contextSnippet: rawText,
                   sourceApp: primaryEvent?.sourceAppOrSender,
                   cardHint: tx.cardHint,
                   rawTitle: primaryEvent?.title,
                   occurredAt: tx.occurredAt,
                   availableCategories: (try? fetchAllCategoryNames()) ?? [],
                   knownExamples: (try? fetchUserAliasExamples()) ?? [],
                   similarHistory: (try? fetchSimilarHistoryHints(for: tx.rawMerchant, excludingID: tx.id)) ?? []
               ) {
                tx.cleanMerchant = aiGuess.cleanMerchant
                if let resolvedCat = try? fetchCategory(named: aiGuess.categoryName) {
                    tx.category = resolvedCat
                }
                tx.isCategoryAISuggested = true
                let senderNorm = MerchantNormalizer.normalizedPattern(for: primaryEvent?.sourceAppOrSender ?? "")
                let pattern = MerchantNormalizer.normalizedPattern(for: tx.rawMerchant)
                if !pattern.isEmpty && pattern != senderNorm {
                    let cachedAlias = MerchantAlias(
                        normalizedPattern: pattern,
                        displayName: aiGuess.cleanMerchant,
                        defaultCategory: tx.category,
                        createdByUser: false,
                        isAISuggested: true
                    )
                    modelContext.insert(cachedAlias)
                    tx.merchantAlias = cachedAlias
                }
                if (tx.reviewItems ?? []).filter({ $0.status == .open }).isEmpty {
                    tx.verificationState = .needsReview
                    let review = ReviewItem(
                        reason: .aiCategoryCheck,
                        detailMessage: "Category set by Apple Intelligence.",
                        transaction: tx
                    )
                    modelContext.insert(review)
                }
            }

            if needsConfidenceCheck {
                let stats = (try? fetchMerchantHistoryStats(for: tx.cleanMerchant, excludingID: tx.id, currency: tx.currencyCode))
                if let aiCheck = await FoundationModelConfidenceChecker.verify(
                    cleanedText: rawText,
                    amount: tx.amount,
                    currencyCode: tx.currencyCode,
                    merchant: tx.cleanMerchant,
                    rawMerchant: tx.rawMerchant,
                    direction: tx.direction,
                    isPending: tx.isPending,
                    sourceApp: primaryEvent?.sourceAppOrSender,
                    cardHint: tx.cardHint,
                    rawTitle: primaryEvent?.title,
                    categoryName: tx.category?.name,
                    seenMerchantBefore: tx.merchantAlias != nil || (stats?.count ?? 0) > 0,
                    seenCount: stats?.count ?? 0,
                    typicalAmountHint: stats?.hint
                ) {
                    AIDiagnosticLog.record(
                        "Cross-check (\(Int(aiCheck.score * 100))%): \"\(tx.cleanMerchant)\" — \(aiCheck.reason)",
                        didUse: true
                    )
                    if aiCheck.score < tx.confidenceScore {
                        tx.confidenceScore = aiCheck.score
                        if tx.confidenceScore < 0.80 {
                            tx.verificationState = .needsReview
                            if (tx.reviewItems ?? []).filter({ $0.status == .open }).isEmpty {
                                let review = ReviewItem(
                                    reason: .lowConfidence,
                                    detailMessage: "Confidence: \(Int(aiCheck.score * 100))% · \(aiCheck.reason)",
                                    transaction: tx
                                )
                                modelContext.insert(review)
                            }
                        }
                    }
                }
            }

            tx.updatedAt = Date()
            AppPreferences.markTransactionAIChecked(tx.id)
            processedCount += 1
        }

        if processedCount > 0 {
            try? modelContext.save()
        }
        return processedCount
    }

    private func processRawEvent(
        _ rawEvent: RawCaptureEvent,
        payload: CapturePayload,
        defaultCurrency: String,
        forceBypassPreFilter: Bool = false,
        skipAutoMerge: Bool = false,
        allowOnDeviceAI: Bool = false
    ) async throws -> IngestionResult {
        let cleanedText = BoilerplateStripper.clean(payload.combinedText)

        // [3] Pre-Filter gate: route clear non-transactions (empty text, OTP/verification codes,
        // bare 5–8 digit codes, account reminders, promos, no financial signal) straight to
        // Filtered Out. Keep redacted lock-screen previews in Review so Capture Health can warn.
        var forcedReviewReason: ReviewReason?
        var forcedReviewDetail: String?
        if !forceBypassPreFilter {
            switch PreFilter.evaluate(cleanedText: cleanedText, payload: payload, defaultCurrency: defaultCurrency) {
            case .pass:
                break
            case .reject(let reason):
                rawEvent.processingStatus = .filteredOut
                rawEvent.filterReason = reason
                rawEvent.parserVersion = "prefilter-v1.1"
                try modelContext.save()
                return IngestionResult(
                    rawEventID: rawEvent.id,
                    transactionID: nil,
                    outcome: .filteredOut,
                    message: "Filtered out (\(reason))."
                )
            case .redactedPreview(let reason):
                rawEvent.filterReason = reason
                forcedReviewReason = .lowConfidence
                forcedReviewDetail = reason
            }
        }

        // [4] Structured extraction (regex today; FoundationModels plugs in cleanly later).
        let candidate = await extractor.extract(from: cleanedText, payload: payload, defaultCurrency: defaultCurrency)
        rawEvent.parserVersion = candidate.parserVersion

        if candidate.direction == .nonTransaction {
            if !forceBypassPreFilter {
                rawEvent.processingStatus = .filteredOut
                rawEvent.filterReason = rawEvent.filterReason ?? "non_transaction"
                try modelContext.save()
                return IngestionResult(
                    rawEventID: rawEvent.id,
                    transactionID: nil,
                    outcome: .filteredOut,
                    message: "Filtered out (non_transaction)."
                )
            }
            rawEvent.filterReason = rawEvent.filterReason ?? "non_transaction"
            forcedReviewReason = forcedReviewReason ?? .lowConfidence
            forcedReviewDetail = forcedReviewDetail ?? candidate.reasoning
        }

        // [5] Merchant normalization & local alias lookup.
        // Never match a MerchantAlias against a bank/app sender fallback so one bad rule
        // can never hijack unrelated notifications whose regex missed the merchant.
        let rawMerchant = candidate.rawMerchant?.trimmingCharacters(in: .whitespacesAndNewlines) ?? payload.sourceAppOrSender
        let pattern = MerchantNormalizer.normalizedPattern(for: rawMerchant)
        let senderNorm = MerchantNormalizer.normalizedPattern(for: payload.sourceAppOrSender)
        let isSenderFallback = candidate.rawMerchant == nil || pattern.isEmpty || (!senderNorm.isEmpty && pattern == senderNorm)
        let matchedAlias: MerchantAlias? = isSenderFallback ? nil : (try fetchAlias(pattern: pattern))

        var cleanMerchant: String
        var resolvedCategory: Category?
        var resolvedAlias: MerchantAlias? = matchedAlias
        var isCategoryAISuggested = false

        if let matchedAlias {
            cleanMerchant = matchedAlias.displayName
            if let existingCategory = matchedAlias.defaultCategory {
                resolvedCategory = existingCategory
            } else {
                resolvedCategory = try fetchCategory(named: candidate.suggestedCategoryName)
            }
            // Keep flagging cached AI aliases until the user confirms once.
            isCategoryAISuggested = matchedAlias.isAISuggested && !matchedAlias.createdByUser
            matchedAlias.matchCount += 1
            matchedAlias.lastUsedAt = Date()
        } else {
            let catalogMatch = MerchantCategorizer.match(for: rawMerchant)
            cleanMerchant = catalogMatch.canonicalName ?? MerchantNormalizer.cleanDisplayName(for: rawMerchant)
            let initialCategoryName = catalogMatch.category != "Other" ? catalogMatch.category : (candidate.suggestedCategoryName ?? "Other")

            if allowOnDeviceAI,
               AppPreferences.isAIFeaturesEnabled,
               initialCategoryName == "Other",
               (candidate.direction == .purchase || candidate.direction == .refund) {
                if let aiGuess = await FoundationModelCategorizer.suggest(
                    rawMerchant: rawMerchant,
                    amount: candidate.amount,
                    currencyCode: candidate.currencyCode ?? defaultCurrency,
                    contextSnippet: cleanedText,
                    sourceApp: payload.sourceAppOrSender,
                    cardHint: candidate.cardHint,
                    rawTitle: payload.title,
                    occurredAt: payload.receivedAt,
                    availableCategories: (try? fetchAllCategoryNames()) ?? [],
                    knownExamples: (try? fetchUserAliasExamples()) ?? [],
                    similarHistory: (try? fetchSimilarHistoryHints(for: rawMerchant, excludingID: nil)) ?? []
                ) {
                    cleanMerchant = aiGuess.cleanMerchant
                    resolvedCategory = try fetchCategory(named: aiGuess.categoryName)
                    isCategoryAISuggested = true

                    // Cache non-user AI alias so repeat visits don't re-invoke the model.
                    if !pattern.isEmpty && !isSenderFallback {
                        let cachedAlias = MerchantAlias(
                            normalizedPattern: pattern,
                            displayName: aiGuess.cleanMerchant,
                            defaultCategory: resolvedCategory,
                            createdByUser: false,
                            isAISuggested: true
                        )
                        modelContext.insert(cachedAlias)
                        resolvedAlias = cachedAlias
                    }
                } else {
                    resolvedCategory = try fetchCategory(named: initialCategoryName)
                }
            } else {
                let matchedBy = catalogMatch.matchedPattern ?? initialCategoryName
                AIDiagnosticLog.record("No AI needed: \"\(rawMerchant)\" → \(initialCategoryName) (\"\(matchedBy)\")", didUse: false)
                resolvedCategory = try fetchCategory(named: initialCategoryName)
            }
        }

        // [6] Loose CardAccount linking by last4 or Wallet pass name.
        let cardAccount = try findOrCreateCardAccount(
            last4: candidate.last4,
            walletPassName: payload.structuredCardName,
            fallbackIssuer: payload.sourceAppOrSender
        )

        let amount = candidate.amount ?? Decimal.zero
        let currency = (candidate.currencyCode ?? defaultCurrency).uppercased()

        // [7] Deduplication against recent non-archived transactions.
        let dedupDecision: DedupDecision
        if !skipAutoMerge && forcedReviewReason == nil && amount > 0 {
            let existingSnapshots = try fetchRecentTransactionSnapshots(around: payload.receivedAt)
            let incomingSnapshot = IncomingTransactionSnapshot(
                amount: amount,
                currencyCode: currency,
                direction: candidate.direction,
                occurredAt: payload.receivedAt,
                rawMerchant: rawMerchant,
                cleanMerchant: cleanMerchant,
                isPending: candidate.isPending,
                cardLast4: candidate.last4 ?? cardAccount?.last4,
                cardAccountID: cardAccount?.id,
                categoryName: resolvedCategory?.name,
                sourceType: payload.sourceType
            )
            dedupDecision = DeduplicationEngine.evaluate(incoming: incomingSnapshot, against: existingSnapshots)
        } else {
            dedupDecision = .distinct
        }

        if case .autoMerge(let targetID, let score, let reason) = dedupDecision,
           let targetTx = try fetchTransaction(id: targetID) {
            rawEvent.linkedTransaction = targetTx
            rawEvent.processingStatus = .merged

            if targetTx.verificationState != .userConfirmed {
                if targetTx.isPending && !candidate.isPending {
                    targetTx.isPending = false
                }
                if targetTx.cardAccount == nil, let cardAccount {
                    targetTx.cardAccount = cardAccount
                }
                if payload.sourceType.mergePriority > targetTx.highestSourcePriority {
                    targetTx.highestSourcePriority = payload.sourceType.mergePriority
                    if matchedAlias == nil && !cleanMerchant.isEmpty {
                        targetTx.cleanMerchant = cleanMerchant
                    }
                }
            }
            targetTx.updatedAt = Date()
            try modelContext.save()

            return IngestionResult(
                rawEventID: rawEvent.id,
                transactionID: targetTx.id,
                outcome: .autoMerged,
                message: "Merged into \(targetTx.cleanMerchant) (\(Int(score))% match: \(reason))."
            )
        }

        // [8] Create canonical Transaction & route confidence.
        var reviewReason = forcedReviewReason ?? candidate.reviewReason
        var candidateDuplicateID: UUID?
        var duplicateScore: Double?
        var detailMessage = forcedReviewDetail ?? candidate.reasoning

        if case .possibleDuplicate(let targetID, let score, let specialReason, let detail) = dedupDecision {
            reviewReason = specialReason
            candidateDuplicateID = targetID
            duplicateScore = score
            detailMessage = detail
        }

        if skipAutoMerge && reviewReason == nil {
            reviewReason = .lowConfidence
        }

        // Optional on-device Apple Intelligence confidence double-check:
        // compare both scores and keep the lower one for conservative routing.
        var finalConfidence = candidate.confidenceScore
        if forcedReviewReason != nil {
            finalConfidence = min(finalConfidence, 0.45)
        }
        let isStructuredWallet = (payload.sourceType == .wallet && payload.structuredAmount != nil)
        if allowOnDeviceAI,
           AppPreferences.isAIFeaturesEnabled,
           !isStructuredWallet,
           candidate.amount != nil {
            let stats = (try? fetchMerchantHistoryStats(for: cleanMerchant, excludingID: nil, currency: currency))
            if let aiCheck = await FoundationModelConfidenceChecker.verify(
                cleanedText: cleanedText,
                amount: amount,
                currencyCode: currency,
                merchant: cleanMerchant,
                rawMerchant: rawMerchant,
                direction: candidate.direction,
                isPending: candidate.isPending,
                sourceApp: payload.sourceAppOrSender,
                cardHint: candidate.cardHint ?? payload.structuredCardName,
                rawTitle: payload.title,
                categoryName: resolvedCategory?.name,
                seenMerchantBefore: resolvedAlias != nil || (stats?.count ?? 0) > 0,
                seenCount: stats?.count ?? 0,
                typicalAmountHint: stats?.hint
            ) {
                AIDiagnosticLog.record(
                    "Cross-check (\(Int(aiCheck.score * 100))%): \"\(cleanMerchant)\" — \(aiCheck.reason)",
                    didUse: true
                )
                if aiCheck.score < finalConfidence {
                    finalConfidence = aiCheck.score
                    if finalConfidence < 0.80 && reviewReason == nil {
                        reviewReason = .lowConfidence
                        detailMessage = "Confidence: \(Int(aiCheck.score * 100))% · \(aiCheck.reason)"
                    }
                }
            }
        }

        // Flag AI-assigned categories for user review (without masking higher-priority reasons).
        if isCategoryAISuggested && reviewReason == nil {
            reviewReason = .aiCategoryCheck
            detailMessage = "Category set by Apple Intelligence."
        }

        let isAutoVerified = (reviewReason == nil)
            && candidate.amount != nil
            && finalConfidence >= 0.80
            && candidate.direction != .declined
            && candidate.direction != .nonTransaction

        let verificationState: VerificationState = isAutoVerified ? .autoVerified : .needsReview

        let transaction = Transaction(
            amount: amount,
            currencyCode: currency,
            direction: candidate.direction,
            occurredAt: payload.receivedAt,
            rawMerchant: rawMerchant,
            cleanMerchant: cleanMerchant,
            isPending: candidate.isPending,
            verificationState: verificationState,
            confidenceScore: finalConfidence,
            cardHint: candidate.cardHint,
            highestSourcePriority: payload.sourceType.mergePriority,
            hasVerifiedDate: payload.hasVerifiedDate,
            isCategoryAISuggested: isCategoryAISuggested,
            cardAccount: cardAccount,
            category: resolvedCategory,
            merchantAlias: resolvedAlias
        )
        modelContext.insert(transaction)

        rawEvent.linkedTransaction = transaction
        rawEvent.processingStatus = isAutoVerified ? .parsed : .needsReview

        if !isAutoVerified && (transaction.reviewItems ?? []).filter({ $0.status == .open }).isEmpty {
            let reviewItem = ReviewItem(
                reason: reviewReason ?? .lowConfidence,
                detailMessage: detailMessage,
                candidateDuplicateID: candidateDuplicateID,
                duplicateScore: duplicateScore,
                transaction: transaction
            )
            modelContext.insert(reviewItem)
        }

        // [9] Snapshot exchange rate ONCE on the transaction date (or today's fallback).
        if amount > 0 && currency != defaultCurrency.uppercased() {
            if let snapshot = await ExchangeRateService.shared.convert(
                amount: amount,
                from: currency,
                to: defaultCurrency,
                occurredAt: payload.receivedAt,
                hasVerifiedDate: payload.hasVerifiedDate
            ) {
                transaction.convertedAmount = snapshot.convertedAmount
                transaction.convertedCurrencyCode = snapshot.convertedCurrencyCode
                transaction.exchangeRateUsed = snapshot.ratePerUnit
                transaction.exchangeRateDate = snapshot.rateDate
                transaction.usedCurrentDayRateFallback = snapshot.usedFallback
            }
        }

        try modelContext.save()

        return IngestionResult(
            rawEventID: rawEvent.id,
            transactionID: transaction.id,
            outcome: isAutoVerified ? .autoVerified : .needsReview,
            message: isAutoVerified
                ? "Captured \(cleanMerchant) (\(currency) \(amount))."
                : "Queued for review: \(cleanMerchant)."
        )
    }

    // MARK: - Helpers

    private func fetchRecentTransactionSnapshots(around date: Date) throws -> [ExistingTransactionSnapshot] {
        guard let lowerBound = Calendar.current.date(byAdding: .day, value: -7, to: date),
              let upperBound = Calendar.current.date(byAdding: .day, value: 7, to: date) else {
            return []
        }
        let archivedRaw = VerificationState.mergedArchive.rawValue
        let discardedRaw = VerificationState.discarded.rawValue

        let descriptor = FetchDescriptor<Transaction>(
            predicate: #Predicate {
                $0.occurredAt >= lowerBound
                && $0.occurredAt <= upperBound
                && $0.verificationStateRaw != archivedRaw
                && $0.verificationStateRaw != discardedRaw
            }
        )
        let matches = try modelContext.fetch(descriptor)
        return matches.map { tx in
            let sources = Set((tx.sourceEvents ?? []).map(\.sourceType))
            return ExistingTransactionSnapshot(
                id: tx.id,
                amount: tx.amount,
                currencyCode: tx.currencyCode,
                direction: tx.direction,
                occurredAt: tx.occurredAt,
                rawMerchant: tx.rawMerchant,
                cleanMerchant: tx.cleanMerchant,
                isPending: tx.isPending,
                cardLast4: tx.cardAccount?.last4,
                cardAccountID: tx.cardAccount?.id,
                categoryName: tx.category?.name,
                sourceTypes: sources
            )
        }
    }

    private func findOrCreateCardAccount(last4: String?, walletPassName: String?, fallbackIssuer: String) throws -> CardAccount? {
        guard AppPreferences.isCardTrackingEnabled else {
            return nil
        }
        if last4 == nil && (walletPassName?.isEmpty ?? true) {
            return nil
        }

        let all = try modelContext.fetch(FetchDescriptor<CardAccount>())
        if let last4, let match = all.first(where: { $0.last4 == last4 }) {
            if match.walletPassName == nil, let walletPassName, !walletPassName.isEmpty {
                match.walletPassName = walletPassName
            }
            return match
        }
        if let walletPassName, !walletPassName.isEmpty,
           let match = all.first(where: { $0.walletPassName?.caseInsensitiveCompare(walletPassName) == .orderedSame }) {
            if match.last4 == nil, let last4 {
                match.last4 = last4
            }
            return match
        }

        let displayName: String
        if let walletPassName, !walletPassName.isEmpty {
            displayName = walletPassName
        } else if let last4 {
            let trimmedIssuer = fallbackIssuer.trimmingCharacters(in: .whitespacesAndNewlines)
            displayName = trimmedIssuer.isEmpty ? "Card ••\(last4)" : "\(trimmedIssuer) ••\(last4)"
        } else {
            displayName = fallbackIssuer
        }

        let created = CardAccount(
            displayName: displayName,
            issuerName: fallbackIssuer.isEmpty ? nil : fallbackIssuer,
            last4: last4,
            walletPassName: walletPassName
        )
        modelContext.insert(created)
        return created
    }

    private func fetchAlias(pattern: String) throws -> MerchantAlias? {
        guard !pattern.isEmpty else { return nil }
        let descriptor = FetchDescriptor<MerchantAlias>(
            predicate: #Predicate { $0.normalizedPattern == pattern }
        )
        return try modelContext.fetch(descriptor).first
    }

    private func fetchAllCategoryNames() throws -> [String] {
        let cats = try modelContext.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))
        return cats.map(\.name)
    }

    private func fetchSimilarHistoryHints(for rawMerchant: String, excludingID: UUID?) throws -> [String] {
        let tokens = rawMerchant
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 4 }
        guard !tokens.isEmpty else { return [] }

        var desc = FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        desc.fetchLimit = 80
        let recent = try modelContext.fetch(desc)
        var hints: [String] = []

        for tx in recent {
            if let excludingID, tx.id == excludingID { continue }
            guard let cat = tx.category?.name, cat != "Other" else { continue }
            let hay = "\(tx.cleanMerchant) \(tx.rawMerchant)".lowercased()
            if tokens.contains(where: { hay.contains($0) }) {
                hints.append("\(tx.cleanMerchant) (\(tx.currencyCode) \(tx.amount)) → \(cat)")
                if hints.count >= 5 { break }
            }
        }
        return hints
    }

    private func fetchMerchantHistoryStats(
        for merchant: String,
        excludingID: UUID?,
        currency: String
    ) throws -> (count: Int, hint: String?) {
        let target = merchant.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard target.count >= 2 else { return (0, nil) }

        var desc = FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        desc.fetchLimit = 120
        let recent = try modelContext.fetch(desc)
        var matchingAmounts: [Decimal] = []

        for tx in recent {
            if let excludingID, tx.id == excludingID { continue }
            guard tx.verificationState != .mergedArchive && tx.verificationState != .discarded else { continue }
            if tx.cleanMerchant.lowercased() == target && tx.amount > 0 {
                if let normalized = tx.amountInCurrency(currency) {
                    matchingAmounts.append(normalized)
                }
            }
        }

        guard !matchingAmounts.isEmpty else { return (0, nil) }
        let minAmt = matchingAmounts.min() ?? .zero
        let maxAmt = matchingAmounts.max() ?? .zero
        let minText = BudgetCalculations.compactCurrency(minAmt, code: currency)
        let maxText = BudgetCalculations.compactCurrency(maxAmt, code: currency)
        let hint = minAmt == maxAmt ? "typically \(minText)" : "typically \(minText)–\(maxText)"
        return (matchingAmounts.count, hint)
    }

    private func fetchUserAliasExamples() throws -> [String] {
        var desc = FetchDescriptor<MerchantAlias>(
            predicate: #Predicate { $0.createdByUser == true },
            sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)]
        )
        desc.fetchLimit = 12
        let aliases = try modelContext.fetch(desc)
        return aliases.compactMap { alias in
            guard let cat = alias.defaultCategory?.name, !alias.displayName.isEmpty else { return nil }
            return "\(alias.displayName) → \(cat)"
        }
    }

    private func fetchCategory(named name: String?) throws -> Category? {
        guard let name, !name.isEmpty else { return nil }
        let descriptor = FetchDescriptor<Category>(
            predicate: #Predicate { $0.name == name }
        )
        if let exact = try modelContext.fetch(descriptor).first {
            return exact
        }
        let fallback = FetchDescriptor<Category>(predicate: #Predicate { $0.name == "Other" })
        return try modelContext.fetch(fallback).first
    }

    private func fetchTransaction(id: UUID) throws -> Transaction? {
        let descriptor = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == id })
        return try modelContext.fetch(descriptor).first
    }

    private func fetchReviewItem(id: UUID) throws -> ReviewItem? {
        let descriptor = FetchDescriptor<ReviewItem>(predicate: #Predicate { $0.id == id })
        return try modelContext.fetch(descriptor).first
    }

    static func makeIdempotencyKey(for payload: CapturePayload) -> String {
        let normalizedBody = payload.combinedText
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        let minuteBucket = Int(payload.receivedAt.timeIntervalSince1970 / 60.0)
        let amountToken = payload.structuredAmount.map { "\($0)" } ?? ""
        let rawKey = "\(payload.sourceType.rawValue)|\(payload.sourceAppOrSender.lowercased())|\(amountToken)|\(normalizedBody)|\(minuteBucket)"
        let digest = SHA256.hash(data: Data(rawKey.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
