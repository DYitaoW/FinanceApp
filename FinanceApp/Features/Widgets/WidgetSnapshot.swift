import Foundation
import SwiftData
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Compact, `Codable`, `Sendable` snapshot shared between `FinanceApp` and the
/// `KandyWidgets` extension via the App Group container. Zero cloud calls.
nonisolated struct WidgetSnapshot: Codable, Sendable, Equatable {
    struct DayBar: Identifiable, Codable, Sendable, Equatable {
        let id: String
        let label: String
        let amount: Decimal
        let isToday: Bool
    }

    struct GoalBar: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let current: Decimal
        let target: Decimal
        let progress: Double
    }

    struct BillItem: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let amount: Decimal
        let dueLabel: String
    }

    struct CategoryBar: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let symbolName: String
        let spent: Decimal
        let limit: Decimal
        let progress: Double
    }

    struct TripStatus: Codable, Sendable, Equatable {
        let name: String
        let dayLabel: String
        let spent: Decimal
        let budget: Decimal
        let remaining: Decimal
        let perDayLeft: Decimal?
        let purchaseCount: Int
        let progress: Double
    }

    struct CategorySlice: Identifiable, Codable, Sendable, Equatable {
        let id: String
        let name: String
        let spent: Decimal
        let share: Double
        let colorIndex: Int
    }

    struct CumulativePoint: Identifiable, Codable, Sendable, Equatable {
        var id: Int { day }
        let day: Int
        let cumulative: Decimal
    }

    struct PacingData: Codable, Sendable, Equatable {
        let fraction: Double
        let label: String
        let note: String?
        let curve: [CumulativePoint]
        let periodLabel: String?
        let periodCap: Decimal?
        let periodSpent: Decimal?
        let periodRemaining: Decimal?
        let periodPerDayLeft: Decimal?
        let periodUpcomingBills: Decimal?
        let periodDays: Int?
        let periodCumulative: [CumulativePoint]?
    }

    let updatedAt: Date
    let monthLabel: String
    let priorMonthLabel: String
    let homeCurrency: String
    let cap: Decimal
    let spent: Decimal
    let todaySpent: Decimal
    let todayPurchaseCount: Int
    let upcomingBills: Decimal
    let remaining: Decimal
    let perDayLeft: Decimal?
    let daysRemainingInMonth: Int
    let paceFraction: Double
    let usedFraction: Double
    let priorMonthDeltaPercent: Double?
    let reviewCount: Int
    let hideAmounts: Bool
    let weekDays: [DayBar]
    let topGoals: [GoalBar]
    let upcomingBillsList: [BillItem]
    let pinnedCategories: [CategoryBar]
    let allCategoryBars: [CategoryBar]
    let categorySlices: [CategorySlice]
    let cumulativePoints: [CumulativePoint]
    let daysInMonth: Int
    let activeTrip: TripStatus?
    let defaultPacingModeRaw: String
    let pacingEnabled: Bool
    let pacingOptions: [String: PacingData]

    init(
        updatedAt: Date,
        monthLabel: String,
        priorMonthLabel: String,
        homeCurrency: String,
        cap: Decimal,
        spent: Decimal,
        todaySpent: Decimal,
        todayPurchaseCount: Int,
        upcomingBills: Decimal,
        remaining: Decimal,
        perDayLeft: Decimal?,
        daysRemainingInMonth: Int,
        paceFraction: Double,
        usedFraction: Double,
        priorMonthDeltaPercent: Double?,
        reviewCount: Int,
        hideAmounts: Bool,
        weekDays: [DayBar],
        topGoals: [GoalBar],
        upcomingBillsList: [BillItem],
        pinnedCategories: [CategoryBar],
        allCategoryBars: [CategoryBar],
        categorySlices: [CategorySlice],
        cumulativePoints: [CumulativePoint],
        daysInMonth: Int,
        activeTrip: TripStatus?,
        defaultPacingModeRaw: String = PacingMode.linear.rawValue,
        pacingEnabled: Bool = true,
        pacingOptions: [String: PacingData] = [:]
    ) {
        self.updatedAt = updatedAt
        self.monthLabel = monthLabel
        self.priorMonthLabel = priorMonthLabel
        self.homeCurrency = homeCurrency
        self.cap = cap
        self.spent = spent
        self.todaySpent = todaySpent
        self.todayPurchaseCount = todayPurchaseCount
        self.upcomingBills = upcomingBills
        self.remaining = remaining
        self.perDayLeft = perDayLeft
        self.daysRemainingInMonth = daysRemainingInMonth
        self.paceFraction = paceFraction
        self.usedFraction = usedFraction
        self.priorMonthDeltaPercent = priorMonthDeltaPercent
        self.reviewCount = reviewCount
        self.hideAmounts = hideAmounts
        self.weekDays = weekDays
        self.topGoals = topGoals
        self.upcomingBillsList = upcomingBillsList
        self.pinnedCategories = pinnedCategories
        self.allCategoryBars = allCategoryBars
        self.categorySlices = categorySlices
        self.cumulativePoints = cumulativePoints
        self.daysInMonth = daysInMonth
        self.activeTrip = activeTrip
        self.defaultPacingModeRaw = defaultPacingModeRaw
        self.pacingEnabled = pacingEnabled
        self.pacingOptions = pacingOptions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        monthLabel = try c.decode(String.self, forKey: .monthLabel)
        priorMonthLabel = try c.decodeIfPresent(String.self, forKey: .priorMonthLabel) ?? "Prev"
        homeCurrency = try c.decode(String.self, forKey: .homeCurrency)
        cap = try c.decode(Decimal.self, forKey: .cap)
        spent = try c.decode(Decimal.self, forKey: .spent)
        todaySpent = try c.decode(Decimal.self, forKey: .todaySpent)
        todayPurchaseCount = try c.decode(Int.self, forKey: .todayPurchaseCount)
        upcomingBills = try c.decode(Decimal.self, forKey: .upcomingBills)
        remaining = try c.decode(Decimal.self, forKey: .remaining)
        perDayLeft = try c.decodeIfPresent(Decimal.self, forKey: .perDayLeft)
        daysRemainingInMonth = try c.decodeIfPresent(Int.self, forKey: .daysRemainingInMonth) ?? 1
        paceFraction = try c.decode(Double.self, forKey: .paceFraction)
        usedFraction = try c.decode(Double.self, forKey: .usedFraction)
        priorMonthDeltaPercent = try c.decodeIfPresent(Double.self, forKey: .priorMonthDeltaPercent)
        reviewCount = try c.decode(Int.self, forKey: .reviewCount)
        hideAmounts = try c.decode(Bool.self, forKey: .hideAmounts)
        weekDays = try c.decode([DayBar].self, forKey: .weekDays)
        topGoals = try c.decode([GoalBar].self, forKey: .topGoals)
        upcomingBillsList = try c.decode([BillItem].self, forKey: .upcomingBillsList)
        pinnedCategories = try c.decode([CategoryBar].self, forKey: .pinnedCategories)
        allCategoryBars = try c.decodeIfPresent([CategoryBar].self, forKey: .allCategoryBars) ?? pinnedCategories
        categorySlices = try c.decodeIfPresent([CategorySlice].self, forKey: .categorySlices) ?? []
        cumulativePoints = try c.decodeIfPresent([CumulativePoint].self, forKey: .cumulativePoints) ?? []
        daysInMonth = try c.decodeIfPresent(Int.self, forKey: .daysInMonth) ?? 30
        activeTrip = try c.decodeIfPresent(TripStatus.self, forKey: .activeTrip)
        defaultPacingModeRaw = try c.decodeIfPresent(String.self, forKey: .defaultPacingModeRaw) ?? PacingMode.linear.rawValue
        pacingEnabled = try c.decodeIfPresent(Bool.self, forKey: .pacingEnabled) ?? true
        pacingOptions = try c.decodeIfPresent([String: PacingData].self, forKey: .pacingOptions) ?? [:]
    }

    static let sample = WidgetSnapshot(
        updatedAt: Date(),
        monthLabel: "December",
        priorMonthLabel: "Nov",
        homeCurrency: "USD",
        cap: 2000,
        spent: 1120,
        todaySpent: Decimal(string: "42.50")!,
        todayPurchaseCount: 3,
        upcomingBills: 138,
        remaining: 742,
        perDayLeft: 58,
        daysRemainingInMonth: 12,
        paceFraction: 0.62,
        usedFraction: 0.63,
        priorMonthDeltaPercent: -8,
        reviewCount: 2,
        hideAmounts: false,
        weekDays: [
            .init(id: "mon", label: "M", amount: 65, isToday: false),
            .init(id: "tue", label: "T", amount: 28, isToday: false),
            .init(id: "wed", label: "W", amount: 84, isToday: false),
            .init(id: "thu", label: "T", amount: 42, isToday: true),
            .init(id: "fri", label: "F", amount: 0, isToday: false),
            .init(id: "sat", label: "S", amount: 0, isToday: false),
            .init(id: "sun", label: "S", amount: 0, isToday: false)
        ],
        topGoals: [
            .init(id: UUID(), name: "Japan Trip", current: 3400, target: 5000, progress: 0.68),
            .init(id: UUID(), name: "Emergency", current: 8200, target: 10000, progress: 0.82)
        ],
        upcomingBillsList: [
            .init(id: UUID(), name: "Rent", amount: 1650, dueLabel: "Jan 1"),
            .init(id: UUID(), name: "Spotify", amount: Decimal(string: "11.99")!, dueLabel: "Dec 30")
        ],
        pinnedCategories: [
            .init(id: UUID(), name: "Dining", symbolName: "fork.knife", spent: 190, limit: 400, progress: 0.48),
            .init(id: UUID(), name: "Groceries", symbolName: "cart", spent: 255, limit: 400, progress: 0.64),
            .init(id: UUID(), name: "Coffee", symbolName: "cup.and.saucer", spent: 52, limit: 80, progress: 0.65),
            .init(id: UUID(), name: "Shopping", symbolName: "bag", spent: 105, limit: 200, progress: 0.53)
        ],
        allCategoryBars: [
            .init(id: UUID(), name: "Dining", symbolName: "fork.knife", spent: 190, limit: 400, progress: 0.48),
            .init(id: UUID(), name: "Groceries", symbolName: "cart", spent: 255, limit: 400, progress: 0.64),
            .init(id: UUID(), name: "Coffee", symbolName: "cup.and.saucer", spent: 52, limit: 80, progress: 0.65),
            .init(id: UUID(), name: "Shopping", symbolName: "bag", spent: 105, limit: 200, progress: 0.53)
        ],
        categorySlices: [
            .init(id: "groceries", name: "Groceries", spent: 420, share: 0.37, colorIndex: 0),
            .init(id: "dining", name: "Dining", spent: 260, share: 0.23, colorIndex: 1),
            .init(id: "transit", name: "Transit", spent: 190, share: 0.17, colorIndex: 2),
            .init(id: "other", name: "Other", spent: 250, share: 0.23, colorIndex: 3)
        ],
        cumulativePoints: [
            .init(day: 1, cumulative: 45),
            .init(day: 4, cumulative: 180),
            .init(day: 7, cumulative: 340),
            .init(day: 10, cumulative: 510),
            .init(day: 13, cumulative: 680),
            .init(day: 16, cumulative: 890),
            .init(day: 19, cumulative: 1120)
        ],
        daysInMonth: 31,
        activeTrip: .init(
            name: "Japan Trip",
            dayLabel: "DAY 4 OF 10",
            spent: 658,
            budget: 1500,
            remaining: 842,
            perDayLeft: 140,
            purchaseCount: 18,
            progress: 0.44
        )
    )
}

