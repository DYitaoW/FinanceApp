import Foundation
import SwiftData
import UserNotifications

/// 100% on-device local notification manager for customizable budget alerts,
/// dollar spend warnings, upcoming bill reminders, no/low-spend streaks, and weekly recaps.
nonisolated enum LocalAlertManager {
    private static let billPrefix = "kandy.alert.bill."
    private static let weeklyRecapID = "kandy.alert.weeklyRecap"
    private nonisolated(unsafe) static var pendingEvalTask: Task<Void, Never>?

    static func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    @discardableResult
    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Debounced evaluation triggered after data changes when alerts are enabled.
    static func scheduleEvaluation(container: ModelContainer) {
        guard UserDefaults.standard.bool(forKey: AppPreferences.alertsEnabledKey) else { return }
        pendingEvalTask?.cancel()
        pendingEvalTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            await evaluateAndNotify(container: container)
            await syncScheduledReminders(container: container)
        }
    }

    static func evaluateAndNotify(container: ModelContainer) async {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: AppPreferences.alertsEnabledKey) else { return }
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let context = ModelContext(container)
        let homeCurrency = AppPreferences.defaultCurrencyCode
        let period = BudgetCalculations.currentCalendarPeriod()
        let cal = Calendar.current
        let now = Date()

        let periodStart = period.start
        let periodEnd = period.end
        let txDesc = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.occurredAt >= periodStart && $0.occurredAt < periodEnd },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        let transactions = (try? context.fetch(txDesc)) ?? []
        let rules = (try? context.fetch(FetchDescriptor<BudgetRule>())) ?? []
        let recurring = (try? context.fetch(FetchDescriptor<RecurringExpense>())) ?? []

        var totalSpent = Decimal.zero
        var spentByCatID: [UUID: Decimal] = [:]
        var discretionaryByDay: [Date: Decimal] = [:]
        let recurringNames = Trip.normalizedRecurringNames(from: recurring)

        for tx in transactions where tx.isCountedInSpending {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            totalSpent += amt
            for alloc in tx.categoryAllocations(in: homeCurrency) {
                if let catID = alloc.categoryID {
                    spentByCatID[catID, default: .zero] += alloc.amount
                }
            }
            if tx.direction == .purchase && amt > 0 {
                let isFixed = Trip.isExcludedNonTripItem(
                    categoryName: tx.category?.name,
                    merchantName: tx.cleanMerchant,
                    rawMerchant: tx.rawMerchant,
                    note: tx.note,
                    recurringNames: recurringNames
                )
                if !isFixed {
                    let day = cal.startOfDay(for: tx.occurredAt)
                    discretionaryByDay[day, default: .zero] += amt
                }
            }
        }

        // 1) Overall budget threshold %
        let budgetOn = defaults.object(forKey: AppPreferences.alertBudgetThresholdEnabledKey) as? Bool ?? true
        if budgetOn,
           let cap = rules.first(where: \.isOverallCap)?.monthlyLimit,
           cap > 0 {
            let rawPct = defaults.integer(forKey: AppPreferences.alertBudgetThresholdPercentKey)
            let thresholdPct = rawPct > 0 ? rawPct : 80
            let currentPct = BudgetCalculations.rawFraction(totalSpent, of: cap) * 100
            if currentPct >= Double(thresholdPct) {
                let dedupKey = "budget|\(period.key)|\(thresholdPct)"
                if markFiredIfNew(dedupKey) {
                    let spentText = BudgetCalculations.compactCurrency(totalSpent, code: homeCurrency)
                    let capText = BudgetCalculations.compactCurrency(cap, code: homeCurrency)
                    let title = currentPct >= 100 ? "Monthly budget reached" : "Budget \(thresholdPct)% reached"
                    let body = "You've spent \(spentText) of your \(capText) budget in \(period.label)."
                    await postNow(id: "kandy.\(dedupKey)", title: title, body: body)
                }
            }
        }

        // 2) Category budget threshold %
        let catOn = defaults.object(forKey: AppPreferences.alertCategoryThresholdEnabledKey) as? Bool ?? true
        if catOn {
            let rawPct = defaults.integer(forKey: AppPreferences.alertCategoryThresholdPercentKey)
            let thresholdPct = rawPct > 0 ? rawPct : 90
            for rule in rules where !rule.isOverallCap && rule.monthlyLimit > 0 {
                guard let cat = rule.category else { continue }
                let spent = spentByCatID[cat.id] ?? .zero
                let currentPct = BudgetCalculations.rawFraction(spent, of: rule.monthlyLimit) * 100
                if currentPct >= Double(thresholdPct) {
                    let dedupKey = "cat|\(period.key)|\(cat.id.uuidString)|\(thresholdPct)"
                    if markFiredIfNew(dedupKey) {
                        let spentText = BudgetCalculations.compactCurrency(spent, code: homeCurrency)
                        let limText = BudgetCalculations.compactCurrency(rule.monthlyLimit, code: homeCurrency)
                        let title = currentPct >= 100 ? "\(cat.name) budget reached" : "\(cat.name) at \(Int(currentPct.rounded()))%"
                        let body = "Spent \(spentText) of \(limText) this month."
                        await postNow(id: "kandy.\(dedupKey)", title: title, body: body)
                    }
                }
            }
        }

        // 3) Custom dollar spend warning
        let amtOn = defaults.bool(forKey: AppPreferences.alertSpendAmountEnabledKey)
        if amtOn,
           let rawAmt = defaults.string(forKey: AppPreferences.alertSpendAmountValueKey),
           let targetAmt = DecimalParser.parseExactDecimal(rawAmt),
           targetAmt > 0,
           totalSpent >= targetAmt {
            let targetKey = NSDecimalNumber(decimal: targetAmt).stringValue
            let dedupKey = "amount|\(period.key)|\(targetKey)"
            if markFiredIfNew(dedupKey) {
                let spentText = BudgetCalculations.compactCurrency(totalSpent, code: homeCurrency)
                let targetText = BudgetCalculations.compactCurrency(targetAmt, code: homeCurrency)
                await postNow(
                    id: "kandy.\(dedupKey)",
                    title: "Spend reached \(targetText)",
                    body: "Total spending for \(period.label) is now \(spentText)."
                )
            }
        }

        // 4) No / low-spend streak milestone
        let streakOn = defaults.bool(forKey: AppPreferences.alertStreakEnabledKey)
        if streakOn {
            let rawGoal = defaults.integer(forKey: AppPreferences.alertStreakDaysKey)
            let streakGoal = rawGoal > 0 ? rawGoal : 3
            let rawCap = defaults.string(forKey: AppPreferences.alertStreakLowSpendCapKey) ?? "0"
            let dailyCap = max(.zero, DecimalParser.parseExactDecimal(rawCap) ?? .zero)

            let todayStart = cal.startOfDay(for: now)
            var currentStreak = 0
            for offset in 0..<streakGoal {
                guard let day = cal.date(byAdding: .day, value: -offset, to: todayStart) else { break }
                let spent = discretionaryByDay[day] ?? .zero
                if spent <= dailyCap {
                    currentStreak += 1
                } else {
                    break
                }
            }
            if currentStreak >= streakGoal {
                let dayKey = todayStart.formatted(.iso8601.year().month().day())
                let dedupKey = "streak|\(dayKey)|\(streakGoal)"
                if markFiredIfNew(dedupKey) {
                    let kind = dailyCap == 0
                        ? "no-spend"
                        : "low-spend (≤\(BudgetCalculations.compactCurrency(dailyCap, code: homeCurrency))/day)"
                    await postNow(
                        id: "kandy.\(dedupKey)",
                        title: "\(streakGoal)-day \(dailyCap == 0 ? "no-spend" : "low-spend") streak!",
                        body: "Nice work keeping a \(kind) streak going."
                    )
                }
            }
        }
    }

    /// Schedules repeating weekly recap & upcoming recurring bill reminders based on Settings.
    static func syncScheduledReminders(container: ModelContainer) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let managedIDs = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(billPrefix) || $0 == weeklyRecapID }
        if !managedIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: managedIDs)
        }

        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: AppPreferences.alertsEnabledKey) else { return }
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        // Upcoming recurring bill reminders
        let billsOn = defaults.object(forKey: AppPreferences.alertBillReminderEnabledKey) as? Bool ?? true
        if billsOn {
            let rawDays = defaults.integer(forKey: AppPreferences.alertBillReminderDaysKey)
            let daysAhead = rawDays > 0 ? rawDays : 2
            let context = ModelContext(container)
            let active = ((try? context.fetch(FetchDescriptor<RecurringExpense>())) ?? []).filter(\.isActive)
            let cal = Calendar.current
            let now = Date()

            for exp in active.prefix(12) {
                guard let fireDay = cal.date(byAdding: .day, value: -daysAhead, to: exp.nextDueDate) else { continue }
                var comps = cal.dateComponents([.year, .month, .day], from: fireDay)
                comps.hour = 9
                comps.minute = 0
                guard let fireDate = cal.date(from: comps), fireDate > now else { continue }

                let content = UNMutableNotificationContent()
                content.title = "Upcoming bill: \(exp.name)"
                let amt = BudgetCalculations.compactCurrency(exp.amount, code: exp.currencyCode)
                content.body = "\(amt) due in \(daysAhead) \(daysAhead == 1 ? "day" : "days")."
                content.sound = .default

                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let req = UNNotificationRequest(identifier: "\(billPrefix)\(exp.id.uuidString)", content: content, trigger: trigger)
                try? await center.add(req)
            }
        }

        // Weekly recap digest (Sundays at 10:00 AM)
        if defaults.bool(forKey: AppPreferences.alertWeeklyRecapEnabledKey) {
            let content = UNMutableNotificationContent()
            content.title = "Weekly spending recap"
            content.body = "Open Kandy to check this week's pace, streaks, and upcoming bills."
            content.sound = .default

            var comps = DateComponents()
            comps.weekday = 1 // Sunday
            comps.hour = 10
            comps.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            let req = UNNotificationRequest(identifier: weeklyRecapID, content: content, trigger: trigger)
            try? await center.add(req)
        }
    }

    static func sendTestNotification() async {
        let content = UNMutableNotificationContent()
        content.title = "Kandy alerts are working"
        content.body = "Your customizable budget, bill, and streak reminders will show up like this."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.5, repeats: false)
        let req = UNNotificationRequest(identifier: "kandy.alert.test", content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(req)
    }

    private static func postNow(id: String, title: String, body: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(req)
    }

    private static func markFiredIfNew(_ key: String) -> Bool {
        let defaults = UserDefaults.standard
        var existing = (defaults.string(forKey: AppPreferences.alertFiredKeysKey) ?? "")
            .split(separator: ",")
            .map(String.init)
        if existing.contains(key) {
            return false
        }
        existing.append(key)
        if existing.count > 200 {
            existing = Array(existing.suffix(200))
        }
        defaults.set(existing.joined(separator: ","), forKey: AppPreferences.alertFiredKeysKey)
        return true
    }
}
