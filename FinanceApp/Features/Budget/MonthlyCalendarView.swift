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

    @State private var allTransactions: [Transaction] = []
    @State private var recurringExpenses: [RecurringExpense] = []
    @State private var isLoading: Bool = true

    @State private var monthOffset: Int = 0
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: Date())
    @State private var showingAddExpense: Bool = false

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

    private var maxMonthDaySpend: Decimal {
        spendByDay.values.max() ?? .zero
    }

    private var monthTotalSpend: Decimal {
        spendByDay.values.reduce(Decimal.zero, +)
    }

    private var billsByDay: [Int: [RecurringExpense]] {
        let cal = mondayCalendar
        var map: [Int: [RecurringExpense]] = [:]
        for exp in recurringExpenses where exp.isActive {
            if exp.nextDueDate >= activePeriod.start && exp.nextDueDate < activePeriod.end {
                let d = cal.component(.day, from: exp.nextDueDate)
                map[d, default: []].append(exp)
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
                    HStack {
                        Text("\(BudgetCalculations.compactCurrency(monthTotalSpend, code: homeCurrency)) spent")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)

                        Spacer()

                        HStack(spacing: 10) {
                            legendDot(color: AppColor.budgetOrange, label: "Bill")
                            if isPaydayActive {
                                legendDot(color: AppColor.sage, label: "Payday")
                            }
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
        .task(id: monthOffset) {
            await loadMonth()
        }
        .sheet(isPresented: $showingAddExpense, onDismiss: {
            Task { await loadMonth() }
        }) {
            AddExpenseSheet(defaultDate: selectedDay, homeCurrency: homeCurrency)
        }
    }

    private func loadMonth() async {
        isLoading = true
        try? await Task.sleep(for: .milliseconds(35))
        guard !Task.isCancelled else { return }

        let period = activePeriod
        let start = period.start
        let end = period.end
        let txDesc = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.occurredAt >= start && $0.occurredAt < end },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        let fetchedTx = (try? modelContext.fetch(txDesc)) ?? []
        let fetchedBills = (try? modelContext.fetch(FetchDescriptor<RecurringExpense>(sortBy: [SortDescriptor(\.nextDueDate)]))) ?? []
        guard !Task.isCancelled else { return }

        allTransactions = fetchedTx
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

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppColor.inkTertiary)
        }
    }

    private func calendarDayCell(_ day: Date) -> some View {
        let cal = mondayCalendar
        let dayNum = cal.component(.day, from: day)
        let isToday = cal.isDate(day, inSameDayAs: todayStart)
        let isSelected = cal.isDate(day, inSameDayAs: selectedDay)
        let spend = spendByDay[cal.startOfDay(for: day)] ?? .zero
        let hasBill = !(billsByDay[dayNum]?.isEmpty ?? true)
        let isPayday = paydayDays.contains(dayNum)

        let intensity: Double = {
            guard spend > 0, maxMonthDaySpend > 0 else { return 0 }
            return min(1.0, max(0.18, NSDecimalNumber(decimal: spend / maxMonthDaySpend).doubleValue))
        }()

        let fillColor: Color = {
            if isSelected {
                return isToday ? AppColor.todaySpend.opacity(0.18) : AppColor.sageTint
            }
            if isToday {
                return AppColor.todaySpend.opacity(0.10)
            }
            if intensity > 0 {
                return AppColor.terracotta.opacity(0.08 + intensity * 0.16)
            }
            return AppColor.inset.opacity(0.45)
        }()

        let borderColor: Color = {
            if isSelected { return isToday ? AppColor.todaySpend : AppColor.sage }
            if isToday { return AppColor.todaySpend.opacity(0.45) }
            return AppColor.hairline.opacity(0.6)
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
                        .foregroundStyle(isToday ? AppColor.todaySpend : AppColor.inkPrimary)

                    if isPayday {
                        Circle()
                            .fill(AppColor.sage)
                            .frame(width: 4.5, height: 4.5)
                    }
                    if hasBill {
                        Circle()
                            .fill(AppColor.budgetOrange)
                            .frame(width: 4.5, height: 4.5)
                    }
                }

                Spacer(minLength: 0)

                if spend > 0 {
                    Text(shortAmount(spend))
                        .font(.system(size: 9, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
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
                    .stroke(borderColor, lineWidth: isSelected ? 1.25 : 0.6)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var selectedDaySection: some View {
        let isToday = mondayCalendar.isDate(selectedDay, inSameDayAs: todayStart)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isToday
                         ? "TODAY · \(selectedDay.formatted(.dateTime.month(.abbreviated).day()).uppercased())"
                         : selectedDay.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).uppercased())
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(isToday ? AppColor.todaySpend : AppColor.inkTertiary)

                    Text("\(BudgetCalculations.compactCurrency(max(.zero, selectedDayTotal), code: homeCurrency)) spent")
                        .font(.appCardAmount)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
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