/// Reads and writes `WidgetSnapshot` to the App Group store (falling back to `.standard`
/// until the App Group entitlement is enabled in Xcode) and triggers `WidgetCenter` reloads
/// only when widget-visible numbers actually change.
nonisolated enum WidgetSnapshotStore {
    static let snapshotKey = "kandy.widget.snapshot.v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: AppEnvironment.appGroupPlaceholder) ?? .standard
    }

    /// Encodes and persists `snapshot` only when its content differs from the last saved
    /// snapshot (ignoring `updatedAt`), avoiding redundant writes and WidgetKit reloads.
    @discardableResult
    static func save(_ snapshot: WidgetSnapshot) -> Bool {
        if let existing = load(), hasSameContent(existing, snapshot) {
            return false
        }
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        defaults.set(data, forKey: snapshotKey)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        return true
    }

    private static func hasSameContent(_ lhs: WidgetSnapshot, _ rhs: WidgetSnapshot) -> Bool {
        lhs.monthLabel == rhs.monthLabel
            && lhs.priorMonthLabel == rhs.priorMonthLabel
            && lhs.homeCurrency == rhs.homeCurrency
            && lhs.cap == rhs.cap
            && lhs.spent == rhs.spent
            && lhs.todaySpent == rhs.todaySpent
            && lhs.todayPurchaseCount == rhs.todayPurchaseCount
            && lhs.upcomingBills == rhs.upcomingBills
            && lhs.remaining == rhs.remaining
            && lhs.perDayLeft == rhs.perDayLeft
            && lhs.daysRemainingInMonth == rhs.daysRemainingInMonth
            && lhs.paceFraction == rhs.paceFraction
            && lhs.usedFraction == rhs.usedFraction
            && lhs.priorMonthDeltaPercent == rhs.priorMonthDeltaPercent
            && lhs.reviewCount == rhs.reviewCount
            && lhs.hideAmounts == rhs.hideAmounts
            && lhs.weekDays == rhs.weekDays
            && lhs.topGoals == rhs.topGoals
            && lhs.upcomingBillsList == rhs.upcomingBillsList
            && lhs.pinnedCategories == rhs.pinnedCategories
            && lhs.allCategoryBars == rhs.allCategoryBars
            && lhs.categorySlices == rhs.categorySlices
            && lhs.cumulativePoints == rhs.cumulativePoints
            && lhs.daysInMonth == rhs.daysInMonth
            && lhs.activeTrip == rhs.activeTrip
            && lhs.defaultPacingModeRaw == rhs.defaultPacingModeRaw
            && lhs.pacingEnabled == rhs.pacingEnabled
            && lhs.pacingOptions == rhs.pacingOptions
    }

    static func load() -> WidgetSnapshot? {
        guard let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    private nonisolated(unsafe) static var pendingBuildTask: Task<Void, Never>?

    /// Rebuilds the App Group widget snapshot off the main thread with a short `80 ms`
    /// debounce so bursts of edits coalesce into a single fast WidgetKit reload.
    static func buildAndSave(container: ModelContainer, now: Date = Date()) {
        pendingBuildTask?.cancel()
        pendingBuildTask = Task.detached(priority: .userInitiated) {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            _ = buildAndSaveOffMain(container: container, now: now)
        }
    }

    /// Cancels any pending debounced rebuild and immediately computes + persists the fresh
    /// widget snapshot. Ideal for background App Intents, Shortcuts, and gallery refreshes.
    @discardableResult
    static func buildAndSaveNow(container: ModelContainer, now: Date = Date()) -> WidgetSnapshot {
        pendingBuildTask?.cancel()
        pendingBuildTask = nil
        return buildAndSaveOffMain(container: container, now: now)
    }

    @discardableResult
    private static func buildAndSaveOffMain(container: ModelContainer, now: Date) -> WidgetSnapshot {
        let context = ModelContext(container)
        let cal = Calendar.current
        var weekCal = cal
        weekCal.firstWeekday = 2

        let appDefaults = UserDefaults.standard
        let homeCurrency = appDefaults.string(forKey: AppPreferences.defaultCurrencyKey)
            ?? Locale.current.currency?.identifier
            ?? "USD"
        let hideAmounts = appDefaults.bool(forKey: AppPreferences.hideWidgetAmountsKey)
        let pinnedRawString = appDefaults.string(forKey: AppPreferences.pinnedCategoryIDsKey) ?? ""
        let pinnedSet = Set(pinnedRawString.split(separator: ",").map(String.init).filter { !$0.isEmpty })
        let defaultPacingModeRaw = appDefaults.string(forKey: AppPreferences.pacingModeKey) ?? PacingMode.linear.rawValue
        let pacingEnabled = appDefaults.object(forKey: AppPreferences.pacingEnabledKey) == nil
            ? true
            : appDefaults.bool(forKey: AppPreferences.pacingEnabledKey)
        let paydayFreqRaw = appDefaults.string(forKey: AppPreferences.paydayFrequencyKey) ?? PaydayFrequency.biweekly.rawValue
        let paydayFreq = PaydayFrequency(rawValue: paydayFreqRaw) ?? .biweekly
        let paydayAnchorTimestamp = appDefaults.double(forKey: AppPreferences.paydayAnchorDateKey)
        let paydayAnchor = paydayAnchorTimestamp > 0 ? Date(timeIntervalSince1970: paydayAnchorTimestamp) : now
        let customPaydayBudget: Decimal? = {
            if let str = appDefaults.string(forKey: AppPreferences.paydayBudgetAmountKey),
               let parsed = DecimalParser.parseExactDecimal(str), parsed > 0 {
                return parsed
            }
            let dbl = appDefaults.double(forKey: AppPreferences.paydayBudgetAmountKey)
            return dbl > 0 ? Decimal(dbl) : nil
        }()

        // Fetch tiny reference tables first so we can bound the Transaction fetch tightly.
        let rules = (try? context.fetch(FetchDescriptor<BudgetRule>())) ?? []
        let goals = (try? context.fetch(FetchDescriptor<SavingsGoal>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        let recurring = (try? context.fetch(FetchDescriptor<RecurringExpense>(sortBy: [SortDescriptor(\.nextDueDate)]))) ?? []
        let trips = (try? context.fetch(FetchDescriptor<Trip>())) ?? []
        let reviews = (try? context.fetch(FetchDescriptor<ReviewItem>(predicate: #Predicate { $0.statusRaw == "open" }))) ?? []

        let period = BudgetCalculations.currentCalendarPeriod(monthOffset: 0, now: now, calendar: cal)
        let monthStartDate = BudgetCalculations.monthStart(for: now, calendar: cal)
        let daysInMonth = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let todayDay = max(1, min(daysInMonth, cal.component(.day, from: now)))
        let todayStart = cal.startOfDay(for: now)
        let weekStart = weekCal.dateInterval(of: .weekOfYear, for: now)?.start ?? todayStart
        let weekEnd = weekCal.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart.addingTimeInterval(7 * 86400)

        let monthPeriods: [Int: BudgetCalculations.BudgetPeriod] = Dictionary(
            uniqueKeysWithValues: (-6 ... -1).map { offset in
                (offset, BudgetCalculations.currentCalendarPeriod(monthOffset: offset, now: now, calendar: cal))
            }
        )
        let priorPeriod = monthPeriods[-1] ?? BudgetCalculations.currentCalendarPeriod(monthOffset: -1, now: now, calendar: cal)
        let paydayCycle = BudgetCalculations.paydayPeriod(offset: 0, frequency: paydayFreq, anchorDate: paydayAnchor, now: now, calendar: cal)
        let activeTripModel = trips.first(where: { $0.isActive(on: now) })

        var fetchStart = min(monthPeriods[-6]?.start ?? priorPeriod.start, weekStart)
        if paydayCycle.start < fetchStart { fetchStart = paydayCycle.start }
        if let tripStart = activeTripModel?.rangeStart, tripStart < fetchStart { fetchStart = tripStart }

        let txDescriptor = FetchDescriptor<Transaction>(
            predicate: #Predicate<Transaction> { tx in
                tx.occurredAt >= fetchStart
            }
        )
        let transactions = (try? context.fetch(txDescriptor)) ?? []

        // Single-pass accumulation across bounded transactions (~1× scan instead of ~45×).
        var spent = Decimal.zero
        var todaySpent = Decimal.zero
        var todayCount = 0
        var spentByCategoryID: [UUID: Decimal] = [:]
        var sliceBuckets: [String: Decimal] = [:]
        var currentMonthDaily = Array(repeating: Decimal.zero, count: todayDay)
        var weekTotals = Array(repeating: Decimal.zero, count: 7)

        var monthDayCounts: [Int: Int] = [:]
        var monthDailyByOffset: [Int: [Decimal]] = [:]
        for offset in -6 ... -1 {
            let pDays = cal.range(of: .day, in: .month, for: monthPeriods[offset]!.start)?.count ?? 30
            monthDayCounts[offset] = pDays
            monthDailyByOffset[offset] = Array(repeating: Decimal.zero, count: pDays)
        }
        var monthTotalsByOffset: [Int: Decimal] = [:]

        let paydayDays = max(2, cal.dateComponents([.day], from: paydayCycle.start, to: paydayCycle.end).day ?? 14)
        let paydayElapsed = max(1, min(paydayDays, (cal.dateComponents([.day], from: paydayCycle.start, to: todayStart).day ?? 0) + 1))
        var paydayDaily = Array(repeating: Decimal.zero, count: paydayElapsed)
        var paydaySpent = Decimal.zero

        let recurringNames = Trip.normalizedRecurringNames(from: recurring)
        var tripSpent = Decimal.zero
        var tripCount = 0

        for tx in transactions where tx.isCountedInSpending {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            let txDate = tx.occurredAt

            if txDate >= period.start && txDate < period.end {
                spent += amt
                for alloc in tx.categoryAllocations(in: homeCurrency) {
                    if let catID = alloc.categoryID {
                        spentByCategoryID[catID, default: .zero] += alloc.amount
                    }
                    sliceBuckets[alloc.categoryName, default: .zero] += alloc.amount
                }
                let day = cal.component(.day, from: txDate)
                if day >= 1 && day <= todayDay {
                    currentMonthDaily[day - 1] += amt
                }
                if cal.isDate(txDate, inSameDayAs: now) {
                    todaySpent += amt
                    todayCount += 1
                }
            } else {
                for offset in -6 ... -1 {
                    let p = monthPeriods[offset]!
                    if txDate >= p.start && txDate < p.end {
                        monthTotalsByOffset[offset, default: .zero] += amt
                        let d = cal.component(.day, from: txDate)
                        let pDays = monthDayCounts[offset] ?? 30
                        if d >= 1 && d <= pDays {
                            monthDailyByOffset[offset]?[d - 1] += amt
                        }
                        break
                    }
                }
            }

            if txDate >= weekStart && txDate < weekEnd {
                let offset = weekCal.dateComponents([.day], from: weekStart, to: weekCal.startOfDay(for: txDate)).day ?? -1
                if offset >= 0 && offset < 7 {
                    weekTotals[offset] += amt
                }
            }

            if txDate >= paydayCycle.start && txDate < paydayCycle.end {
                paydaySpent += amt
                let idx = cal.dateComponents([.day], from: paydayCycle.start, to: cal.startOfDay(for: txDate)).day ?? -1
                if idx >= 0 && idx < paydayElapsed {
                    paydayDaily[idx] += amt
                }
            }

            if let trip = activeTripModel, trip.includesTransaction(tx, recurringNames: recurringNames) {
                tripSpent += amt
                tripCount += 1
            }
        }

        let cap = rules.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
        let billsRule = rules.first { !$0.isOverallCap && $0.category?.name == "Bills & Utilities" }
        let billsSpent: Decimal = billsRule?.category.map { spentByCategoryID[$0.id] ?? .zero } ?? .zero
        let recSplit = BudgetCalculations.upcomingRecurringSplit(
            expenses: recurring,
            in: period,
            homeCurrency: homeCurrency,
            billsCategoryID: billsRule?.category?.id,
            now: now
        )
        let upcomingBills = BudgetCalculations.remainingBillsReserve(
            billsSpent: billsSpent,
            billsBudget: billsRule?.monthlyLimit ?? .zero,
            upcomingRecurringBills: recSplit.billsUpcoming,
            upcomingOtherRecurring: recSplit.otherUpcoming
        )
        let remaining = cap > 0 ? cap - spent - upcomingBills : .zero
        let perDay = cap > 0 ? BudgetCalculations.estimatedPerDayLeft(flexibleLeft: remaining, daysRemaining: period.daysRemaining) : nil
        let usedFraction = cap > 0 ? BudgetCalculations.rawFraction(spent + upcomingBills, of: cap) : 0

        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        let weekDays: [WidgetSnapshot.DayBar] = (0..<7).map { offset in
            let day = weekCal.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
            return WidgetSnapshot.DayBar(
                id: "d-\(offset)",
                label: letters[offset],
                amount: max(.zero, weekTotals[offset]),
                isToday: weekCal.isDate(day, inSameDayAs: now)
            )
        }

        let topGoals = goals.filter { !$0.isReached }.prefix(2).map {
            WidgetSnapshot.GoalBar(id: $0.id, name: $0.name, current: $0.currentAmount, target: $0.targetAmount, progress: $0.progressFraction)
        }

        let upcomingBillsList = BudgetCalculations.upcomingRecurringItems(expenses: recurring, limit: 3, daysAhead: 30, now: now).map {
            WidgetSnapshot.BillItem(
                id: $0.id,
                name: $0.name,
                amount: $0.amount,
                dueLabel: $0.nextDueDate.formatted(.dateTime.month(.abbreviated).day())
            )
        }

        let pinnedRules = rules
            .filter { !$0.isOverallCap && $0.category != nil && pinnedSet.contains($0.category!.id.uuidString) }
            .sorted { ($0.category?.sortOrder ?? 99) < ($1.category?.sortOrder ?? 99) }
        let fallbackRules = rules
            .filter { !$0.isOverallCap && $0.category != nil }
            .sorted {
                let lHas = $0.monthlyLimit > 0
                let rHas = $1.monthlyLimit > 0
                if lHas != rHas { return lHas }
                return ($0.category?.sortOrder ?? 99) < ($1.category?.sortOrder ?? 99)
            }
        let chosenRules = (pinnedRules.isEmpty ? fallbackRules : pinnedRules).prefix(6)
        let pinnedCategories: [WidgetSnapshot.CategoryBar] = chosenRules.compactMap { rule in
            guard let cat = rule.category else { return nil }
            let catSpent = spentByCategoryID[cat.id] ?? .zero
            return WidgetSnapshot.CategoryBar(
                id: cat.id,
                name: cat.name,
                symbolName: cat.symbolName,
                spent: catSpent,
                limit: rule.monthlyLimit,
                progress: BudgetCalculations.ratio(catSpent, of: rule.monthlyLimit)
            )
        }

        let activeTrip: WidgetSnapshot.TripStatus? = activeTripModel.map { trip in
            let dayNum = max(1, (cal.dateComponents([.day], from: trip.rangeStart, to: todayStart).day ?? 0) + 1)
            let daysLeft = max(1, cal.dateComponents([.day], from: todayStart, to: trip.rangeEndExclusive).day ?? 1)
            let left = trip.budgetAmount > 0 ? trip.budgetAmount - tripSpent : .zero
            let perDayTrip = trip.budgetAmount > 0 ? BudgetCalculations.estimatedPerDayLeft(flexibleLeft: left, daysRemaining: daysLeft) : nil
            return WidgetSnapshot.TripStatus(
                name: trip.name,
                dayLabel: "DAY \(dayNum) OF \(trip.dayCount)",
                spent: tripSpent,
                budget: trip.budgetAmount,
                remaining: left,
                perDayLeft: perDayTrip,
                purchaseCount: tripCount,
                progress: trip.budgetAmount > 0 ? BudgetCalculations.ratio(tripSpent, of: trip.budgetAmount) : 0
            )
        }

        let allCategoryBars: [WidgetSnapshot.CategoryBar] = rules
            .filter { !$0.isOverallCap && $0.category != nil }
            .sorted { ($0.category?.sortOrder ?? 99) < ($1.category?.sortOrder ?? 99) }
            .compactMap { rule in
                guard let cat = rule.category else { return nil }
                let catSpent = spentByCategoryID[cat.id] ?? .zero
                return WidgetSnapshot.CategoryBar(
                    id: cat.id,
                    name: cat.name,
                    symbolName: cat.symbolName,
                    spent: catSpent,
                    limit: rule.monthlyLimit,
                    progress: rule.monthlyLimit > 0 ? BudgetCalculations.ratio(catSpent, of: rule.monthlyLimit) : 0
                )
            }

        let positiveBuckets = sliceBuckets.filter { $0.value > 0 }.sorted { $0.value > $1.value }
        let sliceSum = positiveBuckets.reduce(Decimal.zero) { $0 + $1.value }
        var categorySlices: [WidgetSnapshot.CategorySlice] = []
        if sliceSum > 0 {
            let head = Array(positiveBuckets.prefix(4))
            for (idx, item) in head.enumerated() {
                categorySlices.append(.init(
                    id: item.key.lowercased(),
                    name: item.key,
                    spent: item.value,
                    share: NSDecimalNumber(decimal: item.value / sliceSum).doubleValue,
                    colorIndex: idx
                ))
            }
            if positiveBuckets.count > 4 {
                let tailSum = positiveBuckets.dropFirst(4).reduce(Decimal.zero) { $0 + $1.value }
                if tailSum > 0 {
                    categorySlices.append(.init(
                        id: "more-other",
                        name: "Other",
                        spent: tailSum,
                        share: NSDecimalNumber(decimal: tailSum / sliceSum).doubleValue,
                        colorIndex: 4
                    ))
                }
            }
        }

        var running = Decimal.zero
        let cumulativePoints: [WidgetSnapshot.CumulativePoint] = (1...todayDay).map { day in
            running += currentMonthDaily[day - 1]
            return .init(day: day, cumulative: max(.zero, running))
        }

        let priorSpent = monthTotalsByOffset[-1] ?? .zero
        let priorDeltaPercent: Double? = priorSpent > 0
            ? NSDecimalNumber(decimal: ((spent - priorSpent) / priorSpent) * 100).doubleValue
            : nil
        let priorMonthLabel = priorPeriod.start.formatted(.dateTime.month(.abbreviated))

        // Build curves & pacing fractions directly from the pre-accumulated arrays (zero extra scans).
        func buildLinearCurve(totalDays: Int, target: Decimal, startValue: Decimal = .zero) -> [WidgetSnapshot.CumulativePoint] {
            guard target > 0, totalDays >= 2 else { return [] }
            let span = target - startValue
            let step = max(1, totalDays / 6)
            var days = Array(stride(from: 1, through: totalDays, by: step))
            if days.last != totalDays { days.append(totalDays) }
            return days.map { day in
                let ratio = Double(day - 1) / Double(totalDays - 1)
                return .init(day: day, cumulative: startValue + span * Decimal(ratio))
            }
        }

        func cumulativeCurve(from daily: [Decimal], paddedTo totalDays: Int) -> [WidgetSnapshot.CumulativePoint] {
            var sum = Decimal.zero
            return (1...totalDays).map { d in
                if d <= daily.count { sum += daily[d - 1] }
                return .init(day: d, cumulative: max(.zero, sum))
            }
        }

        let prevMonthCurve = cumulativeCurve(from: monthDailyByOffset[-1] ?? [], paddedTo: daysInMonth)
        let histCurves = (-6 ... -1).compactMap { offset -> [WidgetSnapshot.CumulativePoint]? in
            guard (monthTotalsByOffset[offset] ?? .zero) > 0 else { return nil }
            return cumulativeCurve(from: monthDailyByOffset[offset] ?? [], paddedTo: daysInMonth)
        }
        let historicalCurve: [WidgetSnapshot.CumulativePoint] = {
            guard !histCurves.isEmpty else { return buildLinearCurve(totalDays: daysInMonth, target: cap) }
            return (1...daysInMonth).map { day in
                let total = histCurves.reduce(Decimal.zero) { partial, c in
                    partial + (c.indices.contains(day - 1) ? c[day - 1].cumulative : .zero)
                }
                return .init(day: day, cumulative: total / Decimal(histCurves.count))
            }
        }()

        let monthBillsTotal = billsSpent + upcomingBills
        let linearFrac = max(0, min(1, Double(todayDay) / Double(max(1, daysInMonth))))

        var weekendTotalW = 0.0
        var weekendElapsedW = 0.0
        var runningW = 0.0
        let weekendWeights: [Double] = (1...daysInMonth).map { d in
            guard let date = cal.date(byAdding: .day, value: d - 1, to: monthStartDate) else { return 1.0 }
            let wd = cal.component(.weekday, from: date)
            let w = (wd == 1 || wd == 6 || wd == 7) ? 1.4 : 1.0
            weekendTotalW += w
            if d <= todayDay { weekendElapsedW += w }
            return w
        }
        let weekendFrac = weekendTotalW > 0 ? max(0, min(1, weekendElapsedW / weekendTotalW)) : linearFrac
        let weekendCurve: [WidgetSnapshot.CumulativePoint] = {
            guard cap > 0, weekendTotalW > 0 else { return [] }
            return (1...daysInMonth).map { d in
                runningW += weekendWeights[d - 1]
                return .init(day: d, cumulative: cap * Decimal(runningW / weekendTotalW))
            }
        }()

        let frontLoadedFrac: Double = {
            guard cap > 0, monthBillsTotal > 0 else { return linearFrac }
            let billsShare = min(1.0, max(0.0, NSDecimalNumber(decimal: monthBillsTotal / cap).doubleValue))
            return max(0, min(1, billsShare + max(0.0, 1.0 - billsShare) * linearFrac))
        }()

        let prevPace: (fraction: Double, label: String, note: String?) = {
            guard priorSpent > 0 else {
                return (linearFrac, "Today", "No last month data · linear")
            }
            let prevDays = monthDayCounts[-1] ?? 30
            let cutoffDay = min(todayDay, prevDays)
            let prevToDate = (prevMonthCurve.indices.contains(cutoffDay - 1) ? prevMonthCurve[cutoffDay - 1].cumulative : .zero)
            let denom = cap > 0 ? cap : priorSpent
            let frac = max(0, min(1, NSDecimalNumber(decimal: prevToDate / denom).doubleValue))
            return (frac, PacingMode.previousMonth.tickLabel, "Last month: \(BudgetCalculations.compactCurrency(prevToDate, code: homeCurrency)) by day \(cutoffDay)")
        }()

        let histPace: (fraction: Double, label: String, note: String?) = {
            var fracs: [Double] = []
            var toDates: [Decimal] = []
            for offset in -6 ... -1 {
                guard let total = monthTotalsByOffset[offset], total > 0, let daily = monthDailyByOffset[offset] else { continue }
                let cutoffDay = min(todayDay, daily.count)
                let toDate = daily.prefix(cutoffDay).reduce(Decimal.zero, +)
                fracs.append(max(0, min(1, NSDecimalNumber(decimal: toDate / total).doubleValue)))
                toDates.append(toDate)
            }
            guard !fracs.isEmpty else {
                return (linearFrac, "Today", "No history yet · linear")
            }
            let avgFrac = max(0, min(1, fracs.reduce(0, +) / Double(fracs.count)))
            var avgAmt = toDates.reduce(Decimal.zero, +) / Decimal(toDates.count)
            var rounded = Decimal()
            NSDecimalRound(&rounded, &avgAmt, 0, .plain)
            return (avgFrac, PacingMode.historical.tickLabel, "Avg by day \(todayDay): \(BudgetCalculations.compactCurrency(rounded, code: homeCurrency)) (\(fracs.count) mo)")
        }()

        let effectivePaydayBudget: Decimal? = {
            if let customPaydayBudget, customPaydayBudget > 0 { return customPaydayBudget }
            guard cap > 0 else { return nil }
            var raw = cap * Decimal(paydayDays) / Decimal(max(1, daysInMonth))
            var rounded = Decimal()
            NSDecimalRound(&rounded, &raw, 0, .plain)
            return rounded
        }()

        let paydayCurve = cumulativeCurve(from: paydayDaily, paddedTo: paydayElapsed)

        var pacingOptions: [String: WidgetSnapshot.PacingData] = [:]
        pacingOptions[PacingMode.linear.rawValue] = .init(
            fraction: linearFrac,
            label: PacingMode.linear.tickLabel,
            note: nil,
            curve: buildLinearCurve(totalDays: daysInMonth, target: cap),
            periodLabel: nil, periodCap: nil, periodSpent: nil, periodRemaining: nil, periodPerDayLeft: nil, periodUpcomingBills: nil, periodDays: nil, periodCumulative: nil
        )
        pacingOptions[PacingMode.frontLoaded.rawValue] = .init(
            fraction: frontLoadedFrac,
            label: PacingMode.frontLoaded.tickLabel,
            note: (cap > 0 && monthBillsTotal > 0) ? "Bills-first target" : nil,
            curve: buildLinearCurve(totalDays: daysInMonth, target: cap, startValue: min(cap, monthBillsTotal)),
            periodLabel: nil, periodCap: nil, periodSpent: nil, periodRemaining: nil, periodPerDayLeft: nil, periodUpcomingBills: nil, periodDays: nil, periodCumulative: nil
        )
        pacingOptions[PacingMode.weekendWeighted.rawValue] = .init(
            fraction: weekendFrac,
            label: PacingMode.weekendWeighted.tickLabel,
            note: "Weekend-weighted pace",
            curve: weekendCurve,
            periodLabel: nil, periodCap: nil, periodSpent: nil, periodRemaining: nil, periodPerDayLeft: nil, periodUpcomingBills: nil, periodDays: nil, periodCumulative: nil
        )
        pacingOptions[PacingMode.previousMonth.rawValue] = .init(
            fraction: prevPace.fraction,
            label: prevPace.label,
            note: prevPace.note,
            curve: prevMonthCurve.isEmpty ? buildLinearCurve(totalDays: daysInMonth, target: cap) : prevMonthCurve,
            periodLabel: nil, periodCap: nil, periodSpent: nil, periodRemaining: nil, periodPerDayLeft: nil, periodUpcomingBills: nil, periodDays: nil, periodCumulative: nil
        )
        pacingOptions[PacingMode.historical.rawValue] = .init(
            fraction: histPace.fraction,
            label: histPace.label,
            note: histPace.note,
            curve: historicalCurve,
            periodLabel: nil, periodCap: nil, periodSpent: nil, periodRemaining: nil, periodPerDayLeft: nil, periodUpcomingBills: nil, periodDays: nil, periodCumulative: nil
        )
        if let pBudget = effectivePaydayBudget {
            let pRemaining = pBudget - paydaySpent
            let pPerDay = BudgetCalculations.estimatedPerDayLeft(flexibleLeft: pRemaining, daysRemaining: paydayCycle.daysRemaining)
            pacingOptions[PacingMode.payday.rawValue] = .init(
                fraction: paydayCycle.paceFraction ?? 0,
                label: "Payday",
                note: nil,
                curve: buildLinearCurve(totalDays: paydayDays, target: pBudget),
                periodLabel: paydayCycle.label,
                periodCap: pBudget,
                periodSpent: paydaySpent,
                periodRemaining: pRemaining,
                periodPerDayLeft: pPerDay,
                periodUpcomingBills: .zero,
                periodDays: paydayDays,
                periodCumulative: paydayCurve
            )
        } else {
            pacingOptions[PacingMode.payday.rawValue] = .init(
                fraction: linearFrac,
                label: "Payday",
                note: nil,
                curve: buildLinearCurve(totalDays: daysInMonth, target: cap),
                periodLabel: nil, periodCap: nil, periodSpent: nil, periodRemaining: nil, periodPerDayLeft: nil, periodUpcomingBills: nil, periodDays: nil, periodCumulative: nil
            )
        }

        let snapshot = WidgetSnapshot(
            updatedAt: now,
            monthLabel: period.label,
            priorMonthLabel: priorMonthLabel,
            homeCurrency: homeCurrency.uppercased(),
            cap: cap,
            spent: spent,
            todaySpent: max(.zero, todaySpent),
            todayPurchaseCount: todayCount,
            upcomingBills: upcomingBills,
            remaining: remaining,
            perDayLeft: perDay,
            daysRemainingInMonth: period.daysRemaining ?? 1,
            paceFraction: period.paceFraction ?? 0,
            usedFraction: usedFraction,
            priorMonthDeltaPercent: priorDeltaPercent,
            reviewCount: ReviewItem.visibleOpenItems(from: reviews).count,
            hideAmounts: hideAmounts,
            weekDays: weekDays,
            topGoals: topGoals,
            upcomingBillsList: upcomingBillsList,
            pinnedCategories: pinnedCategories,
            allCategoryBars: allCategoryBars,
            categorySlices: categorySlices,
            cumulativePoints: cumulativePoints,
            daysInMonth: daysInMonth,
            activeTrip: activeTrip,
            defaultPacingModeRaw: defaultPacingModeRaw,
            pacingEnabled: pacingEnabled,
            pacingOptions: pacingOptions
        )
        save(snapshot)
        return snapshot
    }
}
