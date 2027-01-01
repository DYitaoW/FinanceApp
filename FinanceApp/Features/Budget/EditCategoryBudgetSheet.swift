import Foundation
import SwiftData
import SwiftUI

/// Bottom sheet to edit a category budget limit, toggle rollover, and view recent charges.
struct EditCategoryBudgetSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query private var allBudgetRules: [BudgetRule]

    let rule: BudgetRule
    let spent: Decimal
    let recentTransactions: [Transaction]
    let homeCurrency: String
    let paceFraction: Double?

    @State private var limit: Decimal = .zero
    @State private var limitText: String = ""
    @State private var isUnlimited: Bool = true
    @State private var rollover: Bool = false
    @State private var showPacingTick: Bool = true
    @FocusState private var isLimitFocused: Bool

    private var rawFraction: Double {
        isUnlimited ? 0 : BudgetCalculations.rawFraction(spent, of: limit)
    }

    private var isOver: Bool {
        !isUnlimited && limit > 0 && spent > limit
    }

    private var overallRule: BudgetRule? {
        allBudgetRules.first(where: \.isOverallCap)
    }

    private var projectedNonOtherTotal: Decimal {
        let replacement = isUnlimited ? .zero : (DecimalParser.parseExactDecimal(limitText) ?? limit)
        return BudgetCalculations.nonOtherAllocatedTotal(
            rules: allBudgetRules,
            replacingRuleID: rule.id,
            withLimit: replacement
        )
    }

    private var projectedOverage: Decimal {
        guard let overallCap = overallRule?.monthlyLimit, overallCap > 0 else { return .zero }
        guard rule.category?.name != "Other" else { return .zero }
        return projectedNonOtherTotal > overallCap ? projectedNonOtherTotal - overallCap : .zero
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Fixed top header — identical position regardless of toggles or purchase count.
                HStack(spacing: 8) {
                    Text(rule.category?.name ?? "Category")
                        .font(.appScreenTitle)
                        .foregroundStyle(AppColor.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if rule.category?.name == "Bills & Utilities" {
                        Text("Estimate")
                            .font(.appPill)
                            .foregroundStyle(AppColor.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AppColor.inset, in: Capsule())
                    }
                    Spacer()
                    if isLimitFocused {
                        Button("Done") {
                            isLimitFocused = false
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(AppColor.sageTint, in: Capsule())
                        .buttonStyle(.plain)
                    }
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)
                            .frame(width: 32, height: 32)
                            .background(AppColor.inset, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, AppMetrics.screenMargin)
                .padding(.top, 20)
                .padding(.bottom, 16)

                // Middle content scrolls/clips cleanly without shifting the header or stretching the sheet.
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(BudgetCalculations.compactCurrency(spent, code: homeCurrency))
                                    .font(.appDisplay(32))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkPrimary)
                                if isUnlimited {
                                    Text("/ ∞")
                                        .font(.title3)
                                        .foregroundStyle(AppColor.inkTertiary)
                                } else {
                                    Text("/ \(BudgetCalculations.compactCurrency(limit, code: homeCurrency))")
                                        .font(.title3)
                                        .monospacedDigit()
                                        .foregroundStyle(AppColor.inkTertiary)
                                }
                                Spacer()
                                if isOver {
                                    Text("\(BudgetCalculations.compactCurrency(spent - limit, code: homeCurrency)) over")
                                        .font(.appPill)
                                        .foregroundStyle(AppColor.budgetRed)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(AppColor.budgetRedTint, in: Capsule())
                                }
                            }

                            PacingBarView(
                                spentFraction: isUnlimited ? 0 : BudgetCalculations.ratio(spent, of: limit),
                                paceFraction: (isUnlimited || !showPacingTick) ? nil : paceFraction,
                                rawFraction: rawFraction,
                                useThresholds: !isUnlimited,
                                showTodayLabel: !isUnlimited && showPacingTick && paceFraction != nil,
                                barHeight: 10
                            )
                        }

                        AppToggleRow(title: "Unlimited", isOn: $isUnlimited)
                            .onChange(of: isUnlimited) { _, unlimited in
                                if !unlimited && limit <= 0 {
                                    setLimit(Decimal(100))
                                }
                                if unlimited {
                                    isLimitFocused = false
                                }
                            }

                        // Limit Stepper + Direct Editable Amount
                        if !isUnlimited {
                            HStack(spacing: 12) {
                                Button {
                                    setLimit(max(Decimal(10), limit - Decimal(10)))
                                } label: {
                                    Image(systemName: "minus")
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(AppColor.inkPrimary)
                                        .frame(width: 42, height: 42)
                                        .background(AppColor.inset, in: Circle())
                                }
                                .buttonStyle(.plain)

                                HStack(spacing: 2) {
                                    Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                                        .font(.title2.weight(.regular))
                                        .foregroundStyle(AppColor.inkSecondary)

                                    TextField("0", text: $limitText)
                                        .keyboardType(.decimalPad)
                                        .font(.appDisplay(32))
                                        .monospacedDigit()
                                        .multilineTextAlignment(.center)
                                        .foregroundStyle(AppColor.inkPrimary)
                                        .focused($isLimitFocused)
                                        .autocorrectionDisabled()
                                        .textInputAutocapitalization(.never)
                                        .onChange(of: limitText) { _, newValue in
                                            if let parsed = DecimalParser.parseExactDecimal(newValue), parsed >= 0 {
                                                limit = parsed
                                            } else if newValue.trimmingCharacters(in: .whitespaces).isEmpty {
                                                limit = .zero
                                            }
                                        }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity)
                                .background(AppColor.inset.opacity(0.65), in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

                                Button {
                                    setLimit(limit + Decimal(10))
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(AppColor.inkPrimary)
                                        .frame(width: 42, height: 42)
                                        .background(AppColor.inset, in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 4)
                        }

                        AppToggleRow(title: "Rollover unused", isOn: $rollover)

                        AppToggleRow(title: "Pacing tick", isOn: $showPacingTick)

                        if projectedOverage > 0 {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Categories total \(BudgetCalculations.compactCurrency(projectedNonOtherTotal, code: homeCurrency)) (\(BudgetCalculations.compactCurrency(projectedOverage, code: homeCurrency)) over budget). Lower a category or raise your overall budget.")
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkPrimary)

                                Button("Set Overall Budget to \(BudgetCalculations.compactCurrency(projectedNonOtherTotal, code: homeCurrency))") {
                                    raiseOverallAndSave()
                                }
                                .font(.appPill)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(AppColor.budgetOrange, in: Capsule())
                                .buttonStyle(.plain)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppColor.budgetOrangeTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                        }

                        if !recentTransactions.isEmpty {
                            Divider()
                                .overlay(AppColor.hairline)
                                .padding(.vertical, 2)

                            VStack(spacing: 0) {
                                ForEach(Array(recentTransactions.prefix(6).enumerated()), id: \.element.id) { idx, tx in
                                    HStack {
                                        Text(tx.cleanMerchant)
                                            .font(.footnote)
                                            .foregroundStyle(AppColor.inkPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("-\(formatCurrency(tx.amountInCurrency(homeCurrency) ?? tx.amount, code: homeCurrency))")
                                            .font(.footnote.weight(.medium))
                                            .monospacedDigit()
                                            .foregroundStyle(AppColor.inkPrimary)
                                    }
                                    .padding(.vertical, 10)
                                    if idx < min(recentTransactions.count, 6) - 1 {
                                        Divider().overlay(AppColor.hairline)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AppMetrics.screenMargin)
                    .padding(.bottom, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                // Pinned bottom footer
                VStack(spacing: 10) {
                    Divider().overlay(AppColor.hairline)

                    Button {
                        let finalLimit = isUnlimited ? .zero : (DecimalParser.parseExactDecimal(limitText) ?? limit)
                        rule.monthlyLimit = max(.zero, finalLimit)
                        rule.rolloverEnabled = rollover
                        rule.showPacingTick = showPacingTick
                        rule.updatedAt = Date()
                        if let overallCap = overallRule?.monthlyLimit, overallCap > 0 {
                            BudgetCalculations.reconcileOtherBudget(overallCap: overallCap, rules: allBudgetRules)
                        }
                        try? modelContext.save()
                        dismiss()
                    } label: {
                        Text("Save")
                            .font(.appMerchant)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppMetrics.buttonMinHeight)
                            .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .padding(.horizontal, AppMetrics.screenMargin)
                }
                .padding(.bottom, 16)
                .background(AppColor.surface)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.surface.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                setLimit(rule.monthlyLimit)
                isUnlimited = rule.monthlyLimit <= 0
                rollover = rule.rolloverEnabled
                showPacingTick = rule.showPacingTick
            }
        }
        .presentationBackground(AppColor.surface)
        .presentationDetents([.fraction(0.58), .large])
    }

    private func setLimit(_ value: Decimal) {
        limit = value
        limitText = value > 0 ? NSDecimalNumber(decimal: value).stringValue : ""
    }

    private func raiseOverallAndSave() {
        let finalLimit = isUnlimited ? .zero : (DecimalParser.parseExactDecimal(limitText) ?? limit)
        rule.monthlyLimit = max(.zero, finalLimit)
        rule.rolloverEnabled = rollover
        rule.showPacingTick = showPacingTick
        rule.updatedAt = Date()
        if let overallRule {
            overallRule.monthlyLimit = projectedNonOtherTotal
            overallRule.updatedAt = Date()
            BudgetCalculations.reconcileOtherBudget(overallCap: overallRule.monthlyLimit, rules: allBudgetRules)
        }
        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    let container = PreviewFixtures.populatedContainer()
    let rule = try? container.mainContext.fetch(FetchDescriptor<BudgetRule>()).first { !$0.isOverallCap }
    return Group {
        if let rule {
            EditCategoryBudgetSheet(rule: rule, spent: 92, recentTransactions: [], homeCurrency: "USD", paceFraction: 0.84)
        }
    }
    .modelContainer(container)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let container = PreviewFixtures.populatedContainer()
    let rule = try? container.mainContext.fetch(FetchDescriptor<BudgetRule>()).first { !$0.isOverallCap }
    return Group {
        if let rule {
            EditCategoryBudgetSheet(rule: rule, spent: 92, recentTransactions: [], homeCurrency: "USD", paceFraction: 0.84)
        }
    }
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
