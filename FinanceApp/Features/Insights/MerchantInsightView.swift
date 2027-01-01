import Charts
import Foundation
import SwiftData
import SwiftUI

/// Dedicated Merchant Insight subpage opened by tapping any merchant in `TopMerchantsCard`.
/// Shows total spend, visits, average ticket, 6-month trend bars, quick category rule editor,
/// and all matching transactions.
struct MerchantInsightView: View {
    let merchantName: String
    let symbolName: String

    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query(sort: \MerchantAlias.displayName)
    private var aliases: [MerchantAlias]

    @Query(sort: \Category.sortOrder)
    private var categories: [Category]

    @State private var selectedCategoryID: UUID?
    @State private var ruleSavedBanner: Bool = false

    private var normalizedKey: String {
        merchantName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var matchingTransactions: [Transaction] {
        allTransactions.filter {
            $0.verificationState != .mergedArchive
                && $0.verificationState != .discarded
                && $0.cleanMerchant.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedKey
        }
    }

    private var purchaseTransactions: [Transaction] {
        matchingTransactions.filter { $0.isCountedInSpending && $0.direction == .purchase }
    }

    private var totalSpent: Decimal {
        purchaseTransactions.reduce(Decimal.zero) { partial, tx in
            partial + (tx.signedSpendingAmount(in: homeCurrency) ?? .zero)
        }
    }

    private var averageTicket: Decimal {
        guard !purchaseTransactions.isEmpty else { return .zero }
        var raw = totalSpent / Decimal(purchaseTransactions.count)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 2, .plain)
        return rounded
    }

    private var firstSeenText: String {
        guard let earliest = matchingTransactions.last?.occurredAt else { return "—" }
        return earliest.formatted(.dateTime.month(.abbreviated).year())
    }

    private struct MonthBucket: Identifiable {
        let monthStart: Date
        let label: String
        let total: Decimal
        var id: Date { monthStart }
    }

    private var sixMonthTrend: [MonthBucket] {
        let cal = Calendar.current
        let currentStart = BudgetCalculations.monthStart(for: Date(), calendar: cal)
        return (-5 ... 0).compactMap { offset in
            guard let start = cal.date(byAdding: .month, value: offset, to: currentStart),
                  let end = cal.date(byAdding: .month, value: 1, to: start) else { return nil }
            let total = purchaseTransactions.reduce(Decimal.zero) { partial, tx in
                guard tx.occurredAt >= start && tx.occurredAt < end else { return partial }
                return partial + (tx.signedSpendingAmount(in: homeCurrency) ?? .zero)
            }
            return MonthBucket(
                monthStart: start,
                label: start.formatted(.dateTime.month(.abbreviated)),
                total: total
            )
        }
    }

    private var existingAlias: MerchantAlias? {
        aliases.first {
            $0.displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedKey
                || $0.normalizedPattern == normalizedKey
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Summary Hero
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppColor.inset)
                                .frame(width: 44, height: 44)
                            Image(systemName: symbolName)
                                .font(.body.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(merchantName)
                                .font(.appMerchant)
                                .foregroundStyle(AppColor.inkPrimary)
                                .lineLimit(1)

                            Text("First seen \(firstSeenText)")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkTertiary)
                        }

