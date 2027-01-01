import Foundation
import SwiftData
import SwiftUI

/// Subpage opened when tapping a pinned category card on Home.
/// Displays that category's spending summary for the active period and every matching
/// transaction labeled with its type (Purchase / Refund / Income / etc.) and origin badge.
struct CategoryTransactionsView: View {
    let category: Category?
    let categoryName: String
    let symbolName: String
    let budgetLimit: Decimal
    let period: BudgetCalculations.BudgetPeriod
    let homeCurrency: String
    var rule: BudgetRule? = nil

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @State private var showingEditSheet: Bool = false

    private var matchingTransactions: [Transaction] {
        allTransactions.filter { tx in
            guard tx.verificationState != .mergedArchive,
                  tx.verificationState != .discarded,
                  tx.occurredAt >= period.start,
                  tx.occurredAt < period.end else {
                return false
            }
            if let category {
                return tx.matchesCategory(id: category.id)
            }
            return !tx.isSplit && tx.category == nil
        }
    }

    private var spentTotal: Decimal {
        matchingTransactions.reduce(Decimal.zero) { partial, tx in
            guard tx.isCountedInSpending else { return partial }
            if let category {
                return partial + tx.amountForCategory(id: category.id, in: homeCurrency)
            }
            guard let amt = tx.signedSpendingAmount(in: homeCurrency) else {
                return partial
            }
            return partial + amt
        }
    }

    private var groupedByDay: [(day: Date, items: [Transaction])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: matchingTransactions) { tx in
            cal.startOfDay(for: tx.occurredAt)
        }
        return grouped
            .map { (day: $0.key, items: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summaryHeroCard

                if groupedByDay.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No transactions yet")
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)
                        Text("Transactions categorized as \(categoryName) in \(period.label) will appear here.")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.cardPadding)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                } else {
                    ForEach(groupedByDay, id: \.day) { section in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(dayLabel(section.day))
                                .font(.appSectionHeader)
                                .tracking(0.8)
                                .foregroundStyle(AppColor.inkTertiary)
                                .padding(.leading, 4)

                            VStack(spacing: 0) {
                                ForEach(Array(section.items.enumerated()), id: \.element.id) { idx, tx in
                                    NavigationLink {
                                        TransactionDetailView(transaction: tx)
                                    } label: {
                                        LedgerRowView(transaction: tx, showDirectionBadge: true)
                                    }
                                    .navigationLinkIndicatorVisibility(.hidden)
                                    .buttonStyle(.plain)

                                    if idx < section.items.count - 1 {
                                        Divider()
                                            .overlay(AppColor.hairline)
                                            .padding(.leading, 62)
                                    }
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
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle(categoryName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if rule != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingEditSheet = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.body.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                    }
                    .accessibilityLabel("Edit category budget")
                }
            }
        }
        .sheet(isPresented: $showingEditSheet) {
            if let rule {
                EditCategoryBudgetSheet(
                    rule: rule,
                    spent: spentTotal,
                    recentTransactions: matchingTransactions,
                    homeCurrency: homeCurrency,
                    paceFraction: period.paceFraction
                )
            }
        }
    }

    private var summaryHeroCard: some View {
        let count = matchingTransactions.count
        let countLabel = count == 1 ? "1 Transaction Found" : "\(count) Transactions Found"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppColor.inset)
                        .frame(width: 36, height: 36)
                    Image(systemName: symbolName)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.inkPrimary)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(period.label)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppColor.inkSecondary)
                    Text(countLabel)
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkTertiary)
                }

                Spacer()
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(formatCurrency(spentTotal, code: homeCurrency))
                    .font(.appDisplay(34))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(AppColor.inkPrimary)

                if budgetLimit > 0 {
                    Text("/ \(BudgetCalculations.compactCurrency(budgetLimit, code: homeCurrency))")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                } else {
                    Text("Spent")
                        .font(.title3.weight(.regular))
                        .foregroundStyle(AppColor.inkSecondary)
                }

                Spacer(minLength: 0)
            }

            if budgetLimit > 0 {
                PacingBarView(
                    spentFraction: BudgetCalculations.ratio(spentTotal, of: budgetLimit),
                    paceFraction: period.paceFraction,
                    rawFraction: BudgetCalculations.rawFraction(spentTotal, of: budgetLimit),
                    useThresholds: true,
                    barHeight: 10
                )
            }
        }
        .padding(AppMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func dayLabel(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "TODAY" }
        if Calendar.current.isDateInYesterday(date) { return "YESTERDAY" }
        return date.formatted(.dateTime.month(.abbreviated).day()).uppercased()
    }
}

#Preview("Light") {
    NavigationStack {
        CategoryTransactionsView(
            category: nil,
            categoryName: "Dining",
            symbolName: "fork.knife",
            budgetLimit: 400,
            period: BudgetCalculations.currentCalendarPeriod(monthOffset: 0),
            homeCurrency: "USD"
        )
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        CategoryTransactionsView(
            category: nil,
            categoryName: "Dining",
            symbolName: "fork.knife",
            budgetLimit: 400,
            period: BudgetCalculations.currentCalendarPeriod(monthOffset: 0),
            homeCurrency: "USD"
        )
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
