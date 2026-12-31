import Foundation

/// Rotating greeting quips (dog puns, celebrations, and context-aware check-ins)
/// plus rotating model-running status lines so Kandy feels warm and alive.
nonisolated enum AssistantPersonality {
    struct GreetingQuip: Sendable, Equatable {
        let text: String
        let isCelebration: Bool
    }

    static let thinkingPhrases: [String] = [
        "Sniffing through your ledger…",
        "Fetching the numbers…",
        "Digging up the receipts…",
        "Pawsing to double-check…",
        "Following the spending trail…",
        "Counting treats and totals…",
        "Rounding up your transactions…",
        "Chasing down that answer…"
    ]

    private static let punQuips: [String] = [
        "No bones about it—your budget's right here.",
        "Pawsing to check your numbers. Looking pretty fetching!",
        "I'm all ears. What are we sniffing out today?",
        "I'll fetch the receipts—you just ask.",
        "Ruff day for your wallet, or smooth sailing?",
        "Let's keep that spending on a friendly leash.",
        "Barking up the right ledger today!",
        "Tails up—ask me anything about your month.",
        "Sniffing out sneaky subscriptions is kind of my specialty.",
        "Who's a good budget? Let's take a look!"
    ]

    static func nextGreeting(snapshot: AssistantDataSnapshot, lastText: String?) -> GreetingQuip {
        var pool: [GreetingQuip] = []
        let cal = Calendar.current
        let overallBudget = snapshot.budgets.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: snapshot.now)) ?? snapshot.now
        let spentMonth = snapshot.transactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending && tx.occurredAt >= monthStart else { return partial }
            return partial + tx.signedAmount
        }
        let todayPurchaseCount = snapshot.transactions.filter {
            $0.isCountedInSpending && cal.isDate($0.occurredAt, inSameDayAs: snapshot.now)
        }.count

        // 1. Celebrations (when data gives us something real to cheer about!)
        if overallBudget > 0 && spentMonth < overallBudget {
            let left = overallBudget - spentMonth
            let leftText = BudgetCalculations.compactCurrency(left, code: snapshot.homeCurrency)
            let day = max(1, cal.component(.day, from: snapshot.now))
            let totalDays = max(1, cal.range(of: .day, in: .month, for: snapshot.now)?.count ?? 30)
            let expected = overallBudget * Decimal(day) / Decimal(totalDays)
            if spentMonth <= expected {
                pool.append(GreetingQuip(
                    text: "Give yourself a treat—you're ahead of pace with \(leftText) still left!",
                    isCelebration: true
                ))
            }
        }

        if todayPurchaseCount == 0 {
            pool.append(GreetingQuip(
                text: "Zero-spend day so far—my tail is officially wagging!",
                isCelebration: true
            ))
        }

        for goal in snapshot.goals {
            if goal.targetAmount > 0 && goal.currentAmount >= goal.targetAmount {
                pool.append(GreetingQuip(
                    text: "High paw! You hit your \(goal.name) goal!",
                    isCelebration: true
                ))
                break
            } else if goal.targetAmount > 0 && goal.currentAmount >= goal.targetAmount * Decimal(0.75) {
                pool.append(GreetingQuip(
                    text: "So close! Your \(goal.name) goal is over 75% funded.",
                    isCelebration: true
                ))
                break
            }
        }

        // 2. Context-aware check-ins
        if snapshot.openReviewCount > 0 {
            let count = snapshot.openReviewCount
            pool.append(GreetingQuip(
                text: "Quick check-in: I spotted \(count) \(count == 1 ? "charge" : "charges") waiting for a look.",
                isCelebration: false
            ))
        }

        if let trip = snapshot.trips.first(where: { $0.isActive }) {
            pool.append(GreetingQuip(
                text: "Hope \(trip.name) is treating you well! Want a live trip total?",
                isCelebration: false
            ))
        }

        let hour = Calendar.current.component(.hour, from: snapshot.now)
        if hour < 12 {
            pool.append(GreetingQuip(
                text: "Good morning! Ready to fetch today's budget scoop?",
                isCelebration: false
            ))
        } else if hour >= 18 {
            pool.append(GreetingQuip(
                text: "Evening check-in—want to see how today wrapped up?",
                isCelebration: false
            ))
        }

        // 3. Playful dog puns & jokes
        pool.append(contentsOf: punQuips.map { GreetingQuip(text: $0, isCelebration: false) })

        let filtered = pool.filter { $0.text != lastText }
        return (filtered.isEmpty ? pool : filtered).randomElement()
            ?? GreetingQuip(text: punQuips[0], isCelebration: false)
    }
}
