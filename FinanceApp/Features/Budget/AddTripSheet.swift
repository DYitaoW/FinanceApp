import Foundation
import SwiftData
import SwiftUI

/// Compact Warm Editorial sheet to create or edit a Trip Mode date range.
struct AddTripSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let homeCurrency: String
    var existingTrip: Trip? = nil

    @State private var name: String = ""
    @State private var startDate: Date = Date()
    @State private var endDate: Date = Calendar.current.date(byAdding: .day, value: 6, to: Date()) ?? Date()
    @State private var budgetText: String = ""
    @State private var excludeFromMonthlyBudget: Bool = false
    @State private var selectedIcon: String = "airplane"
    @State private var showingIconPicker: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(spacing: 0) {
                        HStack {
                            Text("Name")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                                .frame(width: 72, alignment: .leading)

                            TextField("e.g. Tokyo Trip", text: $name)
                                .font(.appMerchant)
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)

                        Divider().overlay(AppColor.hairline)

                        HStack {
                            Text("Icon")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                                .frame(width: 72, alignment: .leading)

                            Button {
                                showingIconPicker = true
                            } label: {
                                HStack(spacing: 8) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(AppColor.inset)
                                            .frame(width: 28, height: 28)
                                        Image(systemName: selectedIcon)
                                            .font(.caption)
                                            .foregroundStyle(AppColor.inkPrimary)
                                    }
                                    Text("Choose icon")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(AppColor.sage)
                                }
                            }
                            .buttonStyle(.plain)

                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        Divider().overlay(AppColor.hairline)

                        DatePicker("Start", selection: $startDate, displayedComponents: .date)
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                            .tint(AppColor.sage)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .onChange(of: startDate) { _, newStart in
                                if endDate < newStart {
                                    endDate = newStart
                                }
                            }

                        Divider().overlay(AppColor.hairline)

                        DatePicker("End", selection: $endDate, in: startDate..., displayedComponents: .date)
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                            .tint(AppColor.sage)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)

                        Divider().overlay(AppColor.hairline)

                        HStack {
                            Text("Budget")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                                .frame(width: 72, alignment: .leading)

                            Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                                .font(.appMerchant)
                                .foregroundStyle(AppColor.inkSecondary)

                            TextField("Optional", text: $budgetText)
                                .keyboardType(.decimalPad)
                                .font(.appMerchant)
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkPrimary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)

                        Divider().overlay(AppColor.hairline)

                        AppToggleRow(
                            title: "Exclude from monthly budget",
                            isOn: $excludeFromMonthlyBudget
                        )
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                    }
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )

                    Text("All charges between the start and end dates are grouped automatically into this trip.")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkTertiary)
                        .padding(.horizontal, 4)

                    Button {
                        save()
                    } label: {
                        Text(existingTrip == nil ? "Create Trip" : "Save Trip")
                            .font(.appMerchant)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppMetrics.buttonMinHeight)
                            .background(name.trimmingCharacters(in: .whitespaces).isEmpty ? AppColor.sage.opacity(0.45) : AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(AppMetrics.screenMargin)
            }
            .background(AppColor.canvas)
            .navigationTitle(existingTrip == nil ? "New Trip" : "Edit Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }
            .sheet(isPresented: $showingIconPicker) {
                IconPickerSheet(selectedSymbol: $selectedIcon)
            }
            .onAppear {
                if let existingTrip {
                    name = existingTrip.name
                    startDate = existingTrip.startDate
                    endDate = existingTrip.endDate
                    budgetText = existingTrip.budgetAmount > 0 ? NSDecimalNumber(decimal: existingTrip.budgetAmount).stringValue : ""
                    excludeFromMonthlyBudget = existingTrip.excludeFromMonthlyBudget
                    selectedIcon = existingTrip.symbolName
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let parsedBudget = max(.zero, DecimalParser.parseExactDecimal(budgetText) ?? .zero)

        if let existingTrip {
            existingTrip.name = trimmed
            existingTrip.startDate = startDate
            existingTrip.endDate = max(startDate, endDate)
            existingTrip.budgetAmount = parsedBudget
            existingTrip.excludeFromMonthlyBudget = excludeFromMonthlyBudget
            existingTrip.symbolName = selectedIcon
        } else {
            let trip = Trip(
                name: trimmed,
                startDate: startDate,
                endDate: max(startDate, endDate),
                budgetAmount: parsedBudget,
                currencyCode: homeCurrency,
                excludeFromMonthlyBudget: excludeFromMonthlyBudget,
                symbolName: selectedIcon
            )
            modelContext.insert(trip)
        }
        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    AddTripSheet(homeCurrency: "USD")
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AddTripSheet(homeCurrency: "USD")
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
