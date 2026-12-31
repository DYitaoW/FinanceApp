import Foundation
import SwiftData

/// Deterministic mock-data generator for testing graphs, history, budgets,
/// savings, recurring bills, trips, reviews, AI Assistant, and Home Screen widgets.
@MainActor
enum MockDataSeeder {
    struct SeedSummary: Sendable {
        let transactionCount: Int
        let monthCount: Int
        let reviewCount: Int
        let goalCount: Int
        let recurringCount: Int
        let tripCount: Int

        var displayText: String {
            "Loaded \(transactionCount) transactions across \(monthCount) months, \(goalCount) goals, \(recurringCount) bills, \(tripCount) trips, and \(reviewCount) reviews."
        }
    }

    private struct SeededRNG {
        private var state: UInt64

        init(seed: UInt64) {
            self.state = seed
        }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        mutating func double(in range: ClosedRange<Double>) -> Double {
            let unit = Double(next() >> 11) / Double(1 << 53)
            return range.lowerBound + unit * (range.upperBound - range.lowerBound)
        }

        mutating func int(in range: ClosedRange<Int>) -> Int {
            let span = UInt64(range.upperBound - range.lowerBound + 1)
            return range.lowerBound + Int(next() % span)
        }

        mutating func pick<T>(_ items: [T]) -> T {
            items[Int(next() % UInt64(items.count))]
        }

        mutating func chance(_ probability: Double) -> Bool {
            double(in: 0...1) < probability
        }
    }

    private struct MerchantSpec {
        let raw: String
        let clean: String
        let category: String
        let range: ClosedRange<Double>
        let source: CaptureSourceType
        let sender: String
    }

    static func existingTransactionCount(in context: ModelContext) -> Int {
        (try? context.fetchCount(FetchDescriptor<Transaction>())) ?? 0
    }

