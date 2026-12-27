import Foundation
import SwiftData
import SwiftUI

/// Detail sheet for a Savings Goal: progress, monthly auto-allocation settings,
/// contribution history with 1-tap Undo, and goal deletion.
struct SavingsGoalDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let goal: SavingsGoal
    let homeCurrency: String

    @State private var autoEnabled: Bool = false
    @State private var autoAmountText: String = ""
    @State private var autoDay: Int = 1
    @State private var showingAddContribution: Bool = false
    @State private var showingDeleteConfirm: Bool = false

    private var sortedContributions: [SavingsContribution] {
        (goal.contributions ?? []).sorted { lhs, rhs in
            if lhs.date != rhs.date {
                return lhs.date > rhs.date
            }
            return lhs.id.uuidString > rhs.id.uuidString
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    progressHeader
                    autoAllocateSection
                    historySection

                    Button("Delete Goal", role: .destructive) {
                        showingDeleteConfirm = true
                    }
                    .font(.footnote)
                    .foregroundStyle(AppColor.budgetRed)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                }
                .padding(AppMetrics.screenMargin)
            }
            .background(AppColor.canvas.ignoresSafeArea())
            .onAppear {
                autoEnabled = goal.autoAllocateAmount > 0
                autoAmountText = goal.autoAllocateAmount > 0 ? NSDecimalNumber(decimal: goal.autoAllocateAmount).stringValue : "200"
                autoDay = min(28, max(1, goal.autoAllocateDay))
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                }
            }
            .sheet(isPresented: $showingAddContribution) {
                AddContributionSheet(goal: goal, homeCurrency: homeCurrency)
            }
            .alert("Delete goal?", isPresented: $showingDeleteConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    modelContext.delete(goal)
                    try? modelContext.save()
                    dismiss()
                }
            }
        }
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.medium, .large])
    }

    private var progressHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(goal.name)
                    .font(.appScreenTitle)
                    .foregroundStyle(AppColor.inkPrimary)

                Spacer()

                if goal.isReached {
                    Text("Reached")
                        .font(.appPill)
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppColor.sageTint, in: Capsule())
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(BudgetCalculations.compactCurrency(goal.currentAmount, code: homeCurrency))
                    .font(.appDisplay(34))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkPrimary)
                Text("/ \(BudgetCalculations.compactCurrency(goal.targetAmount, code: homeCurrency))")
                    .font(.title3)
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkTertiary)

                Spacer()

                if !goal.isReached {
                    Button("+ Add") {
                        showingAddContribution = true
                    }
                    .font(.appPill)
                    .foregroundStyle(AppColor.sage)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(AppColor.sageTint, in: Capsule())
                    .buttonStyle(.plain)
                }
            }

            PacingBarView(
                spentFraction: BudgetCalculations.ratio(goal.currentAmount, of: goal.targetAmount),
                paceFraction: nil,
                useThresholds: false,
                barHeight: 10
            )
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private var autoAllocateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("AUTO-ALLOCATE")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 14) {
                AppToggleRow(title: "Monthly auto-allocate", isOn: $autoEnabled)

                if autoEnabled {
                    HStack(spacing: 12) {
                        TextField("Amount", text: $autoAmountText)
                            .keyboardType(.decimalPad)
                            .font(.body.weight(.medium))
                            .monospacedDigit()
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

                        Picker("Day", selection: $autoDay) {
                            ForEach(1...28, id: \.self) { day in
                                Text("Day \(day)").tag(day)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(AppColor.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                    }
                }

                Button {
                    saveAutoAllocation()
                } label: {
                    Text("Save Auto-Allocate")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 42)
                        .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
            }
            .padding(AppMetrics.cardPadding)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("HISTORY")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                if sortedContributions.isEmpty {
                    Text("No deposits yet")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AppMetrics.cardPadding)
                } else {
                    ForEach(Array(sortedContributions.enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text("+\(BudgetCalculations.compactCurrency(item.amount, code: homeCurrency))")
                                        .font(.appMerchant)
                                        .monospacedDigit()
                                        .foregroundStyle(AppColor.inkPrimary)

                                    Text(badgeLabel(for: item))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(item.isAutoAllocation ? AppColor.sage : AppColor.inkSecondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(item.isAutoAllocation ? AppColor.sageTint : AppColor.inset, in: Capsule())
                                }

                                Text(item.date.formatted(.dateTime.month(.abbreviated).day().year()))
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkTertiary)
                            }

                            Spacer()

                            Button("Undo") {
                                undoContribution(item)
                            }
                            .font(.appPill)
                            .foregroundStyle(AppColor.budgetRed)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AppColor.budgetRedTint, in: Capsule())
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, AppMetrics.cardPadding)
                        .padding(.vertical, 12)

                        if index < sortedContributions.count - 1 {
                            Divider()
                                .overlay(AppColor.hairline)
                                .padding(.leading, AppMetrics.cardPadding)
                        }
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

    private func saveAutoAllocation() {
        if autoEnabled {
            let parsed = DecimalParser.parseExactDecimal(autoAmountText) ?? .zero
            goal.autoAllocateAmount = max(.zero, parsed)
            goal.autoAllocateDay = min(28, max(1, autoDay))
        } else {
            goal.autoAllocateAmount = .zero
        }
        goal.updatedAt = Date()
        try? modelContext.save()
    }

    private func badgeLabel(for item: SavingsContribution) -> String {
        if item.isAutoAllocation {
            return (item.note?.hasPrefix("Monthly surplus") == true) ? "Surplus" : "Auto"
        }
        return "Manual"
    }

    private func undoContribution(_ item: SavingsContribution) {
        let updated = goal.currentAmount - item.amount
        goal.currentAmount = updated > .zero ? updated : .zero
        if item.isAutoAllocation && item.note == "Monthly auto-allocation" {
            let itemMonthKey = BudgetCalculations.monthKey(from: item.date)
            if goal.lastAutoAllocatedMonthKey == itemMonthKey {
                goal.lastAutoAllocatedMonthKey = nil
            }
        }
        goal.updatedAt = Date()
        modelContext.delete(item)
        try? modelContext.save()
    }
}

#Preview("Light") {
    let container = PreviewFixtures.populatedContainer()
    let goal = try? container.mainContext.fetch(FetchDescriptor<SavingsGoal>(sortBy: [SortDescriptor(\.sortOrder)])).first
    return Group {
        if let goal {
            SavingsGoalDetailSheet(goal: goal, homeCurrency: "USD")
        }
    }
    .modelContainer(container)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let container = PreviewFixtures.populatedContainer()
    let goal = try? container.mainContext.fetch(FetchDescriptor<SavingsGoal>(sortBy: [SortDescriptor(\.sortOrder)])).first
    return Group {
        if let goal {
            SavingsGoalDetailSheet(goal: goal, homeCurrency: "USD")
        }
    }
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
