import Foundation
import SwiftData
import SwiftUI

/// Sheet for adding/editing the Overall Cap + Bills Reserve, a Category budget, or a Savings Goal.
struct AddBudgetSheet: View {
    enum Mode: String, CaseIterable, Identifiable {
        case category = "Category"
        case overall = "Overall"
        case goal = "Savings"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query private var existingRules: [BudgetRule]

    @State var mode: Mode = .category
    @State private var selectedCategoryID: UUID?
    @State private var amountText: String = ""
    @State private var billsText: String = ""
    @State private var goalName: String = ""

    private var overallRule: BudgetRule? {
        existingRules.first(where: \.isOverallCap)
    }

    private var spendingCategories: [Category] {
        categories.filter { $0.name != "Income" && $0.name != "Transfers & Payments" }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Type", selection: $mode) {
                    ForEach(Mode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                switch mode {
                case .category:
                    Picker("Category", selection: $selectedCategoryID) {
                        ForEach(spendingCategories) { category in
                            Text(category.name).tag(Optional(category.id))
                        }
                    }
                    .tint(AppColor.sage)

                    field("Monthly limit", text: $amountText, keyboard: .decimalPad)

                case .overall:
                    field("Monthly cap", text: $amountText, keyboard: .decimalPad)
                    field("Upcoming bills reserve", text: $billsText, keyboard: .decimalPad)

                case .goal:
                    field("Goal name", text: $goalName, keyboard: .default)
                    field("Target amount", text: $amountText, keyboard: .decimalPad)
                }

                Spacer()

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
            .padding(AppMetrics.screenMargin)
            .background(AppColor.surface)
            .navigationTitle("Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                }
            }
            .onAppear {
                if selectedCategoryID == nil {
                    selectedCategoryID = spendingCategories.first?.id
                }
                if mode == .overall, let overallRule {
                    amountText = "\(overallRule.monthlyLimit)"
                    billsText = overallRule.upcomingBillsReserve > 0 ? "\(overallRule.upcomingBillsReserve)" : ""
                }
            }
            .onChange(of: mode) { _, newMode in
                if newMode == .overall, let overallRule {
                    amountText = "\(overallRule.monthlyLimit)"
                    billsText = overallRule.upcomingBillsReserve > 0 ? "\(overallRule.upcomingBillsReserve)" : ""
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func field(_ placeholder: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .padding(12)
            .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
    }

    private func save() {
        let parsedAmount = DecimalParser.parseExactDecimal(amountText) ?? Decimal.zero

        switch mode {
        case .category:
            guard parsedAmount > 0,
                  let catID = selectedCategoryID,
                  let category = categories.first(where: { $0.id == catID }) else { return }

            if let existing = existingRules.first(where: { !$0.isOverallCap && $0.category?.id == catID }) {
                existing.monthlyLimit = parsedAmount
                existing.updatedAt = Date()
            } else {
                let rule = BudgetRule(monthlyLimit: parsedAmount, category: category)
                modelContext.insert(rule)
            }

        case .overall:
            guard parsedAmount > 0 else { return }
            let bills = DecimalParser.parseExactDecimal(billsText) ?? Decimal.zero
            if let existing = overallRule {
                existing.monthlyLimit = parsedAmount
                existing.upcomingBillsReserve = max(0, bills)
                existing.updatedAt = Date()
            } else {
                let rule = BudgetRule(monthlyLimit: parsedAmount, upcomingBillsReserve: max(0, bills), isOverallCap: true)
                modelContext.insert(rule)
            }

        case .goal:
            let trimmed = goalName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, parsedAmount > 0 else { return }
            let goal = SavingsGoal(name: trimmed, targetAmount: parsedAmount)
            modelContext.insert(goal)
        }

        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    AddBudgetSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AddBudgetSheet(mode: .overall)
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