    static func seedFullHistory(
        in context: ModelContext,
        homeCurrency: String = "USD",
        replaceExisting: Bool = true
    ) throws -> SeedSummary {
        let currency = homeCurrency.uppercased()
        let cal = Calendar.current
        let now = Date()

        if replaceExisting {
            try clearAllEntities(in: context, keepDefaultCategories: true)
        }

        // 1. Ensure default categories exist
        let categoriesByName = ensureCategories(in: context)

        // 2. Cards / Accounts
        let sapphire = CardAccount(
            displayName: "Sapphire ••4821",
            issuerName: "Chase",
            last4: "4821",
            walletPassName: "Sapphire 4821",
            accountType: "credit"
        )
        let gold = CardAccount(
            displayName: "Gold ••1094",
            issuerName: "Amex",
            last4: "1094",
            walletPassName: "Amex Gold 1094",
            accountType: "credit"
        )
        let checking = CardAccount(
            displayName: "Checking ••7732",
            issuerName: "Ally",
            last4: "7732",
            walletPassName: "Checking 7732",
            accountType: "debit"
        )
        context.insert(sapphire)
        context.insert(gold)
        context.insert(checking)
        let creditCards = [sapphire, gold]

        // 3. Budget Rules (overall cap matches sum of category rules cleanly)
        let existingRules = (try? context.fetch(FetchDescriptor<BudgetRule>())) ?? []
        if existingRules.isEmpty {
            let overall = BudgetRule(
                monthlyLimit: 3600,
                upcomingBillsReserve: 620,
                showPacingTick: true,
                isOverallCap: true
            )
            context.insert(overall)

            let categoryLimits: [(String, Decimal)] = [
                ("Dining", 480),
                ("Groceries", 560),
                ("Coffee & Drinks", 95),
                ("Transportation", 190),
                ("Shopping", 420),
                ("Entertainment", 180),
                ("Health & Wellness", 160),
                ("Travel", 260),
                ("Bills & Utilities", 895),
                ("Personal Care", 120),
                ("Other", 240)
            ]
            for (name, limit) in categoryLimits {
                if let cat = categoriesByName[name] {
                    context.insert(BudgetRule(monthlyLimit: limit, showPacingTick: true, category: cat))
                }
            }
        }

        // Pin 6 popular categories so Home and Large widget show full grid
        let pinOrder = ["Dining", "Groceries", "Coffee & Drinks", "Transportation", "Shopping", "Entertainment"]
        let pinnedIDs = pinOrder.compactMap { categoriesByName[$0]?.id.uuidString }
        if !pinnedIDs.isEmpty {
            UserDefaults.standard.set(pinnedIDs.joined(separator: ","), forKey: AppPreferences.pinnedCategoryIDsKey)
        }

        // 4. Merchant Aliases (reuse existing patterns when adding alongside data)
        let existingAliases = (try? context.fetch(FetchDescriptor<MerchantAlias>())) ?? []
        var aliasesByPattern: [String: MerchantAlias] = Dictionary(
            uniqueKeysWithValues: existingAliases.map { ($0.normalizedPattern, $0) }
        )
        let aliasSpecs: [(pattern: String, display: String, category: String)] = [
            ("blue bottle", "Blue Bottle Coffee", "Coffee & Drinks"),
            ("trader joe", "Trader Joe's", "Groceries"),
            ("whole foods", "Whole Foods", "Groceries"),
            ("sweetgreen", "Sweetgreen", "Dining"),
            ("uber", "Uber", "Transportation"),
            ("spotify", "Spotify", "Entertainment"),
            ("con edison", "Con Edison", "Bills & Utilities")
        ]
        var aliasesByDisplay: [String: MerchantAlias] = [:]
        for spec in aliasSpecs {
            if let existing = aliasesByPattern[spec.pattern] {
                aliasesByDisplay[spec.display] = existing
                continue
            }
            let alias = MerchantAlias(
                normalizedPattern: spec.pattern,
                displayName: spec.display,
                defaultCategory: categoriesByName[spec.category],
                createdByUser: true,
                matchCount: 12,
                lastUsedAt: now
            )
            context.insert(alias)
            aliasesByPattern[spec.pattern] = alias
            aliasesByDisplay[spec.display] = alias
        }

        // 5. Generate 14 months of rich transactions (13 past full months + current month to date)
        let coffeeSpecs = [
            MerchantSpec(raw: "BLUE BOTTLE #104", clean: "Blue Bottle Coffee", category: "Coffee & Drinks", range: 5.50...9.25, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "SQ *VERVE ROASTERS", clean: "Verve Coffee", category: "Coffee & Drinks", range: 4.95...8.40, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "STARBUCKS #2219", clean: "Starbucks", category: "Coffee & Drinks", range: 4.75...10.50, source: .notification, sender: "Chase"),
            MerchantSpec(raw: "MATCHAFUL SOHO", clean: "Matchaful", category: "Coffee & Drinks", range: 6.25...11.00, source: .wallet, sender: "Apple Wallet")
        ]
        let diningSpecs = [
            MerchantSpec(raw: "SWEETGREEN #041", clean: "Sweetgreen", category: "Dining", range: 15.20...22.80, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "CHIPOTLE 1938", clean: "Chipotle", category: "Dining", range: 12.50...19.90, source: .notification, sender: "Amex"),
            MerchantSpec(raw: "TST* RAMEN NAGI", clean: "Ramen Nagi", category: "Dining", range: 24.00...48.50, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "OSTERIA MORINI", clean: "Osteria Morini", category: "Dining", range: 52.00...118.00, source: .notification, sender: "Amex"),
            MerchantSpec(raw: "CAVA GRILL #118", clean: "Cava", category: "Dining", range: 14.20...21.40, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "UBER EATS *ORDER", clean: "Uber Eats", category: "Dining", range: 26.00...58.00, source: .email, sender: "Uber")
        ]
        let grocerySpecs = [
            MerchantSpec(raw: "TRADER JOE'S #1042", clean: "Trader Joe's", category: "Groceries", range: 54.00...128.00, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "WHOLE FOODS #210", clean: "Whole Foods", category: "Groceries", range: 42.00...136.00, source: .notification, sender: "Chase"),
            MerchantSpec(raw: "SPROUTS MARKET #88", clean: "Sprouts", category: "Groceries", range: 35.00...88.00, source: .wallet, sender: "Apple Wallet")
        ]
        let transportSpecs = [
            MerchantSpec(raw: "UBER *TRIP", clean: "Uber", category: "Transportation", range: 13.50...44.00, source: .email, sender: "Uber"),
            MerchantSpec(raw: "MTA*NYCT PAYGO", clean: "Subway Fare", category: "Transportation", range: 2.90...5.80, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "SHELL OIL #4821", clean: "Shell Gas", category: "Transportation", range: 38.00...64.00, source: .notification, sender: "Chase")
        ]
        let shoppingSpecs = [
            MerchantSpec(raw: "AMZN MKTP US*9L2K", clean: "Amazon", category: "Shopping", range: 19.00...96.00, source: .email, sender: "Amazon"),
            MerchantSpec(raw: "UNIQLO #0214", clean: "Uniqlo", category: "Shopping", range: 29.00...112.00, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "TARGET T-2041", clean: "Target", category: "Shopping", range: 24.00...89.00, source: .notification, sender: "Chase"),
            MerchantSpec(raw: "APPLE.COM/BILL", clean: "Apple Store", category: "Shopping", range: 14.99...79.00, source: .email, sender: "Apple")
        ]
        let entertainmentSpecs = [
            MerchantSpec(raw: "AMC THEATRES #410", clean: "AMC Theatres", category: "Entertainment", range: 18.00...42.00, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "STEAM GAMES", clean: "Steam", category: "Entertainment", range: 14.99...59.99, source: .email, sender: "Chase"),
            MerchantSpec(raw: "BOWLERO LANES", clean: "Bowlero", category: "Entertainment", range: 28.00...65.00, source: .notification, sender: "Amex")
        ]
        let healthSpecs = [
            MerchantSpec(raw: "CVS/PHARMACY #3112", clean: "CVS Pharmacy", category: "Health & Wellness", range: 12.00...46.00, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "EQUINOX *CLASS", clean: "Equinox", category: "Health & Wellness", range: 35.00...85.00, source: .notification, sender: "Amex")
        ]
        let personalCareSpecs = [
            MerchantSpec(raw: "FELLOW BARBER", clean: "Fellow Barber", category: "Personal Care", range: 45.00...72.00, source: .wallet, sender: "Apple Wallet"),
            MerchantSpec(raw: "SEPHORA #0912", clean: "Sephora", category: "Personal Care", range: 28.00...78.00, source: .notification, sender: "Amex")
        ]

        var rng = SeededRNG(seed: 2026_1229_0042)
        var txCount = 0
        var eventCounter = 0
        let totalMonths = 14
        let todayStart = cal.startOfDay(for: now)
        let currentMonthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? todayStart

        func insertTx(
            amount: Double,
            currencyCode: String? = nil,
            convertedAmount: Decimal? = nil,
            direction: TransactionDirection = .purchase,
            date: Date,
            raw: String,
            clean: String,
            categoryName: String,
            source: CaptureSourceType,
            sender: String,
            card: CardAccount,
            verification: VerificationState = .autoVerified,
            confidence: Double = 0.94,
            attachMergedSecondEvent: Bool = false,
            isManual: Bool = false
        ) -> Transaction {
            let resolvedCurrency = (currencyCode ?? currency).uppercased()
            let rounded = decimalCurrency(amount)
            let tx = Transaction(
                amount: rounded,
                currencyCode: resolvedCurrency,
                direction: direction,
                occurredAt: date,
                rawMerchant: raw,
                cleanMerchant: clean,
                verificationState: verification,
                confidenceScore: confidence,
                isExcludedFromTotals: direction.defaultExcludedFromTotals,
                cardHint: card.last4,
                highestSourcePriority: isManual ? 0 : source.mergePriority,
                convertedAmount: convertedAmount,
                convertedCurrencyCode: convertedAmount != nil ? currency : nil,
                exchangeRateUsed: convertedAmount != nil ? Decimal(string: "1.0875") : nil,
                exchangeRateDate: convertedAmount != nil ? "2026-12-20" : nil,
                cardAccount: card,
                category: categoriesByName[categoryName],
                merchantAlias: aliasesByDisplay[clean]
            )
            context.insert(tx)
            txCount += 1

            if !isManual {
                eventCounter += 1
                let event = RawCaptureEvent(
                    idempotencyKey: "mock-\(eventCounter)-\(tx.id.uuidString.prefix(8))",
                    sourceType: source,
                    sourceAppOrSender: sender,
                    title: source == .wallet ? nil : "\(direction.displayName) Alert",
                    rawBody: "\(clean) — \(resolvedCurrency) \(rounded)",
                    structuredAmount: source == .wallet ? rounded : nil,
                    structuredCurrency: source == .wallet ? resolvedCurrency : nil,
                    structuredMerchant: source == .wallet ? raw : nil,
                    structuredCardName: source == .wallet ? card.walletPassName : nil,
                    receivedAt: date,
                    processingStatus: verification == .needsReview ? .needsReview : .parsed,
                    parserVersion: "mock-v1"
                )
                event.linkedTransaction = tx
                context.insert(event)

                if attachMergedSecondEvent {
                    eventCounter += 1
                    let second = RawCaptureEvent(
                        idempotencyKey: "mock-m-\(eventCounter)-\(tx.id.uuidString.prefix(8))",
                        sourceType: .notification,
                        sourceAppOrSender: card.issuerName ?? "Bank",
                        title: "Card Alert",
                        rawBody: "You spent \(resolvedCurrency) \(rounded) at \(raw) on card ending in \(card.last4 ?? "0000").",
                        receivedAt: date.addingTimeInterval(18),
                        processingStatus: .merged,
                        parserVersion: "mock-v1"
                    )
                    second.linkedTransaction = tx
                    context.insert(second)
                }
            }
            return tx
        }

        func dateOn(monthStart: Date, day: Int, hour: Int, minute: Int) -> Date {
            var comps = cal.dateComponents([.year, .month], from: monthStart)
            comps.day = day
            comps.hour = hour
            comps.minute = minute
            let candidate = cal.date(from: comps) ?? monthStart
            // Clamp to now so no mock transactions appear in the future
            return min(candidate, now.addingTimeInterval(-60))
        }

        for offset in stride(from: -(totalMonths - 1), through: 0, by: 1) {
            guard let monthStart = cal.date(byAdding: .month, value: offset, to: currentMonthStart) else { continue }
            let dayRange = cal.range(of: .day, in: .month, for: monthStart) ?? 1..<31
            let maxDayInMonth = dayRange.count
            let isCurrentMonth = offset == 0
            let lastDay = isCurrentMonth ? min(maxDayInMonth, cal.component(.day, from: now)) : maxDayInMonth

            // Mild seasonal spending drift so Yearly/Quarterly graphs show clear variation
            let seasonalFactor: Double = {
                let monthNum = cal.component(.month, from: monthStart)
                switch monthNum {
                case 11, 12: return 1.18
                case 6, 7, 8: return 1.09
                case 1, 2: return 0.90
                default: return 1.0
                }
            }()

            // Monthly income & card payment (excluded from spending totals)
            let payday1 = dateOn(monthStart: monthStart, day: 1, hour: 9, minute: 0)
            _ = insertTx(
                amount: 2950,
                direction: .income,
                date: payday1,
                raw: "ACME CORP PAYROLL",
                clean: "Payroll Deposit",
                categoryName: "Income",
                source: .email,
                sender: "Ally Bank",
                card: checking,
                confidence: 0.99
            )
            if lastDay >= 15 {
                let payday2 = dateOn(monthStart: monthStart, day: 15, hour: 9, minute: 5)
                _ = insertTx(
                    amount: 2950,
                    direction: .income,
                    date: payday2,
                    raw: "ACME CORP PAYROLL",
                    clean: "Payroll Deposit",
                    categoryName: "Income",
                    source: .email,
                    sender: "Ally Bank",
                    card: checking,
                    confidence: 0.99
                )
            }
            if lastDay >= 20 {
                let paymentDate = dateOn(monthStart: monthStart, day: 20, hour: 11, minute: 15)
                _ = insertTx(
                    amount: rng.double(in: 1450...2250),
                    direction: .cardPayment,
                    date: paymentDate,
                    raw: "CHASE CREDIT CRD AUTOPAY",
                    clean: "Chase Card Payment",
                    categoryName: "Transfers & Payments",
                    source: .email,
                    sender: "Chase",
                    card: checking,
                    confidence: 0.98
                )
            }

            // Monthly fixed bills & utilities
            let bills: [(day: Int, raw: String, clean: String, amt: Double, cat: String)] = [
                (1, "AVALON RESIDENTIAL", "Rent / Utilities Share", 520.00, "Bills & Utilities"),
                (4, "CON EDISON *BILL", "Con Edison", rng.double(in: 82...138), "Bills & Utilities"),
                (9, "VERIZON FIOS", "Verizon Internet", 65.00, "Bills & Utilities"),
                (14, "SPOTIFY USA", "Spotify", 11.99, "Entertainment"),
                (18, "T-MOBILE AUTO", "T-Mobile", 55.00, "Bills & Utilities")
            ]
            for bill in bills where bill.day <= lastDay {
                let d = dateOn(monthStart: monthStart, day: bill.day, hour: 7, minute: rng.int(in: 10...50))
                _ = insertTx(
                    amount: bill.amt,
                    date: d,
                    raw: bill.raw,
                    clean: bill.clean,
                    categoryName: bill.cat,
                    source: .notification,
                    sender: "Chase",
                    card: bill.day == 1 ? checking : sapphire,
                    confidence: 0.97
                )
            }

            // Daily variable spending
            for day in 1...lastDay {
                let dayDate = dateOn(monthStart: monthStart, day: day, hour: 12, minute: 0)
                let weekday = cal.component(.weekday, from: dayDate) // 1=Sun ... 7=Sat
                let isWeekend = weekday == 1 || weekday == 7
                let isToday = isCurrentMonth && day == lastDay

                // Keep today and recent days lively so Home/Today widgets look great
                if isToday || rng.chance(isWeekend ? 0.55 : 0.68) {
                    let coffee = rng.pick(coffeeSpecs)
                    let d = dateOn(monthStart: monthStart, day: day, hour: rng.int(in: 8...10), minute: rng.int(in: 5...55))
                    _ = insertTx(
                        amount: rng.double(in: coffee.range) * seasonalFactor,
                        date: d,
                        raw: coffee.raw,
                        clean: coffee.clean,
                        categoryName: coffee.category,
                        source: coffee.source,
                        sender: coffee.sender,
                        card: rng.pick(creditCards),
                        attachMergedSecondEvent: isToday
                    )
                }

                // Dining (higher spend on weekends)
                if isToday || rng.chance(isWeekend ? 0.78 : 0.44) {
                    let dining = rng.pick(diningSpecs)
                    let mult = isWeekend ? 1.25 : 0.95
                    let d = dateOn(monthStart: monthStart, day: day, hour: isWeekend ? rng.int(in: 18...21) : rng.int(in: 12...19), minute: rng.int(in: 0...55))
                    _ = insertTx(
                        amount: rng.double(in: dining.range) * seasonalFactor * mult,
                        date: d,
                        raw: dining.raw,
                        clean: dining.clean,
                        categoryName: dining.category,
                        source: dining.source,
                        sender: dining.sender,
                        card: gold,
                        confidence: rng.double(in: 0.89...0.99)
                    )
                }

                // Groceries roughly on Sundays or Wednesdays
                if (weekday == 1 || (weekday == 4 && rng.chance(0.55))) && !isToday {
                    let grocery = rng.pick(grocerySpecs)
                    let d = dateOn(monthStart: monthStart, day: day, hour: rng.int(in: 11...17), minute: rng.int(in: 0...55))
                    _ = insertTx(
                        amount: rng.double(in: grocery.range) * seasonalFactor,
                        date: d,
                        raw: grocery.raw,
                        clean: grocery.clean,
                        categoryName: grocery.category,
                        source: grocery.source,
                        sender: grocery.sender,
                        card: gold
                    )
                }

                // Transit / rideshare
                if rng.chance(isWeekend ? 0.35 : 0.25) {
                    let ride = rng.pick(transportSpecs)
                    let d = dateOn(monthStart: monthStart, day: day, hour: rng.int(in: 14...22), minute: rng.int(in: 0...55))
                    _ = insertTx(
                        amount: rng.double(in: ride.range) * seasonalFactor,
                        date: d,
                        raw: ride.raw,
                        clean: ride.clean,
                        categoryName: ride.category,
                        source: ride.source,
                        sender: ride.sender,
                        card: sapphire
                    )
                }

                // Occasional shopping / entertainment / health / personal care
                if rng.chance(0.18) {
                    let item = rng.pick(shoppingSpecs)
                    let d = dateOn(monthStart: monthStart, day: day, hour: rng.int(in: 13...20), minute: rng.int(in: 0...55))
                    _ = insertTx(
                        amount: rng.double(in: item.range) * seasonalFactor,
                        date: d,
                        raw: item.raw,
                        clean: item.clean,
                        categoryName: item.category,
                        source: item.source,
                        sender: item.sender,
                        card: rng.pick(creditCards),
                        isManual: rng.chance(0.15)
                    )
                }

                if rng.chance(isWeekend ? 0.22 : 0.06) {
                    let ent = rng.pick(entertainmentSpecs)
                    let d = dateOn(monthStart: monthStart, day: day, hour: rng.int(in: 18...21), minute: rng.int(in: 0...55))
                    _ = insertTx(
                        amount: rng.double(in: ent.range) * seasonalFactor,
                        date: d,
                        raw: ent.raw,
                        clean: ent.clean,
                        categoryName: ent.category,
                        source: ent.source,
                        sender: ent.sender,
                        card: sapphire
                    )
                }

                if day == 12 || (day == 25 && rng.chance(0.5)) {
                    let h = rng.pick(healthSpecs)
                    let d = dateOn(monthStart: monthStart, day: day, hour: 15, minute: 30)
                    _ = insertTx(
                        amount: rng.double(in: h.range),
                        date: d,
                        raw: h.raw,
                        clean: h.clean,
                        categoryName: h.category,
                        source: h.source,
                        sender: h.sender,
                        card: sapphire
                    )
                }

                if day == 22 && rng.chance(0.65) {
                    let pc = rng.pick(personalCareSpecs)
                    let d = dateOn(monthStart: monthStart, day: day, hour: 16, minute: 15)
                    _ = insertTx(
                        amount: rng.double(in: pc.range),
                        date: d,
                        raw: pc.raw,
                        clean: pc.clean,
                        categoryName: pc.category,
                        source: pc.source,
                        sender: pc.sender,
                        card: gold
                    )
                }
            }

            // One refund per quarter/couple months
            if offset % 2 == 0 && lastDay >= 16 {
                let refundDate = dateOn(monthStart: monthStart, day: 16, hour: 14, minute: 20)
                _ = insertTx(
                    amount: rng.double(in: 18...62),
                    direction: .refund,
                    date: refundDate,
                    raw: "AMZN MKTP REFUND",
                    clean: "Amazon Refund",
                    categoryName: "Shopping",
                    source: .email,
                    sender: "Amazon",
                    card: sapphire,
                    confidence: 0.96
                )
            }
        }

        // Foreign currency sample + unusual spike in current month for AI testing
        let recentDate = now.addingTimeInterval(-86400 * 2)
        _ = insertTx(
            amount: 24.50,
            currencyCode: "EUR",
            convertedAmount: Decimal(string: "26.64"),
            date: recentDate,
            raw: "BISTRO LUMIERE PARIS",
            clean: "Bistro Lumiere",
            categoryName: "Dining",
            source: .email,
            sender: "N26",
            card: sapphire,
            confidence: 0.91
        )
        let spikeDate = now.addingTimeInterval(-86400 * 3)
        _ = insertTx(
            amount: 342.00,
            date: spikeDate,
            raw: "TST* BALTHAZAR DINNER",
            clean: "Balthazar",
            categoryName: "Dining",
            source: .notification,
            sender: "Amex",
            card: gold,
            confidence: 0.93
        )

        // Ensure a couple of recent days have extra transactions if month just started
        for dayOffset in 1...min(6, max(1, cal.component(.day, from: now) - 1)) {
            let d = cal.date(byAdding: .day, value: -dayOffset, to: now) ?? now
            if cal.isDate(d, equalTo: now, toGranularity: .month) {
                let coffee = rng.pick(coffeeSpecs)
                _ = insertTx(
                    amount: rng.double(in: coffee.range),
                    date: d,
                    raw: coffee.raw,
                    clean: coffee.clean,
                    categoryName: coffee.category,
                    source: coffee.source,
                    sender: coffee.sender,
                    card: sapphire
                )
            }
        }

        // 6. Open Review Items (including a possible duplicate pair for side-by-side compare)
        let existingBase = insertTx(
            amount: 48.60,
            date: now.addingTimeInterval(-3600 * 6),
            raw: "TST* RAMEN NAGI",
            clean: "Ramen Nagi",
            categoryName: "Dining",
            source: .wallet,
            sender: "Apple Wallet",
            card: gold,
            verification: .autoVerified,
            confidence: 0.97
        )
        let dupTx = insertTx(
            amount: 48.60,
            date: now.addingTimeInterval(-3600 * 6 + 90),
            raw: "SQ *RAMEN NAGI PALO",
            clean: "Ramen Nagi",
            categoryName: "Dining",
            source: .notification,
            sender: "Amex",
            card: gold,
            verification: .needsReview,
            confidence: 0.64
        )
        let review1 = ReviewItem(
            reason: .possibleDuplicate,
            detailMessage: "Same amount and merchant within 2 minutes of an Apple Wallet charge.",
            candidateDuplicateID: existingBase.id,
            duplicateScore: 0.91,
            createdAt: now.addingTimeInterval(-3600 * 5),
            transaction: dupTx
        )

        let aiTx = insertTx(
            amount: 27.40,
            date: now.addingTimeInterval(-3600 * 3),
            raw: "SQ *LUNA BAKERY CAFE",
            clean: "Luna Bakery",
            categoryName: "Dining",
            source: .notification,
            sender: "Chase",
            card: sapphire,
            verification: .needsReview,
            confidence: 0.71
        )
        aiTx.isCategoryAISuggested = true
        let review2 = ReviewItem(
            reason: .aiCategoryCheck,
            detailMessage: "Confirm category and merchant name for this new alert.",
            createdAt: now.addingTimeInterval(-3600 * 3),
            transaction: aiTx
        )

        let ambigTx = insertTx(
            amount: 64.99,
            date: now.addingTimeInterval(-3600 * 20),
            raw: "STRIPE* CLOUDTOOLS",
            clean: "CloudTools",
            categoryName: "Shopping",
            source: .email,
            sender: "Stripe",
            card: sapphire,
            verification: .needsReview,
            confidence: 0.58
        )
        let review3 = ReviewItem(
            reason: .verifyAmount,
            detailMessage: "Alert wording looked ambiguous — confirm amount and type.",
            createdAt: now.addingTimeInterval(-3600 * 20),
            transaction: ambigTx
        )
        context.insert(review1)
        context.insert(review2)
        context.insert(review3)

        // Filtered-out sample events so Filtered Out Log is useful
        let filteredSamples: [(sender: String, body: String, reason: String)] = [
            ("Chase", "CHASE: Your verification code is 492811. Do not share.", "otp_code"),
            ("Amex", "Flash offer: Earn 10% back at select dining spots this week.", "promotional")
        ]
        for (idx, sample) in filteredSamples.enumerated() {
            context.insert(
                RawCaptureEvent(
                    idempotencyKey: "mock-filtered-\(idx)-\(UUID().uuidString.prefix(6))",
                    sourceType: .sms,
                    sourceAppOrSender: sample.sender,
                    rawBody: sample.body,
                    receivedAt: now.addingTimeInterval(-Double(idx + 1) * 7200),
                    processingStatus: .filteredOut,
                    filterReason: sample.reason,
                    parserVersion: "mock-v1"
                )
            )
        }

        // 7. Savings Goals + Contributions across recent months
        let currentMonthKey = BudgetCalculations.monthKey(from: now)
        let goal1 = SavingsGoal(
            name: "Emergency Fund",
            targetAmount: 10000,
            currentAmount: 5850,
            autoAllocateAmount: 300,
            autoAllocateDay: 1,
            lastAutoAllocatedMonthKey: currentMonthKey,
            surplusSharePercent: 50,
            sortOrder: 0
        )
        let goal2 = SavingsGoal(
            name: "Japan Trip",
            targetAmount: 3500,
            currentAmount: 1920,
            targetDate: cal.date(byAdding: .month, value: 8, to: now),
            autoAllocateAmount: 150,
            autoAllocateDay: 15,
            lastAutoAllocatedMonthKey: currentMonthKey,
            surplusSharePercent: 30,
            sortOrder: 1
        )
        let goal3 = SavingsGoal(
            name: "New Laptop",
            targetAmount: 1800,
            currentAmount: 940,
            targetDate: cal.date(byAdding: .month, value: 6, to: now),
            surplusSharePercent: 20,
            sortOrder: 2
        )
        context.insert(goal1)
        context.insert(goal2)
        context.insert(goal3)

        for mOffset in stride(from: -5, through: 0, by: 1) {
            if let date = cal.date(byAdding: .month, value: mOffset, to: currentMonthStart) {
                context.insert(
                    SavingsContribution(
                        amount: 300,
                        date: date.addingTimeInterval(3600 * 10),
                        note: "Monthly auto-allocate",
                        isAutoAllocation: true,
                        goal: goal1
                    )
                )
                context.insert(
                    SavingsContribution(
                        amount: 150,
                        date: date.addingTimeInterval(86400 * 14),
                        note: "Trip savings",
                        isAutoAllocation: true,
                        goal: goal2
                    )
                )
                if mOffset % 2 == 0 {
                    context.insert(
                        SavingsContribution(
                            amount: 120,
                            date: date.addingTimeInterval(86400 * 18),
                            note: "Extra deposit",
                            isAutoAllocation: false,
                            goal: goal3
                        )
                    )
                }
            }
        }

        // 8. Recurring Bills & Subscriptions (upcoming within next 2–20 days)
        let recurringSpecs: [(String, Double, RecurrenceFrequency, Int, String)] = [
            ("Internet", 65.00, .monthly, 2, "Bills & Utilities"),
            ("Electric", 112.00, .monthly, 5, "Bills & Utilities"),
            ("Phone Plan", 55.00, .monthly, 9, "Bills & Utilities"),
            ("Spotify", 11.99, .monthly, 14, "Entertainment"),
            ("Cloud Storage", 9.99, .monthly, 19, "Shopping")
        ]
        for (name, amt, freq, daysOut, catName) in recurringSpecs {
            let due = cal.date(byAdding: .day, value: daysOut, to: todayStart) ?? now.addingTimeInterval(Double(daysOut) * 86400)
            let start = cal.date(byAdding: .month, value: -8, to: due) ?? due
            context.insert(
                RecurringExpense(
                    name: name,
                    amount: decimalCurrency(amt),
                    currencyCode: currency,
                    frequency: freq,
                    startDate: start,
                    nextDueDate: due,
                    isActive: true,
                    category: categoriesByName[catName]
                )
            )
        }

        // 9. Trips (one ended trip with charges + one upcoming trip)
        let tripStart = cal.date(byAdding: .day, value: -48, to: todayStart) ?? now
        let tripEnd = cal.date(byAdding: .day, value: -44, to: todayStart) ?? now
        let austinTrip = Trip(
            name: "Austin Weekend",
            startDate: tripStart,
            endDate: tripEnd,
            budgetAmount: 900,
            currencyCode: currency,
            excludeFromMonthlyBudget: false,
            symbolName: "airplane",
            notes: "BBQ, live music, and flights."
        )
        let kyotoTrip = Trip(
            name: "Kyoto Spring",
            startDate: cal.date(byAdding: .day, value: 45, to: todayStart) ?? now,
            endDate: cal.date(byAdding: .day, value: 53, to: todayStart) ?? now,
            budgetAmount: 2400,
            currencyCode: currency,
            excludeFromMonthlyBudget: true,
            symbolName: "tram",
            notes: "Flights and hotels budgeted separately."
        )
        context.insert(austinTrip)
        context.insert(kyotoTrip)

        // Add dedicated travel charges inside Austin Weekend date window
        let tripCharges: [(Int, String, String, Double, String)] = [
            (0, "DELTA AIR LINES", "Delta Airlines", 312.00, "Travel"),
            (1, "FRANKLIN BARBECUE", "Franklin BBQ", 68.50, "Dining"),
            (2, "HOTEL VAN ZANDT", "Hotel Van Zandt", 248.00, "Travel"),
            (3, "UBER *AUSTIN", "Uber", 31.40, "Transportation")
        ]
        for (dayOffset, raw, clean, amt, catName) in tripCharges {
            let d = cal.date(byAdding: .day, value: dayOffset, to: tripStart) ?? tripStart
            _ = insertTx(
                amount: amt,
                date: d.addingTimeInterval(3600 * 14),
                raw: raw,
                clean: clean,
                categoryName: catName,
                source: .wallet,
                sender: "Apple Wallet",
                card: sapphire
            )
        }

        try context.save()
        WidgetSnapshotStore.buildAndSave(container: context.container)

        return SeedSummary(
            transactionCount: txCount,
            monthCount: totalMonths,
            reviewCount: 3,
            goalCount: 3,
            recurringCount: recurringSpecs.count,
            tripCount: 2
        )
    }

