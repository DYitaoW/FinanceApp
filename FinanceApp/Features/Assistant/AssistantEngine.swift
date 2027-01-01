import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Result of a single Assistant turn: concise prose, verified SwiftUI cards,
/// contextual follow-up prompt chips, and updated compacted thread memory.
nonisolated struct AssistantTurnResult: Sendable {
    let reply: String
    let cards: [AssistantResultCard]
    let followUps: [String]
    let updatedSummary: String?
}

#if canImport(FoundationModels)
@Generable
struct AssistantStructuredReply {
    @Guide(description: "Concise, specific answer in 1 to 3 short sentences. Use exact numbers from tools. Never repeat earlier messages verbatim.")
    let summary: String

    @Guide(description: "Optional short natural follow-up question under 7 words, or nil if none.")
    let suggestedFollowUp: String?
}

@Generable
struct FollowUpResolution {
    @Guide(description: "Rewrite the user's new follow-up into a complete, standalone spending question combining prior intent with the new month/category/entity. Keep exact numbers and names.")
    let standaloneQuestion: String

    @Guide(description: "Primary tool needed: spendingSummary, budgetStatus, comparePeriods, topMerchants, savingsGoals, recurringBills, searchTransactions, tripSummary, unusualCharges, or explanation.")
    let primaryTool: String
}
#endif

/// Coordinates on-device `FoundationModels` turns with:
/// - **Dynamic tool routing** (passes only the 0–4 relevant tools per turn to cut ~800–1,300 tokens
///   and stop the small 3B model from reflexively repeating the same tool on follow-up `"why?"` questions).
/// - **Exact iOS 27 `tokenCount(for:)` budgeting** (including live tool schema token cost).
/// - **Rich follow-up card details** so `"why was it suspicious?"` answers directly with exact math.
/// - **One-shot deferred prewarming** so opening Assistant and popping the keyboard stays instantaneous.
@MainActor
final class AssistantEngine {
    static let suggestedPrompts: [String] = [
        "How's my budget this month?",
        "Any unusual charges?",
        "Top merchants this month",
        "Compare this month vs last",
        "Savings goal progress",
        "Spent $12 at Starbucks today"
    ]

    /// Holds a warm session handle only after the user sends their first question,
    /// releasing it automatically after 30 seconds of inactivity.
    #if canImport(FoundationModels)
    private var warmSession: LanguageModelSession?
    #endif
    private var idleReleaseTask: Task<Void, Never>?
    private let idleTimeoutSeconds: Int = 30

