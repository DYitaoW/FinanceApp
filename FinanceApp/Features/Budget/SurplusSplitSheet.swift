import Foundation
import SwiftData
import SwiftUI

/// Configures automatic month-end transfer of leftover overall budget surplus
/// into one or multiple unreached Savings Goals by percentage split.
struct SurplusSplitSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.surplusAutoSaveEnabledKey) private var surplusEnabled: Bool = false
    @AppStorage(AppPreferences.surplusGoalAmountKey) private var surplusGoalRaw: String = ""

    @Query(sort: \SavingsGoal.sortOrder)
    private var savingsGoals: [SavingsGoal]

    @Query private var budgetRules: [BudgetRule]

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var allTransactions: [Transaction]

    @State private var isEnabled: Bool = false
    @State private var surplusGoalText: String = ""
    @State private var shares: [UUID: Int] = [:]
    @FocusState private var isGoalFocused: Bool

    private var parsedSurplusGoal: Decimal {
        max(.zero, DecimalParser.parseExactDecimal(surplusGoalText) ?? .zero)
    }

    private var eligibleGoals: [SavingsGoal] {
        savingsGoals.filter { !$0.isReached }
    }

    private var monthlyCap: Decimal {
        budgetRules.first(where: \.isOverallCap)?.monthlyLimit ?? .zero
    }

    private var projectedSurplus: Decimal {
        guard monthlyCap > 0 else { return .zero }
        let period = BudgetCalculations.currentCalendarPeriod()
        let spent = BudgetCalculations.spendingTotal(
            transactions: allTransactions,
            in: period,
            homeCurrency: homeCurrency
        )
        return max(.zero, monthlyCap - spent)
    }

    private var totalPercent: Int {
        eligibleGoals.reduce(0) { $0 + (shares[$1.id] ?? 0) }
    }

    private var totalColor: Color {
        if totalPercent > 100 { return AppColor.budgetRed }
        if totalPercent == 100 { return AppColor.sage }
        return AppColor.inkSecondary
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Text("Month-End Surplus")
                        .font(.appScreenTitle)
                        .foregroundStyle(AppColor.inkPrimary)

                    Spacer()

                    if isGoalFocused {
                        Button("Done") {
                            isGoalFocused = false
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(AppColor.sageTint, in: Capsule())
                        .buttonStyle(.plain)
                    }

                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)
                            .frame(width: 32, height: 32)
                            .background(AppColor.inset, in: Circle())
                    }
                    .buttonStyle(.plain)
                }

                VStack(spacing: 0) {
                    AppToggleRow(title: "Auto-save extra balance", isOn: $isEnabled)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 48)

                    Divider().overlay(AppColor.hairline)

                    HStack {
                        Text(statusLabel)
                            .font(.caption)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        if monthlyCap > 0 {
                            Text(BudgetCalculations.compactCurrency(projectedSurplus, code: homeCurrency))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(projectedSurplus > 0 ? AppColor.sage : AppColor.inkTertiary)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)

                    Divider().overlay(AppColor.hairline)

                    HStack(spacing: 8) {
                        Text("Monthly surplus goal")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkTertiary)
                        TextField("None", text: $surplusGoalText)
                            .keyboardType(.decimalPad)
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                            .focused($isGoalFocused)
                            .autocorrectionDisabled()
                            .frame(minWidth: 80)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                    .onTapGesture { isGoalFocused = true }

                    if parsedSurplusGoal > 0 && monthlyCap > 0 {
                        VStack(alignment: .leading, spacing: 5) {
                            PacingBarView(
                                spentFraction: BudgetCalculations.ratio(projectedSurplus, of: parsedSurplusGoal),
                                useThresholds: false,
                                barHeight: 6
                            )
                            Text(projectedSurplus >= parsedSurplusGoal
                                 ? "On track to hit \(BudgetCalculations.compactCurrency(parsedSurplusGoal, code: homeCurrency))"
                                 : "\(BudgetCalculations.compactCurrency(parsedSurplusGoal - projectedSurplus, code: homeCurrency)) below goal")
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(projectedSurplus >= parsedSurplusGoal ? AppColor.sage : AppColor.inkTertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)
                    }
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                if isEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("SPLIT")
                                .font(.appSectionHeader)
                                .tracking(0.8)
                                .foregroundStyle(AppColor.inkTertiary)

                            Text("· \(totalPercent)%")
                                .font(.appSectionHeader)
                                .monospacedDigit()
                                .foregroundStyle(totalColor)

                            Spacer()

                            if eligibleGoals.count >= 2 {
                                Button("Split evenly") {
                                    splitEvenly()
                                }
                                .font(.appPill)
                                .foregroundStyle(AppColor.sage)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(AppColor.sageTint, in: Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 4)

                        if eligibleGoals.isEmpty {
                            Text("Add a savings goal first")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                                )
                        } else {
                            ScrollView {
                                VStack(spacing: 0) {
                                    ForEach(Array(eligibleGoals.enumerated()), id: \.element.id) { index, goal in
                                        goalRow(goal)
                                        if index < eligibleGoals.count - 1 {
                                            Divider()
                                                .overlay(AppColor.hairline)
                                                .padding(.leading, 14)
                                        }
                                    }
                                }
                                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                                )
                            }
                            .frame(maxHeight: 240)
                        }

                        if totalPercent > 100 {
                            Text("Scales down proportionally to fit 100%.")
                                .font(.caption2)
                                .foregroundStyle(AppColor.budgetRed)
                                .padding(.horizontal, 4)
                        }
                    }
                }

                Spacer(minLength: 4)

                Button {
                    save()
                } label: {
                    Text("Save")
                        .font(.appMerchant)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: AppMetrics.buttonMinHeight)
                        .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
            }
            .padding(.horizontal, AppMetrics.screenMargin)
            .padding(.top, 20)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                isEnabled = surplusEnabled
                surplusGoalText = surplusGoalRaw
                var loaded: [UUID: Int] = [:]
                for goal in eligibleGoals {
                    loaded[goal.id] = goal.surplusSharePercent
                }
                shares = loaded
            }
            .onChange(of: isEnabled) { _, newValue in
                if newValue && totalPercent == 0 && eligibleGoals.count == 1, let only = eligibleGoals.first {
                    shares[only.id] = 100
                }
            }
        }
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var statusLabel: String {
        if monthlyCap <= 0 { return "Set a monthly budget first" }
        return projectedSurplus > 0 ? "Current month surplus" : "No surplus so far"
    }

    private func goalRow(_ goal: SavingsGoal) -> some View {
        let pct = shares[goal.id] ?? 0
        let est = estimatedShare(for: goal, percent: pct)

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.name)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                    .lineLimit(1)

                if let est, est > 0 {
                    Text("Est. +\(BudgetCalculations.compactCurrency(est, code: homeCurrency))")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.sage)
                } else {
                    Text("\(BudgetCalculations.compactCurrency(goal.targetAmount - goal.currentAmount, code: homeCurrency)) to go")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    shares[goal.id] = max(0, pct - 10)
                } label: {
                    Image(systemName: "minus")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(pct > 0 ? AppColor.inkPrimary : AppColor.inkTertiary.opacity(0.4))
                        .frame(width: 28, height: 28)
                        .background(AppColor.inset, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(pct <= 0)

                Text("\(pct)%")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(pct > 0 ? AppColor.inkPrimary : AppColor.inkTertiary)
                    .frame(minWidth: 38)

                Button {
                    shares[goal.id] = min(100, pct + 10)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(pct < 100 ? AppColor.inkPrimary : AppColor.inkTertiary.opacity(0.4))
                        .frame(width: 28, height: 28)
                        .background(AppColor.inset, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(pct >= 100)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func estimatedShare(for goal: SavingsGoal, percent: Int) -> Decimal? {
        guard isEnabled, percent > 0, projectedSurplus > 0 else { return nil }
        let denom = Decimal(max(100, totalPercent))
        var raw = projectedSurplus * Decimal(percent) / denom
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 2, .plain)
        return min(rounded, max(.zero, goal.targetAmount - goal.currentAmount))
    }

    private func splitEvenly() {
        let count = eligibleGoals.count
        guard count > 0 else { return }
        let base = 100 / count
        let remainder = 100 - (base * count)
        for (index, goal) in eligibleGoals.enumerated() {
            shares[goal.id] = base + (index < remainder ? 1 : 0)
        }
    }

    private func save() {
        let wasEnabled = surplusEnabled
        surplusEnabled = isEnabled
        if let parsed = DecimalParser.parseExactDecimal(surplusGoalText), parsed > 0 {
            surplusGoalRaw = NSDecimalNumber(decimal: parsed).stringValue
        } else {
            surplusGoalRaw = ""
        }
        if isEnabled && !wasEnabled && UserDefaults.standard.string(forKey: AppPreferences.lastSurplusProcessedMonthKey) == nil {
            let prev = BudgetCalculations.currentCalendarPeriod(monthOffset: -1)
            UserDefaults.standard.set(prev.key, forKey: AppPreferences.lastSurplusProcessedMonthKey)
        }
        for goal in savingsGoals {
            if let value = shares[goal.id] {
                goal.surplusSharePercent = max(0, min(100, value))
                goal.updatedAt = Date()
            }
        }
        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    SurplusSplitSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    SurplusSplitSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
