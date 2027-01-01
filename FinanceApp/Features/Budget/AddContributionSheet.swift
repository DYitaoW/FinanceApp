import Foundation
import SwiftData
import SwiftUI

/// Quick sheet to add money to a manual SavingsGoal.
struct AddContributionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let goal: SavingsGoal
    let homeCurrency: String

    @State private var amountText: String = "100"
    @FocusState private var isAmountFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Text(goal.name)
                        .font(.appScreenTitle)
                        .foregroundStyle(AppColor.inkPrimary)
                        .lineLimit(1)
                    Spacer()
                    if isAmountFocused {
                        Button("Done") {
                            isAmountFocused = false
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(AppColor.sageTint, in: Capsule())
                        .buttonStyle(.plain)
                    }
                }

                TextField("Amount", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.appCardAmount)
                    .focused($isAmountFocused)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(12)
                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

                HStack(spacing: 8) {
                    ForEach(["50", "100", "250", "500"], id: \.self) { chip in
                        Button("+\(BudgetCalculations.compactCurrency(Decimal(string: chip) ?? 0, code: homeCurrency))") {
                            amountText = chip
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 36)
                        .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }

                Spacer()

                Button {
                    let add = DecimalParser.parseExactDecimal(amountText) ?? Decimal.zero
                    if add > 0 {
                        let contribution = SavingsContribution(
                            amount: add,
                            date: Date(),
                            note: nil,
                            isAutoAllocation: false,
                            goal: goal
                        )
                        modelContext.insert(contribution)
                        goal.currentAmount += add
                        goal.updatedAt = Date()
                        try? modelContext.save()
                    }
                    dismiss()
                } label: {
                    Text("Add to Goal")
                        .font(.appMerchant)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: AppMetrics.buttonMinHeight)
                        .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
            }
            .padding(AppMetrics.screenMargin)
            .background(AppColor.surface.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                }
            }
        }
        .presentationBackground(AppColor.surface)
        .presentationDetents([.height(300)])
    }
}

#Preview("Light") {
    let container = PreviewFixtures.populatedContainer()
    let goal = try? container.mainContext.fetch(FetchDescriptor<SavingsGoal>()).first
    return Group {
        if let goal {
            AddContributionSheet(goal: goal, homeCurrency: "USD")
        }
    }
    .modelContainer(container)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let container = PreviewFixtures.populatedContainer()
    let goal = try? container.mainContext.fetch(FetchDescriptor<SavingsGoal>()).first
    return Group {
        if let goal {
            AddContributionSheet(goal: goal, homeCurrency: "USD")
        }
    }
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
