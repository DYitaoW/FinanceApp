import Foundation
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Unified Budget Settings sheet: overall spending cap, payday cycle pacing,
/// and direct link to the unified `Bills & Utilities` reserve rule.
struct BudgetSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.pacingEnabledKey) private var pacingEnabled: Bool = true
    @AppStorage(AppPreferences.pacingModeKey) private var pacingModeRaw: String = PacingMode.linear.rawValue
    @AppStorage(AppPreferences.paydayEnabledKey) private var paydayEnabled: Bool = false
    @AppStorage(AppPreferences.paydayFrequencyKey) private var paydayFrequencyRaw: String = PaydayFrequency.biweekly.rawValue
    @AppStorage(AppPreferences.paydayAnchorDateKey) private var paydayAnchorTimestamp: Double = Date().timeIntervalSince1970
    @AppStorage(AppPreferences.paydayBudgetAmountKey) private var paydayBudgetRaw: String = ""
    @AppStorage(AppPreferences.monthlyIncomeAmountKey) private var monthlyIncomeRaw: String = ""
    @AppStorage(AppPreferences.surplusAutoSaveEnabledKey) private var surplusAutoSaveEnabled: Bool = false
    @AppStorage(AppPreferences.surplusGoalAmountKey) private var surplusGoalRaw: String = ""
    @AppStorage(AppPreferences.homeHeroDisplayModeKey) private var heroDisplayMode: String = "remaining"

    @Query private var budgetRules: [BudgetRule]

    private enum Field: Hashable {
        case cap
        case paydayBudget
        case monthlyIncome
    }

    @State private var cap: Decimal = .zero
    @State private var capText: String = ""
    @State private var paydayBudgetText: String = ""
    @State private var monthlyIncomeText: String = ""
    @State private var editingBillsRule: BudgetRule?
    @State private var showingSurplusSplit: Bool = false
    @FocusState private var focusedField: Field?

    private var overallRule: BudgetRule? {
        budgetRules.first(where: \.isOverallCap)
    }

    private var billsRule: BudgetRule? {
        budgetRules.first { !$0.isOverallCap && $0.category?.name == "Bills & Utilities" }
    }

    private var frequency: PaydayFrequency {
        PaydayFrequency(rawValue: paydayFrequencyRaw) ?? .biweekly
    }

    private var selectedMode: PacingMode {
        PacingMode(rawValue: pacingModeRaw) ?? .linear
    }

    private var anchorDateBinding: Binding<Date> {
        Binding(
            get: { Date(timeIntervalSince1970: paydayAnchorTimestamp) },
            set: { paydayAnchorTimestamp = $0.timeIntervalSince1970 }
        )
    }

    private var nonOtherAllocated: Decimal {
        BudgetCalculations.nonOtherAllocatedTotal(rules: budgetRules)
    }

    private var allocationOverage: Decimal {
        guard cap > 0, nonOtherAllocated > cap else { return .zero }
        return nonOtherAllocated - cap
    }

    private var remainingForOther: Decimal {
        guard cap > 0, nonOtherAllocated < cap else { return .zero }
        return cap - nonOtherAllocated
    }

    private var sheetHeight: CGFloat {
        let base: CGFloat
        if !pacingEnabled {
            base = 550
        } else if selectedMode == .payday {
            base = frequency == .semimonthly ? 720 : 766
        } else {
            base = 630
        }
        return allocationOverage > 0 ? base + 74 : base
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        Text("Budget Settings")
                            .font(.appScreenTitle)
                            .foregroundStyle(AppColor.inkPrimary)

                        Spacer()

                        if focusedField != nil {
                            Button("Done") {
                                focusedField = nil
                                #if canImport(UIKit)
                                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                                #endif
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

                // Overall Cap Card
                VStack(alignment: .leading, spacing: 8) {
                    Text("OVERALL CAP")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                        .padding(.horizontal, 4)

                    HStack(spacing: 12) {
                        Button {
                            setCap(max(.zero, cap - Decimal(50)))
                        } label: {
                            Image(systemName: "minus")
                                .font(.body.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .frame(width: 40, height: 40)
                                .background(AppColor.inset, in: Circle())
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 2) {
                            Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                                .font(.title2.weight(.regular))
                                .foregroundStyle(AppColor.inkSecondary)

                            TextField("0", text: $capText)
                                .keyboardType(.decimalPad)
                                .font(.appDisplay(34))
                                .monospacedDigit()
                                .multilineTextAlignment(.center)
                                .foregroundStyle(AppColor.inkPrimary)
                                .focused($focusedField, equals: .cap)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .onChange(of: capText) { _, newValue in
                                    if let parsed = DecimalParser.parseExactDecimal(newValue), parsed >= 0 {
                                        cap = parsed
                                    } else if newValue.trimmingCharacters(in: .whitespaces).isEmpty {
                                        cap = .zero
                                    }
                                }
                        }
                        .frame(maxWidth: .infinity)

                        Button {
                            setCap(cap + Decimal(50))
                        } label: {
                            Image(systemName: "plus")
                                .font(.body.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .frame(width: 40, height: 40)
                                .background(AppColor.inset, in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .onTapGesture { focusedField = .cap }

                    if allocationOverage > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Categories total \(BudgetCalculations.compactCurrency(nonOtherAllocated, code: homeCurrency)) (\(BudgetCalculations.compactCurrency(allocationOverage, code: homeCurrency)) over). Raise budget or lower category limits.")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkPrimary)

                            Button("Set Budget to \(BudgetCalculations.compactCurrency(nonOtherAllocated, code: homeCurrency))") {
                                setCap(nonOtherAllocated)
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
                    } else if cap > 0 && remainingForOther > 0 {
                        Text("\(BudgetCalculations.compactCurrency(remainingForOther, code: homeCurrency)) unallocated will be added to Other.")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.horizontal, 4)
                    }

                    // Monthly Income (used for Insights Cash-Flow Sankey breakdown)
                    HStack(spacing: 8) {
                        Text("Monthly income")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkTertiary)
                        TextField("Optional", text: $monthlyIncomeText)
                            .keyboardType(.decimalPad)
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                            .focused($focusedField, equals: .monthlyIncome)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .frame(minWidth: 90)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .onTapGesture { focusedField = .monthlyIncome }
                }

                // Pacing Card
                VStack(alignment: .leading, spacing: 8) {
                    Text("PACING")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        AppToggleRow(title: "Pacing marker", isOn: $pacingEnabled)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 46)

                        HStack {
                            Text("Hero display")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Picker("Hero display", selection: $heroDisplayMode) {
                                Text("Remaining").tag("remaining")
                                Text("Spent").tag("spent")
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 190)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)

                        Divider().overlay(AppColor.hairline)

                        if pacingEnabled {
                            Divider().overlay(AppColor.hairline)

                            HStack {
                                Text("Mode")
                                    .font(.footnote)
                                    .foregroundStyle(AppColor.inkSecondary)
                                Spacer()
                                Picker("Mode", selection: $pacingModeRaw) {
                                    ForEach(PacingMode.allCases, id: \.self) { option in
                                        Text(option.displayName).tag(option.rawValue)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(AppColor.inkPrimary)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 46)

                            Text(selectedMode.shortHint)
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkTertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.bottom, 10)

                            if selectedMode == .payday {
                                Divider().overlay(AppColor.hairline)

                                HStack {
                                    Text("Frequency")
                                        .font(.footnote)
                                        .foregroundStyle(AppColor.inkSecondary)
                                    Spacer()
                                    Picker("Frequency", selection: $paydayFrequencyRaw) {
                                        ForEach(PaydayFrequency.allCases, id: \.self) { option in
                                            Text(option.displayName).tag(option.rawValue)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                    .tint(AppColor.inkPrimary)
                                }
                                .padding(.horizontal, 14)
                                .frame(minHeight: 46)

                                if frequency != .semimonthly {
                                    Divider().overlay(AppColor.hairline)

                                    DatePicker("Payday", selection: anchorDateBinding, displayedComponents: .date)
                                        .font(.footnote)
                                        .foregroundStyle(AppColor.inkSecondary)
                                        .tint(AppColor.sage)
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: 46)
                                }

                                Divider().overlay(AppColor.hairline)

                                HStack(spacing: 8) {
                                    Text("Payday budget")
                                        .font(.footnote)
                                        .foregroundStyle(AppColor.inkSecondary)
                                    Spacer()
                                    Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                                        .font(.footnote)
                                        .foregroundStyle(AppColor.inkTertiary)
                                    TextField("Auto", text: $paydayBudgetText)
                                        .keyboardType(.decimalPad)
                                        .font(.footnote.weight(.semibold))
                                        .monospacedDigit()
                                        .multilineTextAlignment(.trailing)
                                        .foregroundStyle(AppColor.inkPrimary)
                                        .focused($focusedField, equals: .paydayBudget)
                                        .autocorrectionDisabled()
                                        .textInputAutocapitalization(.never)
                                        .frame(minWidth: 90)
                                }
                                .padding(.horizontal, 14)
                                .frame(minHeight: 46)
                                .contentShape(Rectangle())
                                .onTapGesture { focusedField = .paydayBudget }
                            }
                        }
                    }
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                }

                // Unified Bills Reserve & Month-End Surplus Links
                VStack(spacing: 0) {
                    if let billsRule {
                        Button {
                            editingBillsRule = billsRule
                        } label: {
                            HStack {
                                Text("Bills & Utilities Estimate")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppColor.inkPrimary)
                                Spacer()
                                Text(billsRule.monthlyLimit > 0 ? BudgetCalculations.compactCurrency(billsRule.monthlyLimit, code: homeCurrency) : "∞")
                                    .font(.footnote.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkSecondary)
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColor.inkTertiary)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 46)
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(AppColor.hairline)
                    }

                    Button {
                        showingSurplusSplit = true
                    } label: {
                        HStack {
                            Text("Month-End Surplus")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                            Spacer()
                            let goalVal = DecimalParser.parseExactDecimal(surplusGoalRaw) ?? .zero
                            Text(goalVal > 0
                                 ? "Goal \(BudgetCalculations.compactCurrency(goalVal, code: homeCurrency))"
                                 : (surplusAutoSaveEnabled ? "On" : "Off"))
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle((surplusAutoSaveEnabled || goalVal > 0) ? AppColor.sage : AppColor.inkSecondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                    }
                    .buttonStyle(.plain)
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                    Button {
                        save()
                    } label: {
                        Text("Save Settings")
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
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                setCap(overallRule?.monthlyLimit ?? .zero)
                paydayBudgetText = paydayBudgetRaw
                monthlyIncomeText = monthlyIncomeRaw
                // Respect legacy paydayEnabled toggle if pacingMode has not yet been customized.
                if paydayEnabled && UserDefaults.standard.string(forKey: AppPreferences.pacingModeKey) == nil {
                    pacingModeRaw = PacingMode.payday.rawValue
                }
            }
            .onChange(of: pacingEnabled) { _, newValue in
                paydayEnabled = newValue && selectedMode == .payday
            }
            .onChange(of: pacingModeRaw) { _, _ in
                paydayEnabled = pacingEnabled && selectedMode == .payday
            }
            .sheet(item: $editingBillsRule) { rule in
                EditCategoryBudgetSheet(
                    rule: rule,
                    spent: .zero,
                    recentTransactions: [],
                    homeCurrency: homeCurrency,
                    paceFraction: nil
                )
            }
            .sheet(isPresented: $showingSurplusSplit) {
                SurplusSplitSheet()
            }
        }
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.height(min(sheetHeight, 620)), .large])
        .presentationDragIndicator(.visible)
    }

    private func setCap(_ value: Decimal) {
        cap = value
        capText = value > 0 ? NSDecimalNumber(decimal: value).stringValue : ""
    }

    private func save() {
        let finalCap = max(.zero, DecimalParser.parseExactDecimal(capText) ?? cap)
        if let existing = overallRule {
            existing.monthlyLimit = finalCap
            existing.upcomingBillsReserve = .zero
            existing.updatedAt = Date()
        } else {
            modelContext.insert(BudgetRule(monthlyLimit: finalCap, upcomingBillsReserve: .zero, isOverallCap: true))
        }
        paydayEnabled = pacingEnabled && selectedMode == .payday
        if let parsed = DecimalParser.parseExactDecimal(paydayBudgetText), parsed > 0 {
            paydayBudgetRaw = NSDecimalNumber(decimal: parsed).stringValue
        } else {
            paydayBudgetRaw = ""
        }
        if let parsedIncome = DecimalParser.parseExactDecimal(monthlyIncomeText), parsedIncome > 0 {
            monthlyIncomeRaw = NSDecimalNumber(decimal: parsedIncome).stringValue
        } else {
            monthlyIncomeRaw = ""
        }
        BudgetCalculations.reconcileOtherBudget(overallCap: finalCap, rules: budgetRules)
        try? modelContext.save()
        WidgetSnapshotStore.buildAndSave(container: modelContext.container)
        dismiss()
    }
}

#Preview("Light") {
    BudgetSettingsSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    BudgetSettingsSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