    private func keepWarmFor30Seconds() {
        #if canImport(FoundationModels)
        if warmSession == nil, AIModelRuntime.isAvailable {
            let session = LanguageModelSession(instructions: "You are Kandy, a private spending assistant.")
            session.prewarm()
            warmSession = session
        }
        #endif
        idleReleaseTask?.cancel()
        let timeout = idleTimeoutSeconds
        idleReleaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            self?.releaseSession()
        }
    }

    func releaseSession() {
        idleReleaseTask?.cancel()
        idleReleaseTask = nil
        #if canImport(FoundationModels)
        warmSession = nil
        #endif
    }

    func respond(
        to prompt: String,
        history: [AssistantChatMessage],
        existingSummary: String? = nil,
        snapshot: AssistantDataSnapshot
    ) async -> AssistantTurnResult {
        #if canImport(FoundationModels)
        guard AIModelRuntime.isAvailable else {
            return AssistantTurnResult(
                reply: "Apple Intelligence is currently unavailable on this device.",
                cards: [],
                followUps: [],
                updatedSummary: existingSummary
            )
        }

        let collector = AssistantCardCollector()
        let dateInfo = snapshot.dateContextLine()
        let rawLower = prompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isFollowUpWhy = Self.isFollowUpExplanation(rawLower)
        let latestCard = AssistantContextCompactor.latestCardDetails(in: history)
        let liveContext = snapshot.compactContextSummary()

        // Resolve elliptical follow-ups (e.g. "average spend in december" -> "what about in november")
        // so tool selection AND the reasoning session keep the prior question's exact metric/intent.
        let resolved = await Self.resolveEffectivePrompt(
            prompt: prompt,
            history: history,
            latestCard: latestCard,
            dateInfo: dateInfo
        )
        let effectivePrompt = resolved.prompt
        let lowerPrompt = effectivePrompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // Dynamically select only the relevant tools for this turn.
        let tools = Self.selectTools(
            for: lowerPrompt,
            preferredTool: resolved.preferredTool,
            isFollowUpWhy: isFollowUpWhy,
            hasLatestCard: !latestCard.isEmpty,
            snapshot: snapshot,
            collector: collector
        )

        let needsCategories = tools.isEmpty == false && (
            lowerPrompt.contains("spent") || lowerPrompt.contains("log") ||
            lowerPrompt.contains("rule") || lowerPrompt.contains("always") ||
            lowerPrompt.contains("budget") || lowerPrompt.contains("category") ||
            lowerPrompt.contains("refund") || lowerPrompt.contains("bought")
        )
        let categoryLine = needsCategories
            ? "Categories: \(snapshot.categories.map(\.name).joined(separator: ", ")).\n"
            : ""

        let followUpRule: String
        if isFollowUpWhy && !latestCard.isEmpty {
            followUpRule = "The user is asking a FOLLOW-UP explanation about the previous result below. Answer their 'why' directly in 1–2 plain, specific sentences using these exact figures (do NOT repeat the prior summary):\nPrevious result: \(latestCard)\n"
        } else if resolved.wasRewritten {
            followUpRule = "FOLLOW-UP CONTEXT: The user typed \"\(prompt)\", which resolves to \"\(effectivePrompt)\". Call tools specifically for the NEW period/topic requested. Do NOT default to the current month's Snapshot unless the user asked about this month.\n"
        } else {
            followUpRule = ""
        }

        let memoryBlock = AssistantMemoryStore.promptBlock()

        let baseInstructions = """
        You are Kandy, a friendly, warm, slightly playful dog-themed on-device spending helper. Currency: \(snapshot.homeCurrency).
        Date Info: \(dateInfo)
        \(memoryBlock)\(categoryLine)Current-month Snapshot (reference only — call tools for any other month/period):
        \(liveContext)
        \(followUpRule)Rules: Never invent dollar amounts or calculate dates/days yourself—use the exact numbers in Date Info, Snapshot, and tool outputs. Answer the exact metric and timeframe asked (e.g., if asked about November or average/day, report November's exact figure from the tool). For draft actions, tell the user to tap Save/Add/Update to confirm. Lead with a direct verdict when helpful. Reply in 1–3 concise, specific sentences; do not repeat earlier messages verbatim. Keep any dog pun very light (at most occasionally).
        """

        // Exact dynamic token budget including actual tool schema overhead.
        let totalBudget = AIModelRuntime.contextSize
        let baseTokens = await AIModelRuntime.exactTokenCount(for: baseInstructions)
        let promptTokens = await AIModelRuntime.exactTokenCount(for: effectivePrompt)
        let toolTokens: Int
        if tools.isEmpty {
            toolTokens = 0
        } else if let measured = try? await SystemLanguageModel.default.tokenCount(for: tools) {
            toolTokens = measured
        } else {
            toolTokens = tools.count * 130
        }
        let replyReserve = 360
        let historyBudget = max(0, totalBudget - baseTokens - promptTokens - toolTokens - replyReserve)

        let uniqueMerchants = Array(Set(snapshot.transactions.prefix(80).map(\.merchant)))
        let compacted = await AssistantContextCompactor.buildBudgetedContext(
            history: history,
            existingSummary: existingSummary,
            currentPrompt: effectivePrompt,
            budgetTokens: historyBudget,
            knownCategories: snapshot.categories.map(\.name),
            knownMerchants: uniqueMerchants
        )

        let contextBlock = compacted.formattedForInstructions
        let fullInstructions = contextBlock.isEmpty
            ? baseInstructions
            : "\(baseInstructions)\n\n\(contextBlock)"

        let session = LanguageModelSession(tools: tools, instructions: fullInstructions)
        defer { keepWarmFor30Seconds() }

        do {
            let replyText: String
            let modelFollowUp: String?
            if let structured = try? await session.respond(to: effectivePrompt, generating: AssistantStructuredReply.self) {
                replyText = structured.content.summary.trimmingCharacters(in: .whitespacesAndNewlines)
                modelFollowUp = structured.content.suggestedFollowUp?.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                let response = try await session.respond(to: effectivePrompt)
                replyText = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                modelFollowUp = nil
            }
            let cards = await collector.drain()
            let followUps = Self.buildFollowUps(for: cards, modelSuggestion: modelFollowUp, isFollowUpWhy: isFollowUpWhy)
            let finalReply = Self.verifiedBudgetReply(
                replyText.isEmpty ? "Here's what I found." : replyText,
                cards: cards
            )
            return AssistantTurnResult(
                reply: finalReply,
                cards: cards,
                followUps: followUps,
                updatedSummary: compacted.updatedSummary.isEmpty ? nil : compacted.updatedSummary
            )
        } catch {
            if AIModelRuntime.isContextExceededError(error) {
                let compactSession = LanguageModelSession(tools: tools, instructions: baseInstructions)
                if let retryResponse = try? await compactSession.respond(to: effectivePrompt) {
                    let cards = await collector.drain()
                    let trimmed = retryResponse.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    let followUps = Self.buildFollowUps(for: cards, modelSuggestion: nil, isFollowUpWhy: isFollowUpWhy)
                    let finalReply = Self.verifiedBudgetReply(
                        trimmed.isEmpty ? "Here's what I found." : trimmed,
                        cards: cards
                    )
                    return AssistantTurnResult(
                        reply: finalReply,
                        cards: cards,
                        followUps: followUps,
                        updatedSummary: compacted.updatedSummary.isEmpty ? nil : compacted.updatedSummary
                    )
                }
            }

            let cards = await collector.drain()
            let friendly: String
            if AIModelRuntime.isContextExceededError(error) {
                friendly = "That query was too large for the on-device window. Try a shorter question or start a new chat."
            } else if !cards.isEmpty {
                friendly = "Here's what I found."
            } else {
                friendly = "I couldn't process that right now. Try rephrasing or starting a new chat."
            }
            return AssistantTurnResult(
                reply: friendly,
                cards: cards,
                followUps: Self.buildFollowUps(for: cards, modelSuggestion: nil, isFollowUpWhy: isFollowUpWhy),
                updatedSummary: compacted.updatedSummary.isEmpty ? existingSummary : compacted.updatedSummary
            )
        }
        #else
        return AssistantTurnResult(
            reply: "Apple Intelligence is unavailable in this build.",
            cards: [],
            followUps: [],
            updatedSummary: existingSummary
        )
        #endif
    }

    /// Deterministic safeguard: when a verified budget/trip card shows the user is over budget,
    /// prevent the small on-device model from hallucinating a positive "remaining" / "left" amount.
    private static func verifiedBudgetReply(_ reply: String, cards: [AssistantResultCard]) -> String {
        let lower = reply.lowercased()
        let mentionsRemainingMoney = lower.contains("remaining")
            && !lower.contains("0.00 remaining")
            && !lower.contains("$0 remaining")
        let mentionsMoneyLeft = (lower.range(of: #"(?:[$€£¥]\s*[1-9][\d,.]*|\bleaving\s+[$€£¥]?\s*[1-9][\d,.]*)\s*(?:left|remaining)\b"#, options: .regularExpression) != nil)
            || lower.contains("leaving $")
        let claimsPositiveRemaining = mentionsRemainingMoney || mentionsMoneyLeft
        let omitsOver = !lower.contains("over budget") && !lower.contains("over your") && !lower.contains("exceeded")

        for card in cards {
            switch card {
            case .budgetStatus(let b) where b.limit > 0 && b.remaining < 0:
                if claimsPositiveRemaining || omitsOver {
                    let spent = formatCurrency(b.spent, code: b.currencyCode)
                    let limit = formatCurrency(b.limit, code: b.currencyCode)
                    let over = formatCurrency(-b.remaining, code: b.currencyCode)
                    let zero = formatCurrency(.zero, code: b.currencyCode)
                    let billsNote = b.upcomingBills > 0
                        ? " plus \(formatCurrency(b.upcomingBills, code: b.currencyCode)) in upcoming bills"
                        : ""
                    return "You're over your \(b.title.lowercased()) by \(over) in \(b.periodLabel) (\(spent) spent\(billsNote) of \(limit), \(zero) remaining)."
                }
            case .tripSummary(let t) where t.budget > 0 && t.remaining < 0:
                if claimsPositiveRemaining || omitsOver {
                    let spent = formatCurrency(t.spent, code: t.currencyCode)
                    let budget = formatCurrency(t.budget, code: t.currencyCode)
                    let over = formatCurrency(-t.remaining, code: t.currencyCode)
                    let zero = formatCurrency(.zero, code: t.currencyCode)
                    return "You're over your \(t.name) budget by \(over) (\(spent) spent of \(budget), \(zero) remaining)."
                }
            default:
                continue
            }
        }
        return reply
    }

    private static func buildFollowUps(
        for cards: [AssistantResultCard],
        modelSuggestion: String?,
        isFollowUpWhy: Bool
    ) -> [String] {
        var chips: [String] = []
        if let suggestion = modelSuggestion,
           suggestion.count >= 4 && suggestion.count <= 44,
           !suggestion.lowercased().contains("none") {
            chips.append(suggestion)
        }

        for card in cards {
            switch card {
            case .unusualCharges:
                if !isFollowUpWhy { chips.append("Why was it suspicious?") }
                chips.append("Top merchants this month")
            case .budgetStatus(let d):
                chips.append("Compare this month vs last")
                if d.isOverall { chips.append("Top merchants this month") }
            case .spendingSummary:
                chips.append("Compare this month vs last")
                chips.append("Top merchants this month")
            case .comparison:
                chips.append("Why is it different?")
                chips.append("How's my budget this month?")
            case .topMerchants(let d):
                if let first = d.items.first {
                    chips.append("Search \(first.name)")
                }
                chips.append("Any unusual charges?")
            case .savingsGoals(let items):
                if let first = items.first {
                    chips.append("Save $200/mo for \(first.name)")
                }
            case .recurringBills:
                chips.append("How's my budget this month?")
            case .tripSummary:
                chips.append("Top merchants this month")
            default:
                break
            }
        }

        var seen = Set<String>()
        return chips
            .filter { seen.insert($0.lowercased()).inserted }
            .prefix(2)
            .map { $0 }
    }

    #if canImport(FoundationModels)
    private static let monthNames: [String] = [
        "january", "february", "march", "april", "may", "june",
        "july", "august", "september", "october", "november", "december",
        "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sept", "sep", "oct", "nov", "dec"
    ]

    private static func isEllipticalFollowUp(_ lower: String) -> Bool {
        let cues = [
            "what about", "how about", "and in ", "and for ", "and last ", "and this ",
            "same for", "same in", "same thing", "now in ", "now for ", "instead",
            "that month", "that category", "that merchant", "for that", "compared to"
        ]
        if cues.contains(where: { lower.contains($0) }) { return true }
        let words = lower.split(whereSeparator: \.isWhitespace)
        if words.count <= 4 && monthNames.contains(where: { m in words.contains(where: { $0.trimmingCharacters(in: .punctuationCharacters) == m }) }) {
            return true
        }
        return false
    }

    private static func extractMonthToken(from lower: String) -> String? {
        let words = lower.split(whereSeparator: \.isWhitespace).map {
            $0.trimmingCharacters(in: .punctuationCharacters)
        }
        for full in monthNames where words.contains(full) {
            return full
        }
        return nil
    }

    /// Resolves short follow-up prompts against the previous user turn + assistant reply.
    /// Uses an instant deterministic month/period slot swap first, falling back to a tiny
    /// zero-tool `@Generable` micro-router only for ambiguous follow-ups.
    private static func resolveEffectivePrompt(
        prompt: String,
        history: [AssistantChatMessage],
        latestCard: String,
        dateInfo: String
    ) async -> (prompt: String, preferredTool: String?, wasRewritten: Bool) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        guard !history.isEmpty,
              !isFollowUpExplanation(lower),
              let lastUser = AssistantContextCompactor.latestUserPrompt(in: history) else {
            return (trimmed, nil, false)
        }

        let isFollowUp = isEllipticalFollowUp(lower)
        guard isFollowUp else {
            return (trimmed, nil, false)
        }

        let lastUserLower = lastUser.lowercased()
        // 1) Fast deterministic swap: e.g. "average spend in december" + "what about in november"
        //    -> "average spend in november" (<1ms, zero extra LLM wait, lossless!).
        if let newMonth = extractMonthToken(from: lower) {
            if let oldMonth = extractMonthToken(from: lastUserLower) {
                let swapped = lastUser.replacingOccurrences(
                    of: oldMonth,
                    with: newMonth.capitalized,
                    options: [.caseInsensitive]
                )
                if swapped.lowercased() != lastUserLower {
                    return (swapped, nil, true)
                }
            } else {
                return ("\(lastUser) in \(newMonth.capitalized)", nil, true)
            }
        }
        if lower.contains("last month") || lower.contains("previous month") {
            if let oldMonth = extractMonthToken(from: lastUserLower) {
                let swapped = lastUser.replacingOccurrences(of: oldMonth, with: "last month", options: [.caseInsensitive])
                return (swapped, nil, true)
            }
        }

        // 2) Fallback tiny zero-tool `@Generable` micro-router for ambiguous follow-ups.
        let recentUserTurns = history
            .filter { $0.role == .user }
            .suffix(2)
            .map { "User: \($0.text)" }
            .joined(separator: "\n")
        let lastAssistant = history.reversed().first(where: { $0.role == .assistant })?.text ?? ""
        let cardLine = latestCard.isEmpty ? "" : "\nLast card data: \(latestCard)"

        let routerInstructions = """
        Rewrite the user's new follow-up into ONE complete standalone question using prior chat context.
        Date Info: \(dateInfo)
        Keep the previous metric/topic (like "average daily spend", "top merchants", "budget status") and apply the user's new month, category, or merchant.
        """
        let routerPrompt = """
        Recent user turns:
        \(recentUserTurns)
        Last assistant reply: \(String(lastAssistant.prefix(240)))\(cardLine)
        New follow-up: \(trimmed)
        """
        let router = LanguageModelSession(instructions: routerInstructions)
        if let result = try? await router.respond(to: routerPrompt, generating: FollowUpResolution.self) {
            let rewritten = result.content.standaloneQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
            if rewritten.count >= 6 {
                return (rewritten, result.content.primaryTool, true)
            }
        }

        return ("\(lastUser) (Follow-up: \(trimmed))", nil, true)
    }

    private static func isFollowUpExplanation(_ lower: String) -> Bool {
        let cues = [
            "why", "how come", "explain", "reason", "what makes", "why was",
            "why is", "details", "tell me more", "break that down", "what do you mean"
        ]
        return cues.contains { lower.contains($0) }
    }

    private static func selectTools(
        for lower: String,
        preferredTool: String? = nil,
        isFollowUpWhy: Bool,
        hasLatestCard: Bool,
        snapshot: AssistantDataSnapshot,
        collector: AssistantCardCollector
    ) -> [any Tool] {
        // On direct follow-up "why?" questions with a recent result card, answer directly
        // from the injected exact card data instead of re-calling the same tool and repeating!
        if isFollowUpWhy && hasLatestCard {
            return []
        }

        var selected: [any Tool] = []
        let hasAny: ([String]) -> Bool = { words in words.contains { lower.contains($0) } }

        // Honor micro-router's explicit tool pick first if present.
        if let preferred = preferredTool?.lowercased() {
            switch preferred {
            case "spendingsummary":
                selected.append(GetSpendingSummaryTool(snapshot: snapshot, collector: collector))
            case "budgetstatus":
                selected.append(GetBudgetStatusTool(snapshot: snapshot, collector: collector))
            case "compareperiods":
                selected.append(ComparePeriodsTool(snapshot: snapshot, collector: collector))
            case "topmerchants":
                selected.append(TopMerchantsTool(snapshot: snapshot, collector: collector))
            case "savingsgoals":
                selected.append(GetSavingsGoalsTool(snapshot: snapshot, collector: collector))
            case "recurringbills":
                selected.append(ListRecurringBillsTool(snapshot: snapshot, collector: collector))
            case "searchtransactions":
                selected.append(SearchTransactionsTool(snapshot: snapshot, collector: collector))
            case "tripsummary":
                selected.append(GetTripSummaryTool(snapshot: snapshot, collector: collector))
            case "unusualcharges":
                selected.append(FindUnusualChargesTool(snapshot: snapshot, collector: collector))
            default:
                break
            }
        }

        if hasAny(["log ", "add expense", "spent $", "paid $", "bought ", "record ", "refund of", "add a "]) &&
           !hasAny(["how much", "did i", "total", "compare", "budget", "goal"]) {
            selected.append(DraftExpenseTool(snapshot: snapshot, collector: collector))
            return selected
        }

        if hasAny(["always ", "rule", "auto-categorize", "categorize "]) {
            selected.append(CreateMerchantRuleTool(snapshot: snapshot, collector: collector))
        }

        if hasAny(["unusual", "suspicious", "spike", "weird", "high charge", "anomal", "outlier", "flagged"]) {
            selected.append(FindUnusualChargesTool(snapshot: snapshot, collector: collector))
            selected.append(SearchTransactionsTool(snapshot: snapshot, collector: collector))
        }

        if hasAny(["trip", "vacation", "travel", "flight", "hotel"]) {
            selected.append(GetTripSummaryTool(snapshot: snapshot, collector: collector))
        }

        if hasAny(["goal", "saving", "save ", "project", "reach ", "move ", "contribute", "deposit"]) {
            selected.append(GetSavingsGoalsTool(snapshot: snapshot, collector: collector))
            if hasAny(["if i", "when", "project", "reach", "cut", "per month", "/mo", "a month"]) {
                selected.append(ProjectGoalDateTool(snapshot: snapshot, collector: collector))
            }
            if hasAny(["move ", "add ", "put ", "contribute", "deposit"]) {
                selected.append(AddSavingsContributionTool(snapshot: snapshot, collector: collector))
            }
        }

        if hasAny(["bill", "recurring", "subscription", "upcoming", "rent", "due"]) {
            selected.append(ListRecurringBillsTool(snapshot: snapshot, collector: collector))
        }

        if hasAny(["compare", " vs", "versus", "last month", "previous month", "more than", "less than", "difference"]) {
            selected.append(ComparePeriodsTool(snapshot: snapshot, collector: collector))
        }

        if hasAny(["merchant", "store", "where did", "top ", "most visited", "favorite"]) {
            selected.append(TopMerchantsTool(snapshot: snapshot, collector: collector))
        }

        if hasAny(["budget", "limit", "cap", "left", "remaining", "per day", "a day", "daily", "can i spend", "days left", "lower ", "raise ", "set ", "change ", "update "]) {
            selected.append(GetBudgetStatusTool(snapshot: snapshot, collector: collector))
            if hasAny(["lower ", "raise ", "set ", "change ", "update ", "reduce ", "increase "]) {
                selected.append(UpdateCategoryBudgetTool(snapshot: snapshot, collector: collector))
            }
        }

        if hasAny(["search", "find ", "lookup", "list ", "transactions", "purchases at", "charges"]) {
            selected.append(SearchTransactionsTool(snapshot: snapshot, collector: collector))
        }

        let mentionsNamedMonth = Self.extractMonthToken(from: lower) != nil
        if mentionsNamedMonth || hasAny(["how much", "total", "summary", "spend", "spent", "average", "today", "this week", "this month", "ytd"]) {
            selected.append(GetSpendingSummaryTool(snapshot: snapshot, collector: collector))
        }

        // Deduplicate by tool name and fall back to compact core read tools.
        var seen = Set<String>()
        var unique = selected.filter { seen.insert($0.name).inserted }

        if unique.isEmpty {
            unique = [
                GetBudgetStatusTool(snapshot: snapshot, collector: collector),
                GetSpendingSummaryTool(snapshot: snapshot, collector: collector),
                TopMerchantsTool(snapshot: snapshot, collector: collector),
                SearchTransactionsTool(snapshot: snapshot, collector: collector)
            ]
        }

        return Array(unique.prefix(5))
    }
    #endif
}