                        Spacer()
                    }

                    Text(BudgetCalculations.compactCurrency(totalSpent, code: homeCurrency))
                        .font(.appDisplay(38))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)

                    Spacer(minLength: 0)

                    HStack(spacing: 14) {
                        Text(purchaseTransactions.count == 1 ? "1 visit" : "\(purchaseTransactions.count) visits")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)

                        Text("·")
                            .foregroundStyle(AppColor.inkTertiary)

                        Text("\(BudgetCalculations.compactCurrency(averageTicket, code: homeCurrency)) avg ticket")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)

                        Spacer()
                    }
                }
                .padding(AppMetrics.heroPadding)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: AppMetrics.heroHeight)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                // 6-Month Spend Trend
                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("6-MONTH TREND")

                    VStack(alignment: .leading, spacing: 10) {
                        if sixMonthTrend.allSatisfy({ $0.total <= 0 }) {
                            Text("No spend trend yet.")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                                .padding(.vertical, 16)
                        } else {
                            Chart(sixMonthTrend) { bucket in
                                BarMark(
                                    x: .value("Month", bucket.label),
                                    y: .value("Spent", NSDecimalNumber(decimal: bucket.total).doubleValue),
                                    width: .fixed(22)
                                )
                                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5))
                                .foregroundStyle(bucket.total > 0 ? AppColor.sage : AppColor.inset)
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                        .foregroundStyle(AppColor.hairline)
                                    AxisValueLabel {
                                        if let v = value.as(Double.self) {
                                            Text("\(BudgetCalculations.currencySymbol(for: homeCurrency))\(Int(v.rounded()))")
                                                .font(.system(size: 10, weight: .medium))
                                                .monospacedDigit()
                                                .foregroundStyle(AppColor.inkTertiary)
                                        }
                                    }
                                }
                            }
                            .chartXAxis {
                                AxisMarks { value in
                                    AxisValueLabel {
                                        if let lbl = value.as(String.self) {
                                            Text(lbl)
                                                .font(.system(size: 10, weight: .medium))
                                                .foregroundStyle(AppColor.inkTertiary)
                                        }
                                    }
                                }
                            }
                            .frame(height: 155)
                        }
                    }
                    .padding(AppMetrics.cardPadding)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                }

                // Smart Habit Insights (day-of-week distribution & annual savings estimate)
                if !purchaseTransactions.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle("HABIT INSIGHTS")
                        MerchantHabitCard(
                            transactions: purchaseTransactions,
                            averageTicket: averageTicket,
                            homeCurrency: homeCurrency
                        )
                    }
                }

                // Quick Category Rule Card
                if !categories.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle("CATEGORY RULE")

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(existingAlias != nil ? "Auto-categorize rule saved" : "Always categorize as")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(AppColor.inkPrimary)

                                    Text("Applies automatically to future purchases")
                                        .font(.caption2)
                                        .foregroundStyle(AppColor.inkTertiary)
                                }

                                Spacer()

                                Picker("Category", selection: $selectedCategoryID) {
                                    ForEach(categories) { cat in
                                        Text(cat.name).tag(Optional(cat.id))
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(AppColor.sage)
                            }

                            Button {
                                saveRule()
                            } label: {
                                Text(ruleSavedBanner ? "Rule Saved" : (existingAlias != nil ? "Update Rule" : "Save Rule"))
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                    }
                }

                // History list
                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("PURCHASES")

                    if matchingTransactions.isEmpty {
                        Text("No transactions found.")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                            .padding(AppMetrics.cardPadding)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(matchingTransactions.enumerated()), id: \.element.id) { idx, tx in
                                if idx > 0 {
                                    Divider()
                                        .overlay(AppColor.hairline)
                                        .padding(.leading, 62)
                                }
                                NavigationLink {
                                    TransactionDetailView(transaction: tx)
                                } label: {
                                    LedgerRowView(transaction: tx)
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
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle(merchantName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let aliasCat = existingAlias?.defaultCategory {
                selectedCategoryID = aliasCat.id
            } else if let txCat = matchingTransactions.first?.category {
                selectedCategoryID = txCat.id
            } else {
                selectedCategoryID = categories.first?.id
            }
        }
    }

    private func saveRule() {
        guard let catID = selectedCategoryID,
              let category = categories.first(where: { $0.id == catID }) else { return }

        if let alias = existingAlias {
            alias.defaultCategory = category
            alias.createdByUser = true
            alias.lastUsedAt = Date()
        } else {
            let newAlias = MerchantAlias(
                normalizedPattern: normalizedKey,
                displayName: merchantName,
                defaultCategory: category,
                createdByUser: true
            )
            modelContext.insert(newAlias)
        }
        try? modelContext.save()

        withAnimation(.easeInOut(duration: 0.2)) {
            ruleSavedBanner = true
        }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { ruleSavedBanner = false }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.appSectionHeader)
            .tracking(0.8)
            .foregroundStyle(AppColor.inkTertiary)
            .padding(.leading, 4)
    }
}

#Preview("Light") {
    NavigationStack {
        MerchantInsightView(merchantName: "Blue Bottle Coffee", symbolName: "cup.and.saucer")
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        MerchantInsightView(merchantName: "Blue Bottle Coffee", symbolName: "cup.and.saucer")
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
