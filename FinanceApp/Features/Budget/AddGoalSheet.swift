import Foundation
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Compact sheet for adding a new Savings Goal.
struct AddGoalSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    private enum Field: Hashable {
        case name
        case target
    }

    @State private var name: String = ""
    @State private var targetText: String = ""
    @FocusState private var focusedField: Field?

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 10) {
                    Text("New Goal")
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
                        TextField("Emergency Fund", text: $name)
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

                    HStack(spacing: 8) {
                        Text("Target")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkTertiary)
                        TextField("5000", text: $targetText)
                            .keyboardType(.decimalPad)
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                            .focused($focusedField, equals: .target)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .frame(minWidth: 110)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                    .onTapGesture { focusedField = .target }
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                Button {
                    save()
                } label: {
                    Text("Create Goal")
                        .font(.appMerchant)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: AppMetrics.buttonMinHeight)
                        .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
                .disabled(!canSave)
                .opacity(canSave ? 1.0 : 0.5)
            }
            .padding(.horizontal, AppMetrics.screenMargin)
            .padding(.top, 20)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.height(260)])
        .presentationDragIndicator(.visible)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let target = DecimalParser.parseExactDecimal(targetText), target > 0 else { return }
        modelContext.insert(SavingsGoal(name: trimmed, targetAmount: target))
        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    AddGoalSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AddGoalSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
