import Foundation
import SwiftUI

/// Compact Monday–Sunday calendar strip for Home with horizontal swipe to browse previous weeks.
/// Tapping any day reveals a calm inline summary; tapping the expanded summary opens that day in Transactions.
struct WeeklySpendStripView: View {
    let transactions: [Transaction]
    let homeCurrency: String
    var recurringExpenses: [RecurringExpense] = []
    var referenceDate: Date = Date()
    var showFullCalendarLink: Bool = true
    var onOpenDay: ((Date) -> Void)? = nil

    @State private var weekOffset: Int = 0
    @State private var selectedDay: Date?
    @State private var dragTranslation: CGFloat = 0

    private var mondayCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2 // Monday
        cal.timeZone = Calendar.current.timeZone
        return cal
    }

    private var todayStart: Date {
        mondayCalendar.startOfDay(for: referenceDate)
    }

    private var displayedWeekDays: [Date] {
        weekDays(forOffset: weekOffset)
    }

    private func weekDays(forOffset offset: Int) -> [Date] {
        let cal = mondayCalendar
        let weekday = cal.component(.weekday, from: todayStart)
        // Convert Sunday=1...Saturday=7 to offset from Monday=0...Sunday=6.
        let daysFromMonday = (weekday + 5) % 7
        guard let currentMonday = cal.date(byAdding: .day, value: -daysFromMonday, to: todayStart),
              let targetMonday = cal.date(byAdding: .day, value: offset * 7, to: currentMonday) else {
            return [todayStart]
        }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: targetMonday) }
    }

    private var weekRangeLabel: String {
        guard let first = displayedWeekDays.first, let last = displayedWeekDays.last else { return "" }
        let startText = first.formatted(.dateTime.month(.abbreviated).day())
        let endText = mondayCalendar.isDate(first, equalTo: last, toGranularity: .month)
            ? last.formatted(.dateTime.day())
            : last.formatted(.dateTime.month(.abbreviated).day())
        return "\(startText) – \(endText)"
    }

    private var maxWeekSpend: Decimal {
        displayedWeekDays.reduce(Decimal.zero) { currentMax, day in
            let total = dayStats(for: day).total
            return total > currentMax ? total : currentMax
        }
    }

    private var weekTotal: Decimal {
        displayedWeekDays.reduce(Decimal.zero) { $0 + dayStats(for: $1).total }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(weekRangeLabel)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppColor.inkSecondary)

                Text("· \(BudgetCalculations.compactCurrency(weekTotal, code: homeCurrency))")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkTertiary)

                Spacer()

                if weekOffset < 0 {
                    Button {
                        shiftWeek(to: 0)
                    } label: {
                        Text("This week")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AppColor.sage)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AppColor.sageTint, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 2) {
                    Button {
                        shiftWeek(to: weekOffset - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Previous week")

                    Button {
                        shiftWeek(to: min(0, weekOffset + 1))
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(weekOffset < 0 ? AppColor.inkSecondary : AppColor.inkTertiary.opacity(0.35))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(weekOffset == 0)
                    .accessibilityLabel("Next week")
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 2)

            HStack(spacing: 4) {
                ForEach(displayedWeekDays, id: \.self) { day in
                    dayCell(for: day)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 10)
            .offset(x: dragTranslation * 0.35)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 20)
                    .onChanged { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        // Apply gentle resistance when attempting to swipe past the current week.
                        if value.translation.width < 0 && weekOffset == 0 {
                            dragTranslation = value.translation.width * 0.25
                        } else {
                            dragTranslation = value.translation.width
                        }
                    }
                    .onEnded { value in
                        let threshold: CGFloat = 45
                        if value.translation.width > threshold {
                            shiftWeek(to: weekOffset - 1)
                        } else if value.translation.width < -threshold && weekOffset < 0 {
                            shiftWeek(to: min(0, weekOffset + 1))
                        }
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
                            dragTranslation = 0
                        }
                    }
            )

            if let selectedDay {
                Divider()
                    .overlay(AppColor.hairline)

                if let onOpenDay {
                    Button {
                        onOpenDay(selectedDay)
                    } label: {
                        selectedDayDetail(for: selectedDay, showChevron: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    selectedDayDetail(for: selectedDay, showChevron: false)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            if showFullCalendarLink {
                Divider()
                    .overlay(AppColor.hairline)

                NavigationLink {
                    MonthlyCalendarView()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.sage)
                        Text("Expand full calendar")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColor.inkPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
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
        .clipped()
    }

    private func shiftWeek(to newOffset: Int) {
        let clamped = min(0, newOffset)
        guard clamped != weekOffset else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            weekOffset = clamped
            selectedDay = nil
        }
    }

    private func dayCell(for day: Date) -> some View {
        let cal = mondayCalendar
        let isToday = cal.isDate(day, inSameDayAs: todayStart)
        let isFuture = day > todayStart
        let isSelected = selectedDay.map { cal.isDate($0, inSameDayAs: day) } ?? false
        let stats = dayStats(for: day)
        let hasSpend = stats.total > 0

        let barColor: Color = {
            if isToday { return AppColor.todaySpend }
            if hasSpend { return AppColor.sage }
            return AppColor.inset
        }()

        let barHeight: CGFloat = {
            guard hasSpend, maxWeekSpend > 0 else { return 4 }
            let ratio = min(1.0, max(0.0, NSDecimalNumber(decimal: stats.total / maxWeekSpend).doubleValue))
            return CGFloat(4 + ratio * 10)
        }()

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                if isSelected {
                    selectedDay = nil
                } else {
                    selectedDay = day
                }
            }
        } label: {
            VStack(spacing: 5) {
                Text(weekdayLetter(for: day))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isToday ? AppColor.todaySpend : (isFuture ? AppColor.inkTertiary.opacity(0.65) : AppColor.inkTertiary))

                HStack(spacing: 3) {
                    Text("\(cal.component(.day, from: day))")
                        .font(.footnote.weight(isToday || isSelected ? .semibold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(isToday ? AppColor.todaySpend : (isFuture ? AppColor.inkTertiary : AppColor.inkPrimary))

                    if hasBillDue(on: day) {
                        Circle()
                            .fill(AppColor.budgetOrange)
                            .frame(width: 4.5, height: 4.5)
                    }
                }

                ZStack(alignment: .bottom) {
                    Color.clear
                        .frame(width: 6, height: 14)

                    if isFuture && !hasSpend {
                        Circle()
                            .fill(AppColor.hairline.opacity(0.6))
                            .frame(width: 4, height: 4)
                    } else if hasSpend {
                        Capsule()
                            .fill(barColor)
                            .frame(width: 6, height: barHeight)
                    } else {
                        Circle()
                            .fill(AppColor.sageTint)
                            .frame(width: 4, height: 4)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isToday ? AppColor.todaySpend.opacity(0.12) : AppColor.sageTint)
                } else if isToday {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppColor.inset.opacity(0.85))
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppColor.inset.opacity(0.35))
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isSelected
                            ? (isToday ? AppColor.todaySpend.opacity(0.55) : AppColor.sage.opacity(0.5))
                            : (isToday ? AppColor.todaySpend.opacity(0.35) : AppColor.hairline.opacity(0.7)),
                        lineWidth: isSelected ? 1 : 0.6
                    )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: day, stats: stats, isToday: isToday, isFuture: isFuture))
    }

    private func selectedDayDetail(for day: Date, showChevron: Bool) -> some View {
        let cal = mondayCalendar
        let isToday = cal.isDate(day, inSameDayAs: todayStart)
        let isFuture = day > todayStart
        let stats = dayStats(for: day)

        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(detailHeading(for: day, isToday: isToday))
                    .font(.appSectionHeader)
                    .tracking(0.6)
                    .foregroundStyle(isToday ? AppColor.todaySpend : AppColor.inkTertiary)

                Text(detailSubtitle(stats: stats, isFuture: isFuture))
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 8)

            if isFuture && stats.count == 0 {
                Text("—")
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkTertiary)
            } else {
                Text(BudgetCalculations.compactCurrency(max(.zero, stats.total), code: homeCurrency))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(stats.total > 0 ? AppColor.inkPrimary : AppColor.inkSecondary)
            }

            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColor.inkTertiary)
            }
        }
    }

    private struct DayStats {
        let total: Decimal
        let count: Int
        let topMerchant: String?
    }

    private func hasBillDue(on day: Date) -> Bool {
        let cal = mondayCalendar
        return recurringExpenses.contains { $0.isActive && cal.isDate($0.nextDueDate, inSameDayAs: day) }
    }

    private func dayStats(for day: Date) -> DayStats {
        let cal = mondayCalendar
        var total = Decimal.zero
        var count = 0
        var topMerchant: String?
        var largestAmount = Decimal.zero

        for tx in transactions where tx.isCountedInSpending && cal.isDate(tx.occurredAt, inSameDayAs: day) {
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else { continue }
            total += amt
            count += 1
            if amt > largestAmount {
                largestAmount = amt
                topMerchant = tx.cleanMerchant
            }
        }
        return DayStats(total: total, count: count, topMerchant: topMerchant)
    }

    private func weekdayLetter(for day: Date) -> String {
        switch mondayCalendar.component(.weekday, from: day) {
        case 2: "M"
        case 3: "T"
        case 4: "W"
        case 5: "T"
        case 6: "F"
        case 7: "S"
        default: "S"
        }
    }

    private func detailHeading(for day: Date, isToday: Bool) -> String {
        let dateText = day.formatted(.dateTime.month(.abbreviated).day()).uppercased()
        if isToday {
            return "TODAY · \(dateText)"
        }
        let weekday = day.formatted(.dateTime.weekday(.wide)).uppercased()
        return "\(weekday) · \(dateText)"
    }

    private func detailSubtitle(stats: DayStats, isFuture: Bool) -> String {
        if isFuture && stats.count == 0 {
            return "Upcoming day"
        }
        if stats.count == 0 {
            return "No-spend day"
        }
        let countLabel = stats.count == 1 ? "1 purchase" : "\(stats.count) purchases"
        if let top = stats.topMerchant, !top.isEmpty {
            return "\(countLabel) · Top: \(top)"
        }
        return countLabel
    }

    private func accessibilityLabel(for day: Date, stats: DayStats, isToday: Bool, isFuture: Bool) -> String {
        let prefix = isToday ? "Today, " : ""
        let dateText = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
        if isFuture && stats.count == 0 {
            return "\(prefix)\(dateText), upcoming"
        }
        if stats.count == 0 {
            return "\(prefix)\(dateText), no spending"
        }
        return "\(prefix)\(dateText), \(BudgetCalculations.compactCurrency(stats.total, code: homeCurrency)) spent"
    }
}

#Preview("Light") {
    WeeklySpendStripView(
        transactions: [
            Transaction(amount: Decimal(string: "6.50") ?? 7, rawMerchant: "BLUE BOTTLE", cleanMerchant: "Blue Bottle", verificationState: .autoVerified),
            Transaction(amount: Decimal(string: "42.10") ?? 42, occurredAt: Date().addingTimeInterval(-86400), rawMerchant: "TRADER JOES", cleanMerchant: "Trader Joe's", verificationState: .autoVerified),
            Transaction(amount: Decimal(18), occurredAt: Date().addingTimeInterval(-86400 * 8), rawMerchant: "SWEETGREEN", cleanMerchant: "Sweetgreen", verificationState: .autoVerified)
        ],
        homeCurrency: "USD"
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    WeeklySpendStripView(
        transactions: [
            Transaction(amount: Decimal(string: "12.75") ?? 13, rawMerchant: "WHOLE FOODS", cleanMerchant: "Whole Foods", verificationState: .autoVerified),
            Transaction(amount: Decimal(65), occurredAt: Date().addingTimeInterval(-86400), rawMerchant: "TARGET", cleanMerchant: "Target", verificationState: .autoVerified)
        ],
        homeCurrency: "USD"
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
