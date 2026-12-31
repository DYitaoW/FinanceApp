import Foundation
import SwiftData
import SwiftUI

/// Dedicated Trip Mode detail screen aggregating every charge within the trip's date range.
struct TripDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    let trip: Trip

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @Query private var recurringExpenses: [RecurringExpense]

    @State private var showingEditSheet: Bool = false

    private var recurringNames: Set<String> {
        Trip.normalizedRecurringNames(from: recurringExpenses)
    }

    private var dateRangeTransactions: [Transaction] {
        allTransactions.filter {
            $0.verificationState != .mergedArchive
                && $0.verificationState != .discarded
                && trip.contains($0.occurredAt)
        }
    }

    private var tripTransactions: [Transaction] {
        let names = recurringNames
        return dateRangeTransactions.filter { trip.includesTransaction($0, recurringNames: names) }
    }

    private var excludedNonTripCount: Int {
        max(0, dateRangeTransactions.count - tripTransactions.count)
    }

    private var spendingTransactions: [Transaction] {
        tripTransactions
    }

    private var totalSpent: Decimal {
        spendingTransactions.reduce(Decimal.zero) { partial, tx in
            partial + (tx.signedSpendingAmount(in: homeCurrency) ?? .zero)
        }
    }

    private var dailyAverage: Decimal {
        var raw = totalSpent / Decimal(max(1, trip.dayCount))
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .plain)
        return max(.zero, rounded)
    }

    private var tripPeriod: BudgetCalculations.BudgetPeriod {
        BudgetCalculations.BudgetPeriod(
            start: trip.rangeStart,
            end: trip.rangeEndExclusive,
            label: trip.dateRangeLabel,
            key: "trip-\(trip.id.uuidString)",
            isCurrent: trip.isActive(),
            paceFraction: nil,
            daysRemaining: nil
        )
    }

    private var categorySlices: [InsightsCalculations.CategorySlice] {
        InsightsCalculations.categorySlices(
            transactions: tripTransactions,
            rules: [],
            period: tripPeriod,
            homeCurrency: homeCurrency
        )
    }

    private var hasBudget: Bool {
        trip.budgetAmount > 0
    }

    private var rawFraction: Double {
        BudgetCalculations.rawFraction(totalSpent, of: trip.budgetAmount)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Hero Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(trip.dateRangeLabel.uppercased())
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)

                        Spacer()

                        Text(trip.statusLabel())
                            .font(.appPill)
                            .foregroundStyle(trip.isActive() ? AppColor.sage : AppColor.inkSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(trip.isActive() ? AppColor.sageTint : AppColor.inset, in: Capsule())
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(BudgetCalculations.compactCurrency(totalSpent, code: homeCurrency))
                            .font(.appDisplay(38))
                            .monospacedDigit()
                            .foregroundStyle(hasBudget ? AppColor.budgetStatusColor(forFraction: rawFraction) : AppColor.inkPrimary)

                        if hasBudget {
                            Text("/ \(BudgetCalculations.compactCurrency(trip.budgetAmount, code: homeCurrency))")
                                .font(.title3)
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }

                    Spacer(minLength: 0)

                    if hasBudget {
                        PacingBarView(
                            spentFraction: min(1, rawFraction),
                            rawFraction: rawFraction,
                            useThresholds: true,
                            barHeight: 10
                        )
                    }

                    HStack {
                        Text("\(BudgetCalculations.compactCurrency(dailyAverage, code: homeCurrency))/day avg · \(trip.dayCount) days")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)

                        Spacer()

                        if trip.excludeFromMonthlyBudget {
                            Text("Isolated from monthly")
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkTertiary)
                        }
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

                // Category breakdown inside trip window
                if !categorySlices.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle("TRIP CATEGORIES")
                        CategoryBreakdownCard(slices: categorySlices, homeCurrency: homeCurrency)
                    }
                }

                // Transactions inside trip dates (excluding bills, utilities, payroll & subscriptions)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        sectionTitle("TRIP TRANSACTIONS")
                        Spacer()
                        if excludedNonTripCount > 0 {
                            Text("\(excludedNonTripCount) non-trip excluded")
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkTertiary)
                                .padding(.trailing, 4)
                        }
                    }

                    if tripTransactions.isEmpty {
                        Text("No charges within \(trip.dateRangeLabel) yet.")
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
                            ForEach(Array(tripTransactions.enumerated()), id: \.element.id) { idx, tx in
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
        .navigationTitle(trip.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Edit Trip", systemImage: "pencil") {
                        showingEditSheet = true
                    }
                    Button("Delete Trip", systemImage: "trash", role: .destructive) {
                        modelContext.delete(trip)
                        try? modelContext.save()
                        dismiss()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body)
                        .foregroundStyle(AppColor.inkPrimary)
                }
            }
        }
        .sheet(isPresented: $showingEditSheet) {
            AddTripSheet(homeCurrency: homeCurrency, existingTrip: trip)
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
    let trip = Trip(name: "Tokyo Trip", startDate: Date().addingTimeInterval(-86400 * 2), endDate: Date().addingTimeInterval(86400 * 4), budgetAmount: 1800)
    return NavigationStack {
        TripDetailView(trip: trip)
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let trip = Trip(name: "Tokyo Trip", startDate: Date().addingTimeInterval(-86400 * 2), endDate: Date().addingTimeInterval(86400 * 4), budgetAmount: 1800)
    return NavigationStack {
        TripDetailView(trip: trip)
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
