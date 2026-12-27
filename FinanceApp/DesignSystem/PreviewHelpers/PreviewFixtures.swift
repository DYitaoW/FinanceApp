#if DEBUG
import Foundation
import SwiftData

/// In-memory sample data used strictly by SwiftUI `#Preview` blocks.
@MainActor
enum PreviewFixtures {
    static func populatedContainer() -> ModelContainer {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.mainContext

        let coffee = Category(name: "Coffee & Drinks", symbolName: "cup.and.saucer", sortOrder: 0)
        let dining = Category(name: "Dining", symbolName: "fork.knife", sortOrder: 1)
        let groceries = Category(name: "Groceries", symbolName: "cart", sortOrder: 2)
        context.insert(coffee)
        context.insert(dining)
        context.insert(groceries)

        let card = CardAccount(displayName: "Sapphire ••4821", issuerName: "Chase", last4: "4821", walletPassName: "Sapphire 4821")
        context.insert(card)

        let tx1 = Transaction(
            amount: Decimal(string: "6.75")!,
            currencyCode: "USD",
            direction: .purchase,
            occurredAt: Date(),
            rawMerchant: "BLUE BOTTLE #104",
            cleanMerchant: "Blue Bottle Coffee",
            verificationState: .autoVerified,
            confidenceScore: 0.98,
            cardAccount: card,
            category: coffee
        )
        let e1a = RawCaptureEvent(
            idempotencyKey: "preview-1a",
            sourceType: .wallet,
            sourceAppOrSender: "Apple Wallet",
            rawBody: "BLUE BOTTLE #104 — USD 6.75",
            structuredAmount: Decimal(string: "6.75"),
            structuredCurrency: "USD",
            structuredMerchant: "BLUE BOTTLE #104",
            structuredCardName: "Sapphire 4821",
            processingStatus: .parsed
        )
        let e1b = RawCaptureEvent(
            idempotencyKey: "preview-1b",
            sourceType: .notification,
            sourceAppOrSender: "Chase",
            title: "Purchase Alert",
            rawBody: "You spent $6.75 at SQ *BLUE BOTTLE on card ending in 4821.",
            processingStatus: .merged
        )
        e1a.linkedTransaction = tx1
        e1b.linkedTransaction = tx1

        let tx2 = Transaction(
            amount: Decimal(string: "42.18")!,
            currencyCode: "USD",
            direction: .purchase,
            occurredAt: Date().addingTimeInterval(-3600 * 5),
            rawMerchant: "SQ *RAMEN SHOP",
            cleanMerchant: "Ramen Shop",
            verificationState: .needsReview,
            confidenceScore: 0.72,
            isCategoryAISuggested: true,
            cardAccount: card,
            category: dining
        )
        let e2 = RawCaptureEvent(
            idempotencyKey: "preview-2",
            sourceType: .notification,
            sourceAppOrSender: "Chase",
            title: "Transaction Alert",
            rawBody: "You spent $42.18 at SQ *RAMEN SHOP on card ending in 4821.",
            processingStatus: .needsReview
        )
        e2.linkedTransaction = tx2

        let tx3 = Transaction(
            amount: Decimal(string: "84.20")!,
            currencyCode: "USD",
            direction: .purchase,
            occurredAt: Date().addingTimeInterval(-86400),
            rawMerchant: "TRADER JOE'S #1042",
            cleanMerchant: "Trader Joe's",
            verificationState: .autoVerified,
            confidenceScore: 0.95,
            cardAccount: card,
            category: groceries
        )
        let e3 = RawCaptureEvent(
            idempotencyKey: "preview-3",
            sourceType: .notification,
            sourceAppOrSender: "Amex",
            rawBody: "A charge of $84.20 was approved at TRADER JOE'S #1042.",
            receivedAt: Date().addingTimeInterval(-86400),
            processingStatus: .parsed
        )
        e3.linkedTransaction = tx3

        let otp = RawCaptureEvent(
            idempotencyKey: "preview-otp",
            sourceType: .sms,
            sourceAppOrSender: "Chase",
            rawBody: "CHASE: Your verification code is 492811.",
            processingStatus: .filteredOut,
            filterReason: "otp_code"
        )

        let review = ReviewItem(
            reason: .aiCategoryCheck,
            detailMessage: "Category set by Apple Intelligence.",
            transaction: tx2
        )

        let tx4 = Transaction(
            amount: Decimal(string: "18.50")!,
            currencyCode: "EUR",
            direction: .purchase,
            occurredAt: Date().addingTimeInterval(-1200),
            rawMerchant: "BISTRO LUMIERE PARIS",
            cleanMerchant: "Bistro Lumiere",
            verificationState: .autoVerified,
            confidenceScore: 0.90,
            hasVerifiedDate: true,
            convertedAmount: Decimal(string: "20.12")!,
            convertedCurrencyCode: "USD",
            exchangeRateUsed: Decimal(string: "1.087568")!,
            exchangeRateDate: "2026-12-24",
            usedCurrentDayRateFallback: false,
            cardAccount: card,
            category: dining
        )
        let e4 = RawCaptureEvent(
            idempotencyKey: "preview-4",
            sourceType: .email,
            sourceAppOrSender: "N26",
            title: "Purchase",
            rawBody: "You paid 18,50 € at BISTRO LUMIERE PARIS.",
            processingStatus: .parsed
        )
        e4.linkedTransaction = tx4

        let prevMonthDate = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
        let txPrev = Transaction(
            amount: Decimal(string: "54.00")!,
            currencyCode: "USD",
            direction: .purchase,
            occurredAt: prevMonthDate,
            rawMerchant: "WHOLE FOODS #210",
            cleanMerchant: "Whole Foods",
            verificationState: .autoVerified,
            confidenceScore: 0.96,
            cardAccount: card,
            category: groceries
        )
        let txRemoved = Transaction(
            amount: Decimal(string: "12.50")!,
            currencyCode: "USD",
            direction: .purchase,
            occurredAt: Date().addingTimeInterval(-7200),
            rawMerchant: "ACCIDENTAL ENTRY",
            cleanMerchant: "Corner Cafe",
            verificationState: .discarded,
            confidenceScore: 0.85,
            isExcludedFromTotals: true,
            cardAccount: card,
            category: coffee
        )

        let overallBudget = BudgetRule(monthlyLimit: 2000, upcomingBillsReserve: 184, isOverallCap: true)
        let coffeeBudget = BudgetRule(monthlyLimit: 80, category: coffee)
        let diningBudget = BudgetRule(monthlyLimit: 350, category: dining)
        let groceriesBudget = BudgetRule(monthlyLimit: 500, category: groceries)
        let goal1 = SavingsGoal(
            name: "Emergency Fund",
            targetAmount: 10000,
            currentAmount: 4200,
            autoAllocateAmount: 200,
            autoAllocateDay: 1,
            lastAutoAllocatedMonthKey: BudgetCalculations.monthKey(from: Date()),
            sortOrder: 0
        )
        let goal2 = SavingsGoal(
            name: "Japan Trip",
            targetAmount: 3000,
            currentAmount: 1450,
            targetDate: Calendar.current.date(byAdding: .month, value: 10, to: Date()),
            sortOrder: 1
        )
        let c1 = SavingsContribution(
            amount: 200,
            date: Date().addingTimeInterval(-86400 * 10),
            note: "Monthly auto-allocate",
            isAutoAllocation: true,
            goal: goal1
        )
        let c2 = SavingsContribution(
            amount: 150,
            date: Date().addingTimeInterval(-86400 * 2),
            note: nil,
            isAutoAllocation: false,
            goal: goal1
        )
        let recurring1 = RecurringExpense(
            name: "Internet",
            amount: 65,
            currencyCode: "USD",
            frequency: .monthly,
            startDate: Date().addingTimeInterval(86400 * 3),
            nextDueDate: Date().addingTimeInterval(86400 * 3),
            isActive: true,
            category: dining
        )

        context.insert(tx1)
        context.insert(tx2)
        context.insert(tx3)
        context.insert(tx4)
        context.insert(txPrev)
        context.insert(txRemoved)
        context.insert(overallBudget)
        context.insert(coffeeBudget)
        context.insert(diningBudget)
        context.insert(groceriesBudget)
        context.insert(goal1)
        context.insert(goal2)
        context.insert(c1)
        context.insert(c2)
        context.insert(recurring1)
        context.insert(e1a)
        context.insert(e1b)
        context.insert(e2)
        context.insert(e3)
        context.insert(e4)
        context.insert(otp)
        context.insert(review)
        try? context.save()

        return controller.container
    }

    static var sampleTransaction: Transaction {
        let context = populatedContainer().mainContext
        let descriptor = FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        return (try? context.fetch(descriptor).first) ?? Transaction(
            amount: Decimal(string: "6.75")!,
            rawMerchant: "BLUE BOTTLE",
            cleanMerchant: "Blue Bottle Coffee"
        )
    }
}
#endif
