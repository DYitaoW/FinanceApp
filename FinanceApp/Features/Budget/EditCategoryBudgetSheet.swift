import Foundation
import SwiftData
import SwiftUI

/// Bottom sheet to edit a category budget limit, toggle rollover, and view recent charges.
struct EditCategoryBudgetSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let rule: BudgetRule
    let spent: Decimal
    let recentTransactions: [Transaction]
    let homeCurrency: String
    let paceFraction: Double?

    @State private var limit: Decimal = .zero
    @State private var isUnlimited: Bool = true
    @State private var rollover: Bool = false

    private var rawFraction: Double {
        isUnlimited ? 0 : BudgetCalculations.rawFraction(spent, of: limit)
    }

    private var isOver: Bool {
        !isUnlimited && limit > 0 && spent > limit
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    if let symbol = rule.category?.symbolName {
                        Image(systemName: symbol)
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                    Text(rule.category?.name ?? "Category")
                        .font(.appScreenTitle)
                        .foregroundStyle(AppColor.inkPrimary)
                    Spacer()
                }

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
                        paceFraction: isUnlimited ? nil : paceFraction,
                        rawFraction: rawFraction,
                        useThresholds: !isUnlimited,
                        showTodayLabel: !isUnlimited && paceFraction != nil,
                        barHeight: 10
                    )
                }

                Toggle("Unlimited", isOn: $isUnlimited)
                    .font(.footnote)
                    .tint(AppColor.sage)
                    .onChange(of: isUnlimited) { _, unlimited in
                        if !unlimited && limit <= 0 {
                            limit = Decimal(100)
                        }
                    }

                // Limit Stepper
                if !isUnlimited {
                    HStack {
                        Button {
                            limit = max(Decimal(10), limit - Decimal(10))
                        } label: {
                            Image(systemName: "minus")
                                .font(.body.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .frame(width: 40, height: 40)
                                .background(AppColor.inset, in: Circle())
                        }

                        Spacer()

                        Text(BudgetCalculations.compactCurrency(limit, code: homeCurrency))
                            .font(.appDisplay(32))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)

                        Spacer()

                        Button {
                            limit += Decimal(10)
                        } label: {
                            Image(systemName: "plus")
                                .font(.body.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .frame(width: 40, height: 40)
                                .background(AppColor.inset, in: Circle())
                        }
                    }
                    .padding(.vertical, 4)
                }

                Toggle("Rollover unused", isOn: $rollover)
                    .font(.footnote)
                    .tint(AppColor.sage)
                    .padding(.vertical, 4)

                if !recentTransactions.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(recentTransactions.prefix(4).enumerated()), id: \.element.id) { idx, tx in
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
                            if idx < min(recentTransactions.count, 4) - 1 {
                                Divider().overlay(AppColor.hairline)
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                Button {
                    rule.monthlyLimit = isUnlimited ? .zero : limit
                    rule.rolloverEnabled = rollover
                    rule.updatedAt = Date()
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

                if !isUnlimited {
                    Button("Reset to Unlimited") {
                        isUnlimited = true
                        limit = .zero
                        rule.monthlyLimit = .zero
                        rule.updatedAt = Date()
                        try? modelContext.save()
                        dismiss()
                    }
                    .font(.footnote)
                    .foregroundStyle(AppColor.terracotta)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(AppMetrics.screenMargin)
            .background(AppColor.surface)
            .onAppear {
                limit = rule.monthlyLimit
                isUnlimited = rule.monthlyLimit <= 0
                rollover = rule.rolloverEnabled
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
        }
        .presentationDetents([.medium, .large])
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
