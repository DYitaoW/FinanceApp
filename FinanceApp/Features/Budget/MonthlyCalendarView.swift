import Foundation
import SwiftData
import SwiftUI

/// Full-month interactive Calendar subpage opened from Home's calendar card.
/// Shows daily spend totals, subtle heat shading, recurring bill due markers,
/// payday indicators, and an inline daily transaction & bill breakdown below.
struct MonthlyCalendarView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.pacingEnabledKey) private var pacingEnabled: Bool = true
    @AppStorage(AppPreferences.pacingModeKey) private var pacingModeRaw: String = PacingMode.linear.rawValue
    @AppStorage(AppPreferences.paydayEnabledKey) private var paydayEnabled: Bool = false
    @AppStorage(AppPreferences.paydayFrequencyKey) private var paydayFrequencyRaw: String = PaydayFrequency.biweekly.rawValue
    @AppStorage(AppPreferences.paydayAnchorDateKey) private var paydayAnchorTimestamp: Double = Date().timeIntervalSince1970
    @AppStorage(AppPreferences.calendarLowThresholdPercentKey) private var lowThresholdPercent: Int = 50
    @AppStorage(AppPreferences.calendarHighThresholdPercentKey) private var highThresholdPercent: Int = 115
    @AppStorage(AppPreferences.calendarLowColorKey) private var lowColorRaw: String = CalendarColorOption.sage.rawValue
    @AppStorage(AppPreferences.calendarMidColorKey) private var midColorRaw: String = CalendarColorOption.yellow.rawValue
    @AppStorage(AppPreferences.calendarHighColorKey) private var highColorRaw: String = CalendarColorOption.red.rawValue
    @AppStorage(AppPreferences.calendarTodayColorKey) private var todayColorRaw: String = CalendarColorOption.blue.rawValue

    @State private var allTransactions: [Transaction] = []
    @State private var priorMonthDailyMean: Decimal? = nil
    @State private var overallBudgetMonthly: Decimal = .zero
    @State private var recurringExpenses: [RecurringExpense] = []
    @State private var isLoading: Bool = true

    @State private var monthOffset: Int = 0
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: Date())
    @State private var showingAddExpense: Bool = false
    @State private var showingCalendarSettings: Bool = false

    private var lowZoneColor: Color { CalendarColorOption.resolve(lowColorRaw, fallback: .sage).color }
    private var midZoneColor: Color { CalendarColorOption.resolve(midColorRaw, fallback: .yellow).color }
    private var highZoneColor: Color { CalendarColorOption.resolve(highColorRaw, fallback: .red).color }
    private var todayAccentColor: Color { CalendarColorOption.resolve(todayColorRaw, fallback: .blue).color }

    private enum DaySpendTier {
        case low
        case moderate
        case high
    }

    private func tierColor(_ tier: DaySpendTier) -> Color {
        switch tier {
        case .low: lowZoneColor
        case .moderate: midZoneColor
        case .high: highZoneColor
        }
    }

    private func tierTint(_ tier: DaySpendTier) -> Color {
        switch tier {
        case .low: lowZoneColor.opacity(0.16)
        case .moderate: midZoneColor.opacity(0.22)
        case .high: highZoneColor.opacity(0.18)
        }
    }

    private func tierBorder(_ tier: DaySpendTier) -> Color {
        switch tier {
        case .low: lowZoneColor.opacity(0.42)
        case .moderate: midZoneColor.opacity(0.55)
        case .high: highZoneColor.opacity(0.52)
        }
    }

    private func tierLabel(_ tier: DaySpendTier) -> String {
        switch tier {
        case .low: "< \(lowThresholdPercent)% avg"
        case .moderate: "\(lowThresholdPercent)–\(highThresholdPercent)% avg"
        case .high: "> \(highThresholdPercent)% avg"
        }
    }

    private let weekdayLabels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private var mondayCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.timeZone = Calendar.current.timeZone
        return cal
    }

    private var todayStart: Date {
        mondayCalendar.startOfDay(for: Date())
    }

    private var activePeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: monthOffset)
    }

    private var priorPeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.currentCalendarPeriod(monthOffset: monthOffset - 1)
    }

    /// Daily spending baseline for the displayed month:
    /// prefers the previous month's average spend/day; falls back to monthly budget ÷ days in month.
    private var dailyBaseline: (amount: Decimal, sourceLabel: String)? {
        if let priorMean = priorMonthDailyMean, priorMean > 0 {
            let shortPrev = priorPeriod.start.formatted(.dateTime.month(.abbreviated))
            return (priorMean, "\(shortPrev) avg")
        }
        if overallBudgetMonthly > 0 {
            let days = max(1, mondayCalendar.range(of: .day, in: .month, for: activePeriod.start)?.count ?? 30)
            return (overallBudgetMonthly / Decimal(days), "budget avg")
        }
        return nil
    }

    private func spendTier(for spend: Decimal) -> DaySpendTier? {
        guard let baseline = dailyBaseline, baseline.amount > 0 else { return nil }
        let ratio = NSDecimalNumber(decimal: spend / baseline.amount).doubleValue
        let low = Double(lowThresholdPercent) / 100.0
        let high = Double(highThresholdPercent) / 100.0
        if ratio < low { return .low }
        if ratio <= high { return .moderate }
        return .high
    }

    private var isPaydayActive: Bool {
        let mode = PacingMode(rawValue: pacingModeRaw) ?? (paydayEnabled ? .payday : .linear)
        return pacingEnabled && mode == .payday
    }

    private var paydayDays: Set<Int> {
        guard isPaydayActive else { return [] }
        let cal = mondayCalendar
        guard let range = cal.range(of: .day, in: .month, for: activePeriod.start) else { return [] }
        let freq = PaydayFrequency(rawValue: paydayFrequencyRaw) ?? .biweekly
        let fracs = BudgetCalculations.paydayFractions(
            in: activePeriod,
            frequency: freq,
            anchorDate: Date(timeIntervalSince1970: paydayAnchorTimestamp)
        )
        let totalDays = max(1, range.count)
        return Set(fracs.map { max(1, min(totalDays, Int(($0 * Double(totalDays)).rounded(.up)))) })
    }

    private var monthGridCells: [Date?] {
        let cal = mondayCalendar
        guard let range = cal.range(of: .day, in: .month, for: activePeriod.start) else { return [] }
        let firstWeekday = cal.component(.weekday, from: activePeriod.start)
        let leadingBlanks = (firstWeekday + 5) % 7
        var cells: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for dayOffset in 0..<range.count {
            cells.append(cal.date(byAdding: .day, value: dayOffset, to: activePeriod.start))
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    private var spendByDay: [Date: Decimal] {
        let cal = mondayCalendar
        var map: [Date: Decimal] = [:]
        for tx in allTransactions where tx.isCountedInSpending && tx.occurredAt >= activePeriod.start && tx.occurredAt < activePeriod.end {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            let day = cal.startOfDay(for: tx.occurredAt)
            map[day, default: .zero] += amt
        }
        return map
    }

    private var monthTotalSpend: Decimal {
        spendByDay.values.reduce(Decimal.zero, +)
    }

    /// Projects every active recurring bill forward AND backward across the displayed month
    /// so past days and previous months show their bill due markers as well.
    private var billsByDay: [Int: [RecurringExpense]] {
        let cal = mondayCalendar
        var map: [Int: [RecurringExpense]] = [:]
        let periodStart = activePeriod.start
        let periodEnd = activePeriod.end
        let freqLimit = 120

        for exp in recurringExpenses where exp.isActive {
            let freq = exp.frequency
            var occurrences: [Date] = []

            // Walk forward from nextDueDate while before periodEnd
            var cursor = exp.nextDueDate
            var steps = 0
            while cursor < periodEnd && steps < freqLimit {
                if cursor >= periodStart {
                    occurrences.append(cursor)
                }
                let next = freq.nextDate(after: cursor, calendar: cal)
                if next <= cursor { break }
                cursor = next
                steps += 1
            }

            // Walk backward from previous occurrence of nextDueDate down to periodStart
            var back = freq.previousDate(before: exp.nextDueDate, calendar: cal)
            steps = 0
            while back >= periodStart && steps < freqLimit {
                if back < periodEnd {
                    occurrences.append(back)
                }
                let prev = freq.previousDate(before: back, calendar: cal)
                if prev >= back { break }
                back = prev
                steps += 1
            }

            var seenDays = Set<Int>()
            for date in occurrences {
                let d = cal.component(.day, from: date)
                if seenDays.insert(d).inserted {
                    map[d, default: []].append(exp)
                }
            }
        }
        return map
    }

    private var selectedDayTransactions: [Transaction] {
        let cal = mondayCalendar
        return allTransactions.filter {
            $0.verificationState != .mergedArchive
                && $0.verificationState != .discarded
                && cal.isDate($0.occurredAt, inSameDayAs: selectedDay)
        }
    }

    private var selectedDayBills: [RecurringExpense] {
        let cal = mondayCalendar
        guard selectedDay >= activePeriod.start && selectedDay < activePeriod.end else { return [] }
        return billsByDay[cal.component(.day, from: selectedDay)] ?? []
    }

    private var selectedDayTotal: Decimal {
        selectedDayTransactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending, let amt = tx.signedSpendingAmount(in: homeCurrency) else { return partial }
            return partial + amt
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Month header + totals
                HStack(alignment: .center, spacing: 10) {
                    InlineMonthSwitcher(
                        label: activePeriod.label,
                        canGoNext: true,
                        onPrevious: { shiftMonth(by: -1) },
                        onNext: { shiftMonth(by: 1) }
                    )

                    Spacer()

                    if monthOffset != 0 {
                        Button("Today") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                monthOffset = 0
                                selectedDay = todayStart
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppColor.sageTint, in: Capsule())
                        .buttonStyle(.plain)
                    }
                }

                // Full month calendar card
                if isLoading {
                    SkeletonCard(chartHeight: 280, rows: 0)
                    SkeletonCard(chartHeight: nil, rows: 3)
                } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(BudgetCalculations.compactCurrency(monthTotalSpend, code: homeCurrency)) spent")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)

                        Spacer()

                        if let baseline = dailyBaseline {
                            Text("vs \(baseline.sourceLabel) \(BudgetCalculations.compactCurrency(baseline.amount, code: homeCurrency))/day")
                                .font(.caption2.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                    }
                    .padding(.horizontal, 4)

                    // Weekday row
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                        ForEach(weekdayLabels, id: \.self) { label in
                            Text(label.uppercased())
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(AppColor.inkTertiary)
                                .frame(maxWidth: .infinity)
                        }
                    }

                    // Month grid cells
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                        ForEach(Array(monthGridCells.enumerated()), id: \.offset) { _, maybeDate in
                            if let day = maybeDate {
                                calendarDayCell(day)
                            } else {
                                Color.clear.frame(height: 52)
                            }
                        }
                    }
                }
                .padding(14)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                // Selected day detail panel
                selectedDaySection
                }
            }
            .padding(AppMetrics.screenMargin)
            .animation(.easeOut(duration: 0.2), value: isLoading)
        }
        .background(AppColor.canvas)
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingCalendarSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .accessibilityLabel("Calendar color and threshold settings")
            }
        }
        .task(id: monthOffset) {
            await loadMonth()
        }
        .sheet(isPresented: $showingAddExpense, onDismiss: {
            Task { await loadMonth() }
        }) {
            AddExpenseSheet(defaultDate: selectedDay, homeCurrency: homeCurrency)
        }
        .sheet(isPresented: $showingCalendarSettings) {
            CalendarSettingsSheet()
        }
    }

    private func loadMonth() async {
        isLoading = true
        try? await Task.sleep(for: .milliseconds(35))
        guard !Task.isCancelled else { return }

        let period = activePeriod
        let prev = priorPeriod
        let fetchStart = prev.start
        let fetchEnd = period.end
        let currency = homeCurrency
        let txDesc = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.occurredAt >= fetchStart && $0.occurredAt < fetchEnd },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        let fetchedTx = (try? modelContext.fetch(txDesc)) ?? []
        let fetchedBills = (try? modelContext.fetch(FetchDescriptor<RecurringExpense>(sortBy: [SortDescriptor(\.nextDueDate)]))) ?? []
        let fetchedBudgets = (try? modelContext.fetch(FetchDescriptor<BudgetRule>())) ?? []
        guard !Task.isCancelled else { return }

        let activeTx = fetchedTx.filter { $0.occurredAt >= period.start && $0.occurredAt < period.end }
        let priorTotal = fetchedTx.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending,
                  tx.occurredAt >= prev.start && tx.occurredAt < prev.end,
                  let amt = tx.signedSpendingAmount(in: currency) else { return partial }
            return partial + amt
        }
        let priorDays = max(1, mondayCalendar.range(of: .day, in: .month, for: prev.start)?.count ?? 30)
        priorMonthDailyMean = priorTotal > 0 ? (priorTotal / Decimal(priorDays)) : nil
        overallBudgetMonthly = fetchedBudgets.first(where: \.isOverallCap)?.monthlyLimit ?? .zero

        allTransactions = activeTx
        recurringExpenses = fetchedBills
        isLoading = false
    }

    private func shiftMonth(by delta: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            monthOffset += delta
            if monthOffset == 0 {
                selectedDay = todayStart
            } else {
                selectedDay = activePeriod.start
            }
        }
    }

    private func calendarDayCell(_ day: Date) -> some View {
        let cal = mondayCalendar
        let dayStart = cal.startOfDay(for: day)
        let dayNum = cal.component(.day, from: day)
        let isToday = cal.isDate(dayStart, inSameDayAs: todayStart)
        let isSelected = cal.isDate(dayStart, inSameDayAs: selectedDay)
        let isFuture = dayStart > todayStart
        let spend = spendByDay[dayStart] ?? .zero
        let hasBill = !(billsByDay[dayNum]?.isEmpty ?? true)
        let isPayday = paydayDays.contains(dayNum)
        let tier: DaySpendTier? = isFuture ? nil : spendTier(for: spend)

        let fillColor: Color = {
            if isSelected {
                return todayAccentColor.opacity(0.22)
            }
            if isToday {
                return todayAccentColor.opacity(0.14)
            }
            if isFuture {
                return AppColor.inset.opacity(0.30)
            }
            if let tier {
                return tierTint(tier)
            }
            return AppColor.inset.opacity(0.45)
        }()

        let borderColor: Color = {
            if isSelected { return todayAccentColor }
            if isToday { return todayAccentColor.opacity(0.75) }
            if isFuture { return AppColor.hairline.opacity(0.35) }
            if let tier { return tierBorder(tier) }
            return AppColor.hairline.opacity(0.6)
        }()

        let numberColor: Color = {
            if isSelected || isToday { return todayAccentColor }
            if isFuture { return AppColor.inkTertiary.opacity(0.65) }
            return AppColor.inkPrimary
        }()

        let amountColor: Color = {
            if isSelected || isToday { return AppColor.inkPrimary }
            if isFuture { return AppColor.inkTertiary.opacity(0.7) }
            return AppColor.inkPrimary
        }()

        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                selectedDay = day
            }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 2) {
                    Text("\(dayNum)")
                        .font(.caption.weight(isToday || isSelected ? .bold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(numberColor)

                    if isPayday {
                        Circle()
                            .fill(AppColor.sage)
                            .overlay(Circle().stroke(AppColor.surface, lineWidth: 0.75))
                            .frame(width: 5, height: 5)
                            .opacity(isFuture ? 0.65 : 1)
                    }
                    if hasBill {
                        Circle()
                            .fill(AppColor.budgetOrange)
                            .overlay(Circle().stroke(AppColor.surface, lineWidth: 0.75))
                            .frame(width: 5, height: 5)
                            .opacity(isFuture ? 0.65 : 1)
                    }
                }

                Spacer(minLength: 0)

                if spend > 0 {
                    Text(shortAmount(spend))
                        .font(.system(size: 9, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(amountColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text(" ")
                        .font(.system(size: 9))
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(fillColor, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(borderColor, lineWidth: isSelected ? 1.5 : (isToday ? 1.2 : 0.7))
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var selectedDaySection: some View {
        let dayStart = mondayCalendar.startOfDay(for: selectedDay)
        let isToday = mondayCalendar.isDate(dayStart, inSameDayAs: todayStart)
        let isFuture = dayStart > todayStart
        let selectedTier = isFuture ? nil : spendTier(for: selectedDayTotal)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isToday
                         ? "TODAY · \(selectedDay.formatted(.dateTime.month(.abbreviated).day()).uppercased())"
                         : selectedDay.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).uppercased())
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(todayAccentColor)

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(BudgetCalculations.compactCurrency(max(.zero, selectedDayTotal), code: homeCurrency)) spent")
                            .font(.appCardAmount)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)

                        if let selectedTier {
                            Text(tierLabel(selectedTier))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(tierColor(selectedTier))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(tierTint(selectedTier), in: Capsule())
                        }
                    }
                }

                Spacer()

                Button {
                    showingAddExpense = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.appPill)
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppColor.sageTint, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if !selectedDayBills.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(selectedDayBills.enumerated()), id: \.element.id) { idx, bill in
                        if idx > 0 {
                            Divider().overlay(AppColor.hairline)
                        }
                        HStack(spacing: 10) {
                            Image(systemName: "repeat")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColor.budgetOrange)
                                .frame(width: 28, height: 28)
                                .background(AppColor.budgetOrangeTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Text(bill.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                            Spacer()
                            Text("Due · \(formatCurrency(bill.amount, code: bill.currencyCode))")
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.budgetOrange)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
            }

            if selectedDayTransactions.isEmpty {
                Text(selectedDay > todayStart ? "Upcoming day — no transactions yet." : "No spending logged on this day.")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.cardPadding)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(selectedDayTransactions.enumerated()), id: \.element.id) { idx, tx in
                        if idx > 0 {
                            Divider().overlay(AppColor.hairline).padding(.leading, 60)
                        }
                        NavigationLink {
                            TransactionDetailView(transaction: tx)
                        } label: {
                            LedgerRowView(transaction: tx, showDirectionBadge: tx.direction != .purchase)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .buttonStyle(.plain)
                    }
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
            }
        }
    }

    private func shortAmount(_ amount: Decimal) -> String {
        let sym = BudgetCalculations.currencySymbol(for: homeCurrency)
        let d = NSDecimalNumber(decimal: amount).doubleValue
        if d >= 1000 {
            return String(format: "%@%.1fk", sym, d / 1000.0)
        }
        return "\(sym)\(Int(d.rounded()))"
    }
}

#Preview("Light") {
    NavigationStack {
        MonthlyCalendarView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        MonthlyCalendarView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
