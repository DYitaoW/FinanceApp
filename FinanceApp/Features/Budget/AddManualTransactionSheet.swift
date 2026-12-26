import Foundation
import SwiftData
import SwiftUI

/// Quick sheet to manually log a purchase (e.g. for an unlocked past month).
struct AddManualTransactionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Category.sortOrder) private var categories: [Category]

    let defaultDate: Date
    let homeCurrency: String

    @State private var merchant: String = ""
    @State private var amountText: String = ""
    @State private var selectedCategoryID: UUID?
    @State private var occurredAt: Date = Date()

    private var spendingCategories: [Category] {
        categories.filter { $0.name != "Income" && $0.name != "Transfers & Payments" }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                TextField("Merchant", text: $merchant)
                    .padding(12)
                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

                TextField("Amount", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.appCardAmount)
                    .padding(12)
                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

                HStack {
                    Text("Category")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                    Spacer()
                    Picker("Category", selection: $selectedCategoryID) {
                        ForEach(spendingCategories) { category in
                            Text(category.name).tag(Optional(category.id))
                        }
                    }
                    .tint(AppColor.sage)
                }

                DatePicker("Date", selection: $occurredAt, in: ...Date(), displayedComponents: .date)
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .tint(AppColor.sage)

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
            .navigationTitle("Log Purchase")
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
                occurredAt = min(defaultDate, Date())
                if selectedCategoryID == nil {
                    selectedCategoryID = spendingCategories.first?.id
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        let trimmed = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let amount = DecimalParser.parseExactDecimal(amountText), amount > 0 else { return }
        let name = trimmed.isEmpty ? "Manual Entry" : trimmed
        let category = categories.first(where: { $0.id == selectedCategoryID })

        let tx = Transaction(
            amount: amount,
            currencyCode: homeCurrency,
            direction: .purchase,
            occurredAt: occurredAt,
            rawMerchant: name,
            cleanMerchant: name,
            verificationState: .userConfirmed,
            confidenceScore: 1.0,
            hasVerifiedDate: true,
            category: category
        )
        modelContext.insert(tx)
        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    AddManualTransactionSheet(defaultDate: Date(), homeCurrency: "USD")
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AddManualTransactionSheet(defaultDate: Date(), homeCurrency: "USD")
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
