import Foundation
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Compact sheet for creating a custom spending category with a name, popup icon grid picker,
/// and optional monthly limit.
struct NewCategorySheet: View {
    private enum Field: Hashable {
        case name
        case limit
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query private var budgetRules: [BudgetRule]

    var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @State private var name: String = ""
    @State private var selectedSymbol: String = "pawprint"
    @State private var showingIconPicker: Bool = false
    @State private var isUnlimited: Bool = true
    @State private var limitText: String = "150"
    @FocusState private var focusedField: Field?

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var sheetHeight: CGFloat {
        isUnlimited ? 344 : 392
    }

    private var currentIconOption: IconPickerSheet.IconOption {
        IconPickerSheet.option(for: selectedSymbol)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 10) {
                    Text("New Category")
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

                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Text("Name")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        TextField("Pets", text: $name)
                            .font(.footnote.weight(.medium))
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                            .focused($focusedField, equals: .name)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.words)
                            .frame(minWidth: 140)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                    .onTapGesture { focusedField = .name }

                    Divider().overlay(AppColor.hairline)

                    Button {
                        focusedField = nil
                        showingIconPicker = true
                    } label: {
                        HStack(spacing: 10) {
                            Text("Icon")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            HStack(spacing: 6) {
                                Image(systemName: currentIconOption.symbol)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppColor.sage)
                                    .frame(width: 26, height: 26)
                                    .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                Text(currentIconOption.label)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppColor.inkPrimary)
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColor.inkTertiary)
                            }
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Divider().overlay(AppColor.hairline)

                    AppToggleRow(title: "Unlimited", isOn: $isUnlimited)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)

                    if !isUnlimited {
                        Divider().overlay(AppColor.hairline)

                        HStack(spacing: 8) {
                            Text("Monthly limit")
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkSecondary)
                            Spacer()
                            Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkTertiary)
                            TextField("150", text: $limitText)
                                .keyboardType(.decimalPad)
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(AppColor.inkPrimary)
                                .focused($focusedField, equals: .limit)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .frame(minWidth: 90)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .contentShape(Rectangle())
                        .onTapGesture { focusedField = .limit }
                    }
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                Button {
                    createCategory()
                } label: {
                    Text("Create Category")
                        .font(.appMerchant)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: AppMetrics.buttonMinHeight)
                        .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
                .disabled(!canCreate)
                .opacity(canCreate ? 1.0 : 0.5)
            }
            .padding(.horizontal, AppMetrics.screenMargin)
            .padding(.top, 20)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingIconPicker) {
                IconPickerSheet(selectedSymbol: $selectedSymbol)
            }
        }
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
    }

    private func createCategory() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let nextOrder = (categories.map(\.sortOrder).max() ?? 10) + 1
        let category = Category(
            name: trimmed,
            symbolName: selectedSymbol,
            colorToken: "sage",
            isSystem: false,
            sortOrder: nextOrder
        )
        modelContext.insert(category)

        let limit: Decimal = isUnlimited ? .zero : max(.zero, DecimalParser.parseExactDecimal(limitText) ?? .zero)
        let rule = BudgetRule(monthlyLimit: limit, category: category)
        modelContext.insert(rule)

        if let overallCap = budgetRules.first(where: \.isOverallCap)?.monthlyLimit, overallCap > 0, limit > 0 {
            var allRules = budgetRules
            allRules.append(rule)
            BudgetCalculations.reconcileOtherBudget(overallCap: overallCap, rules: allRules)
        }

        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    NewCategorySheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NewCategorySheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
