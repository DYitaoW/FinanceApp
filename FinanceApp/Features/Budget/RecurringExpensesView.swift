import Foundation
import SwiftData
import SwiftUI

/// Dedicated Recurring Payments & Subscriptions page opened from the compact `Recurring` button on Home.
struct RecurringExpensesView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Query(sort: \RecurringExpense.nextDueDate)
    private var recurringExpenses: [RecurringExpense]

    @State private var showingAddExpense: Bool = false

    private var activeExpenses: [RecurringExpense] {
        recurringExpenses.filter(\.isActive)
    }

    private var pausedExpenses: [RecurringExpense] {
        recurringExpenses.filter { !$0.isActive }
    }

    private var comingUpItems: [RecurringExpense] {
        BudgetCalculations.upcomingRecurringItems(expenses: recurringExpenses, limit: 3, daysAhead: 14)
    }

    private var monthlyEstimatedTotal: Decimal {
        activeExpenses.reduce(Decimal.zero) { partial, expense in
            guard expense.currencyCode.uppercased() == homeCurrency.uppercased() else { return partial }
            switch expense.frequency {
            case .weekly: return partial + expense.amount * Decimal(52) / Decimal(12)
            case .biweekly: return partial + expense.amount * Decimal(26) / Decimal(12)
            case .monthly: return partial + expense.amount
            case .quarterly: return partial + expense.amount / Decimal(3)
            case .yearly: return partial + expense.amount / Decimal(12)
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Summary Hero
                VStack(alignment: .leading, spacing: 6) {
                    Text("ESTIMATED MONTHLY")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)

                    Text(BudgetCalculations.compactCurrency(roundedMonthlyTotal, code: homeCurrency))
                        .font(.appDisplay(36))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)

                    Text("\(activeExpenses.count) active · \(pausedExpenses.count) paused")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                }
                .padding(AppMetrics.heroPadding)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: AppMetrics.heroHeight)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                if recurringExpenses.isEmpty {
                    Button {
                        showingAddExpense = true
                    } label: {
                        HStack {
                            Text("No recurring payments yet")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Text("Add")
                                .font(.appPill)
                                .foregroundStyle(AppColor.sage)
                        }
                        .padding(AppMetrics.cardPadding)
                        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    if !comingUpItems.isEmpty {
                        ComingUpCard(
                            upcomingItems: comingUpItems,
                            billsEstimateRemaining: .zero,
                            homeCurrency: homeCurrency,
                            showChevron: false
                        )
                    }
                    if !activeExpenses.isEmpty {
                        sectionList("ACTIVE", items: activeExpenses)
                    }
                    if !pausedExpenses.isEmpty {
                        sectionList("PAUSED", items: pausedExpenses)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Recurring")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAddExpense = true
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .accessibilityLabel("Add recurring payment")
            }
        }
        .sheet(isPresented: $showingAddExpense) {
            AddExpenseSheet(defaultDate: Date(), homeCurrency: homeCurrency)
        }
    }

    private var roundedMonthlyTotal: Decimal {
        var value = monthlyEstimatedTotal
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 2, .plain)
        return rounded
    }

    private func sectionList(_ title: String, items: [RecurringExpense]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)
                .padding(.horizontal, 4)

            ForEach(items) { expense in
                RecurringExpenseRow(
                    expense: expense,
                    homeCurrency: homeCurrency,
                    onToggleActive: {
                        expense.isActive.toggle()
                        expense.updatedAt = Date()
                        try? modelContext.save()
                    },
                    onDelete: {
                        modelContext.delete(expense)
                        try? modelContext.save()
                    }
                )
            }
        }
    }
}

#Preview("Light") {
    NavigationStack {
        RecurringExpensesView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        RecurringExpensesView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