    static func clearAllEntities(in context: ModelContext, keepDefaultCategories: Bool = false) throws {
        try context.delete(model: ReviewItem.self)
        try context.delete(model: RawCaptureEvent.self)
        try context.delete(model: Transaction.self)
        try context.delete(model: SavingsContribution.self)
        try context.delete(model: SavingsGoal.self)
        try context.delete(model: RecurringExpense.self)
        try context.delete(model: Trip.self)
        try context.delete(model: BudgetRule.self)
        try context.delete(model: MerchantAlias.self)
        try context.delete(model: CardAccount.self)
        if !keepDefaultCategories {
            try context.delete(model: Category.self)
            UserDefaults.standard.set("", forKey: AppPreferences.pinnedCategoryIDsKey)
        }
        try context.save()

        if !keepDefaultCategories {
            _ = ensureCategories(in: context)
            try context.save()
        }
        WidgetSnapshotStore.buildAndSave(container: context.container)
    }

    private static func ensureCategories(in context: ModelContext) -> [String: Category] {
        let existing = (try? context.fetch(FetchDescriptor<Category>())) ?? []
        var map: [String: Category] = Dictionary(uniqueKeysWithValues: existing.map { ($0.name, $0) })
        for (idx, seed) in Category.defaultSeeds.enumerated() where map[seed.name] == nil {
            let category = Category(
                name: seed.name,
                symbolName: seed.symbol,
                colorToken: seed.color,
                isSystem: true,
                sortOrder: idx
            )
            context.insert(category)
            map[seed.name] = category
        }
        return map
    }

    private static func decimalCurrency(_ value: Double) -> Decimal {
        var raw = Decimal(value)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 2, .bankers)
        return rounded
    }
}
