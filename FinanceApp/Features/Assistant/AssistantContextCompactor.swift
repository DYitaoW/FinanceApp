import Foundation

/// Compacts long Assistant conversations for Apple's small on-device context window:
/// - Drops low-value filler turns (`"ok"`, `"thanks"`, `"hi"`, dismissed drafts).
/// - Extracts and pins key entities (categories, merchants, timeframes, saved drafts, `$` amounts)
///   into a tiny `Thread Memory` block so critical facts survive even after older turns are pruned.
/// - Scores older turns by relevance to the current prompt so follow-ups pull back the right context.
/// - Condenses assistant replies + embedded result cards into short factual summaries.
nonisolated enum AssistantContextCompactor {

    struct CompactedContext: Sendable {
        let memoryBlock: String
        let historyBlock: String
        let updatedSummary: String
        let keptTurnCount: Int
        let droppedTurnCount: Int

        var formattedForInstructions: String {
            var sections: [String] = []
            if !memoryBlock.isEmpty {
                sections.append("Thread memory (key facts from earlier):\n\(memoryBlock)")
            }
            if !historyBlock.isEmpty {
                sections.append("Relevant recent chat:\n\(historyBlock)")
            }
            return sections.joined(separator: "\n\n")
        }
    }

    private static let fillerPhrases: Set<String> = [
        "ok", "okay", "k", "thanks", "thank you", "thx", "ty", "cool", "nice",
        "great", "awesome", "got it", "sounds good", "perfect", "hi", "hello",
        "hey", "yo", "bye", "goodbye", "yes", "yep", "yeah", "no", "nope", "sure"
    ]

    private static let stopWords: Set<String> = [
        "the", "and", "for", "with", "that", "this", "what", "how", "much", "did",
        "can", "you", "are", "was", "were", "have", "has", "had", "about", "from",
        "into", "your", "mine", "show", "tell", "give", "find", "check", "please",
        "spend", "spent", "spending", "money", "last", "this", "month", "year", "week",
        "today", "yesterday", "all", "more", "some", "any"
    ]

    private static let timeframePhrases: [String] = [
        "last month", "this month", "last year", "this year", "ytd",
        "this week", "last week", "yesterday", "today"
    ]

    // MARK: - Public Builder

    static func buildBudgetedContext(
        history: [AssistantChatMessage],
        existingSummary: String?,
        currentPrompt: String,
        budgetTokens: Int,
        knownCategories: [String],
        knownMerchants: [String]
    ) async -> CompactedContext {
        guard !history.isEmpty else {
            return CompactedContext(
                memoryBlock: existingSummary ?? "",
                historyBlock: "",
                updatedSummary: existingSummary ?? "",
                keptTurnCount: 0,
                droppedTurnCount: 0
            )
        }

        // 1. Filter out pure chitchat filler (except the very last turn if it helps continuity).
        let filtered: [(index: Int, message: AssistantChatMessage)] = history.enumerated().compactMap { idx, msg in
            let isLast = (idx == history.count - 1)
            if !isLast && isLowValueTurn(msg) {
                return nil
            }
            return (idx, msg)
        }
        let droppedAsFiller = history.count - filtered.count

        // 2. Build ultra-dense pinned thread memory across the whole thread.
        let memoryBlock = extractPinnedMemory(
            from: history,
            existingSummary: existingSummary,
            knownCategories: knownCategories,
            knownMerchants: knownMerchants
        )

        guard budgetTokens > 80 else {
            return CompactedContext(
                memoryBlock: "",
                historyBlock: "",
                updatedSummary: memoryBlock,
                keptTurnCount: 0,
                droppedTurnCount: history.count
            )
        }

        // Reserve up to 36% of history budget for pinned thread memory.
        var remainingTokens = budgetTokens
        var finalMemory = ""
        if !memoryBlock.isEmpty {
            let memTokens = await AIModelRuntime.exactTokenCount(for: memoryBlock) + 8
            if memTokens <= max(80, Int(Double(budgetTokens) * 0.36)) {
                finalMemory = memoryBlock
                remainingTokens -= memTokens
            }
        }

        // 3. Always prioritize the 6 most recent non-filler messages (last 3 full exchanges),
        // then rank earlier turns by relevance.
        let queryTokens = significantTokens(from: currentPrompt)
        let recentCount = min(6, filtered.count)
        let recentSlice = Array(filtered.suffix(recentCount))
        let olderSlice = Array(filtered.dropLast(recentCount))

        let scoredOlder = olderSlice.map { entry -> (index: Int, line: String, score: Double) in
            let compacted = compactLine(for: entry.message, maxChars: 200)
            let score = relevanceScore(
                for: entry.message,
                queryTokens: queryTokens,
                recencyIndex: entry.index,
                totalCount: history.count,
                knownCategories: knownCategories,
                knownMerchants: knownMerchants
            )
            return (entry.index, compacted, score)
        }

        // Keep top-scoring relevant older turns (must clear threshold unless query is super short).
        let candidates = scoredOlder
            .filter { $0.score >= 0.45 }
            .sorted { $0.score > $1.score }

        var selected: [(index: Int, line: String)] = []
        var usedTokens = 0

        // Pack recent turns first.
        for entry in recentSlice.reversed() {
            let line = compactLine(for: entry.message, maxChars: 280)
            let cost = await AIModelRuntime.exactTokenCount(for: line) + 4
            if usedTokens + cost <= remainingTokens {
                selected.append((entry.index, line))
                usedTokens += cost
            }
        }

        // Fill leftover headroom with highest-relevance earlier turns.
        for candidate in candidates {
            let cost = await AIModelRuntime.exactTokenCount(for: candidate.line) + 4
            if usedTokens + cost > remainingTokens { continue }
            selected.append((candidate.index, candidate.line))
            usedTokens += cost
        }

        // Restore chronological order.
        selected.sort { $0.index < $1.index }
        let keptCount = selected.count
        let droppedCount = max(droppedAsFiller, history.count - keptCount)

        return CompactedContext(
            memoryBlock: finalMemory,
            historyBlock: selected.map(\.line).joined(separator: "\n"),
            updatedSummary: memoryBlock,
            keptTurnCount: keptCount,
            droppedTurnCount: droppedCount
        )
    }

    // MARK: - Helpers

    static func isLowValueTurn(_ msg: AssistantChatMessage) -> Bool {
        if !msg.cards.isEmpty {
            let allDismissed = msg.cards.allSatisfy { card in
                switch card {
                case .draftExpense(let d): d.isDismissed
                case .draftMerchantRule(let d): d.isDismissed
                case .draftSavingsContribution(let d): d.isDismissed
                case .draftBudgetUpdate(let d): d.isDismissed
                default: false
                }
            }
            return allDismissed
        }

        let cleaned = msg.text
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)

        if cleaned.isEmpty { return true }
        if fillerPhrases.contains(cleaned) { return true }
        if cleaned.count <= 3 && !cleaned.contains(where: \.isNumber) { return true }
        return false
    }

    /// Returns the full factual details of the most recent assistant result card
    /// so follow-up questions (`"why?"`, `"explain"`, `"details"`) can answer directly without repeating the same tool call.
    static func latestCardDetails(in history: [AssistantChatMessage]) -> String {
        for msg in history.reversed() where msg.role == .assistant && !msg.cards.isEmpty {
            let summaries = msg.cards.compactMap(compactCardSummary)
            if !summaries.isEmpty {
                return summaries.joined(separator: "\n")
            }
        }
        return ""
    }

    static func latestUserPrompt(in history: [AssistantChatMessage]) -> String? {
        history.reversed().first(where: { $0.role == .user && !isLowValueTurn($0) })?.text
    }

    static func compactLine(for msg: AssistantChatMessage, maxChars: Int) -> String {
        let speaker = msg.role == .user ? "U" : "A"
        var body = msg.text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip common conversational filler openings on older Assistant replies.
        if msg.role == .assistant {
            let prefixes = [
                "Sure! ", "Sure, ", "Of course! ", "Of course, ",
                "Here's what I found: ", "Here is what I found: ",
                "Based on your data, ", "According to your records, "
            ]
            for prefix in prefixes where body.hasPrefix(prefix) {
                body.removeFirst(prefix.count)
                break
            }
        }

        if body.count > maxChars {
            body = String(body.prefix(maxChars - 1)) + "…"
        }

        let cardTag = msg.cards.compactMap(compactCardSummary).joined(separator: "; ")
        if cardTag.isEmpty {
            return "\(speaker): \(body)"
        }
        return "\(speaker): \(body) [\(cardTag)]"
    }

    static func compactCardSummary(_ card: AssistantResultCard) -> String? {
        switch card {
        case .spendingSummary(let d):
            let avgText = d.dailyAverage.map { ", avg \(BudgetCalculations.compactCurrency($0, code: d.currencyCode))/day" } ?? ""
            return "\(d.title) \(d.periodLabel): net \(BudgetCalculations.compactCurrency(d.netSpent, code: d.currencyCode))\(avgText), \(d.transactionCount) transactions"
        case .comparison(let d):
            let pct = d.percentChange.map { String(format: " (%.0f%%)", abs($0)) } ?? ""
            return "\(d.title): \(d.currentLabel) \(BudgetCalculations.compactCurrency(d.currentAmount, code: d.currencyCode)) vs \(d.previousLabel) \(BudgetCalculations.compactCurrency(d.previousAmount, code: d.currencyCode))\(pct)"
        case .topMerchants(let d):
            let top = d.items.prefix(4).map { "\($0.name) \(BudgetCalculations.compactCurrency($0.total, code: d.currencyCode)) (\($0.visits)x)" }.joined(separator: ", ")
            return "\(d.title) \(d.periodLabel): \(top)"
        case .budgetStatus(let d):
            let rem = BudgetCalculations.compactCurrency(abs(d.remaining), code: d.currencyCode)
            return "\(d.title) \(d.periodLabel): \(BudgetCalculations.compactCurrency(d.spent, code: d.currencyCode))/\(BudgetCalculations.compactCurrency(d.limit, code: d.currencyCode)), bills \(BudgetCalculations.compactCurrency(d.upcomingBills, code: d.currencyCode)), \(rem) \(d.remaining < 0 ? "over" : "left")"
        case .savingsGoals(let items):
            let list = items.prefix(4).map { "\($0.name) \(BudgetCalculations.compactCurrency($0.current, code: $0.currencyCode))/\(BudgetCalculations.compactCurrency($0.target, code: $0.currencyCode))" }.joined(separator: ", ")
            return "Goals: \(list)"
        case .recurringBills(let d):
            let list = d.items.prefix(4).map { "\($0.name) \(BudgetCalculations.compactCurrency($0.amount, code: $0.currencyCode)) (\($0.nextDueLabel))" }.joined(separator: ", ")
            return "Bills ~\(BudgetCalculations.compactCurrency(d.monthlyEstimate, code: d.currencyCode))/mo: \(list)"
        case .transactionMatches(let d):
            let sample = d.items.prefix(3).map { "\($0.merchant) \(BudgetCalculations.compactCurrency($0.amount, code: $0.currencyCode)) (\($0.dateLabel))" }.joined(separator: ", ")
            return "\(d.totalCount) matches (\(BudgetCalculations.compactCurrency(d.totalMatched, code: d.currencyCode))): \(sample)"
        case .draftExpense(let d):
            if d.isDismissed { return nil }
            let state = d.isSaved ? "saved" : "pending"
            return "Draft(\(state)): \(d.merchant) \(BudgetCalculations.compactCurrency(d.amount, code: d.currencyCode)) (\(d.categoryName))"
        case .tripSummary(let d):
            return "Trip \(d.name) (\(d.dateRangeLabel)): \(BudgetCalculations.compactCurrency(d.spent, code: d.currencyCode))/\(BudgetCalculations.compactCurrency(d.budget, code: d.currencyCode)), \(d.transactionCount) txs"
        case .unusualCharges(let d):
            let details = d.items.prefix(4).map { item -> String in
                let amt = BudgetCalculations.compactCurrency(item.amount, code: item.currencyCode)
                let med = BudgetCalculations.compactCurrency(item.medianAmount, code: item.currencyCode)
                let ratio = item.medianAmount > 0 ? NSDecimalNumber(decimal: item.amount / item.medianAmount).doubleValue : 0
                return String(format: "%@ %@ on %@ (%@, %.1fx %@ median)", item.merchant, amt, item.dateLabel, item.categoryName, ratio, med)
            }.joined(separator: "; ")
            return "Unusual \(d.periodLabel) (flagged for being >=2x and $15+ above category median): \(details)"
        case .goalProjection(let d):
            return "\(d.goalName) at \(BudgetCalculations.compactCurrency(d.monthlyContribution, code: d.currencyCode))/mo reaches target in ~\(d.monthsToGoal) mo (\(d.projectedDateLabel))"
        case .draftMerchantRule(let d):
            if d.isDismissed { return nil }
            return "Rule(\(d.isSaved ? "saved" : "pending")): \(d.displayName) → \(d.categoryName)"
        case .draftSavingsContribution(let d):
            if d.isDismissed { return nil }
            return "GoalAdd(\(d.isSaved ? "saved" : "pending")): \(d.goalName) \(BudgetCalculations.compactCurrency(d.amount, code: d.currencyCode))"
        case .draftBudgetUpdate(let d):
            if d.isDismissed { return nil }
            return "BudgetEdit(\(d.isSaved ? "saved" : "pending")): \(d.categoryName) \(BudgetCalculations.compactCurrency(d.newLimit, code: d.currencyCode))"
        }
    }

    private static func extractPinnedMemory(
        from history: [AssistantChatMessage],
        existingSummary: String?,
        knownCategories: [String],
        knownMerchants: [String]
    ) -> String {
        let lowerAll = history.map { $0.text.lowercased() }.joined(separator: " ")

        let matchedCats = knownCategories
            .filter { !$0.isEmpty && lowerAll.contains($0.lowercased()) }
            .prefix(5)

        let matchedMerchants = knownMerchants
            .filter { $0.count >= 3 && lowerAll.contains($0.lowercased()) }
            .prefix(5)

        let matchedPeriods = timeframePhrases
            .filter { lowerAll.contains($0) }
            .prefix(3)

        var savedDrafts: [String] = []
        for msg in history {
            for card in msg.cards {
                if case .draftExpense(let d) = card, d.isSaved {
                    savedDrafts.append("\(d.merchant) \(BudgetCalculations.compactCurrency(d.amount, code: d.currencyCode))")
                }
            }
        }

        var parts: [String] = []
        if !matchedCats.isEmpty { parts.append("Categories: \(matchedCats.joined(separator: ", "))") }
        if !matchedMerchants.isEmpty { parts.append("Merchants: \(matchedMerchants.joined(separator: ", "))") }
        if !matchedPeriods.isEmpty { parts.append("Periods: \(matchedPeriods.joined(separator: ", "))") }
        if !savedDrafts.isEmpty { parts.append("Saved drafts: \(savedDrafts.suffix(3).joined(separator: ", "))") }

        let trimmedExisting = (existingSummary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedExisting.isEmpty {
            var block = String(trimmedExisting.prefix(420))
            // Ensure recently saved drafts are always pinned even if background Memory Keeper hasn't finished yet.
            let missingDrafts = savedDrafts.suffix(3).filter { !block.localizedCaseInsensitiveContains($0) }
            if !missingDrafts.isEmpty {
                let draftLine = "• Saved: \(missingDrafts.joined(separator: ", "))"
                if block.count + draftLine.count + 1 <= 460 {
                    block += "\n\(draftLine)"
                }
            }
            return block
        }

        return String(parts.joined(separator: " · ").prefix(260))
    }

    private static func relevanceScore(
        for msg: AssistantChatMessage,
        queryTokens: Set<String>,
        recencyIndex: Int,
        totalCount: Int,
        knownCategories: [String],
        knownMerchants: [String]
    ) -> Double {
        let recency = Double(recencyIndex + 1) / Double(max(1, totalCount))
        let msgTokens = significantTokens(from: msg.text)
        let overlap = queryTokens.intersection(msgTokens).count
        let overlapScore = queryTokens.isEmpty ? 0 : Double(overlap) / Double(queryTokens.count)

        let lower = msg.text.lowercased()
        let hasCategory = knownCategories.contains { lower.contains($0.lowercased()) }
        let hasMerchant = knownMerchants.contains { $0.count >= 3 && lower.contains($0.lowercased()) }
        let hasCard = !msg.cards.isEmpty
        let hasSavedDraft = msg.cards.contains {
            if case .draftExpense(let d) = $0 { return d.isSaved }
            return false
        }

        var score = recency * 0.45 + overlapScore * 1.2
        if hasCard { score += 0.25 }
        if hasCategory || hasMerchant { score += 0.20 }
        if hasSavedDraft { score += 0.35 }
        return score
    }

    private static func significantTokens(from text: String) -> Set<String> {
        let parts = text
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !stopWords.contains($0) }
        return Set(parts)
    }
}
