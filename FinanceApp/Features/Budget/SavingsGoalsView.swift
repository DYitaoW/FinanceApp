import Foundation
import SwiftData
import SwiftUI

/// Dedicated Savings Goals page opened from the compact `Savings` button on Home.
struct SavingsGoalsView: View {
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.surplusAutoSaveEnabledKey) private var surplusAutoSaveEnabled: Bool = false
    @AppStorage(AppPreferences.surplusGoalAmountKey) private var surplusGoalRaw: String = ""

    @Query(sort: \SavingsGoal.sortOrder)
    private var savingsGoals: [SavingsGoal]

    @State private var showingNewGoal: Bool = false
    @State private var showingSurplusSplit: Bool = false
    @State private var contributingGoal: SavingsGoal?
    @State private var selectedGoal: SavingsGoal?

    private var totalSaved: Decimal {
        savingsGoals.reduce(Decimal.zero) { $0 + $1.currentAmount }
    }

    private var totalTarget: Decimal {
        savingsGoals.reduce(Decimal.zero) { $0 + $1.targetAmount }
    }

    private var totalSurplusPercent: Int {
        savingsGoals.filter { !$0.isReached }.reduce(0) { $0 + $1.surplusSharePercent }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Summary Hero
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("TOTAL SAVED")
                            .font(.appSectionHeader)
                            .tracking(0.8)
                            .foregroundStyle(AppColor.inkTertiary)

                        Spacer()

                        if !savingsGoals.isEmpty {
                            Button {
                                showingSurplusSplit = true
                            } label: {
                                Text(surplusAutoSaveEnabled ? "Surplus · \(min(100, totalSurplusPercent))%" : "Surplus")
                                    .font(.appPill)
                                    .foregroundStyle(surplusAutoSaveEnabled ? AppColor.sage : AppColor.inkSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(surplusAutoSaveEnabled ? AppColor.sageTint : AppColor.inset, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(BudgetCalculations.compactCurrency(totalSaved, code: homeCurrency))
                            .font(.appDisplay(36))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)

                        if totalTarget > 0 {
                            Text("/ \(BudgetCalculations.compactCurrency(totalTarget, code: homeCurrency))")
                                .font(.title3)
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }

                    if totalTarget > 0 {
                        PacingBarView(
                            spentFraction: BudgetCalculations.ratio(totalSaved, of: totalTarget),
                            useThresholds: false,
                            barHeight: 10
                        )
                    }

                    if let surplusGoal = DecimalParser.parseExactDecimal(surplusGoalRaw), surplusGoal > 0 {
                        Text("Monthly surplus goal: \(BudgetCalculations.compactCurrency(surplusGoal, code: homeCurrency))/mo")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)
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

                // Goals list
                if savingsGoals.isEmpty {
                    Button {
                        showingNewGoal = true
                    } label: {
                        HStack {
                            Text("No savings goals yet")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Text("Add Goal")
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
                    VStack(spacing: 10) {
                        ForEach(savingsGoals) { goal in
                            SavingsGoalCard(
                                name: goal.name,
                                currentAmount: goal.currentAmount,
                                targetAmount: goal.targetAmount,
                                targetDate: goal.targetDate,
                                autoAllocateAmount: goal.autoAllocateAmount,
                                surplusSharePercent: surplusAutoSaveEnabled ? goal.surplusSharePercent : 0,
                                isReached: goal.isReached,
                                contributions: goal.contributions ?? [],
                                homeCurrency: homeCurrency,
                                onAdd: { contributingGoal = goal },
                                onTap: { selectedGoal = goal }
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
        .navigationTitle("Savings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingNewGoal = true
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .accessibilityLabel("New savings goal")
            }
        }
        .sheet(isPresented: $showingNewGoal) {
            AddGoalSheet(homeCurrency: homeCurrency)
        }
        .sheet(isPresented: $showingSurplusSplit) {
            SurplusSplitSheet()
        }
        .sheet(item: $contributingGoal) { goal in
            AddContributionSheet(goal: goal, homeCurrency: homeCurrency)
        }
        .sheet(item: $selectedGoal) { goal in
            SavingsGoalDetailSheet(goal: goal, homeCurrency: homeCurrency)
        }
    }
}

#Preview("Light") {
    NavigationStack {
        SavingsGoalsView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        SavingsGoalsView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
