import Foundation
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Compact single-purpose sheet for adding a manual one-time or recurring expense.
/// Uses a one-shot category fetch and avoids `NavigationStack` / keyboard-toolbar negotiation
/// so the decimal pad and text keyboard open instantly on first tap.
struct AddExpenseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.cardTrackingEnabledKey) private var cardTrackingEnabled: Bool = false

    var defaultDate: Date = Date()
    var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    private enum Field: Hashable {
        case amount
        case name
    }

    @State private var spendingCategories: [Category] = []
    @State private var availableCards: [CardAccount] = []
    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var selectedCategoryID: UUID?
    @State private var selectedCardID: UUID?
    @State private var date: Date = Date()
    @State private var isRecurring: Bool = false
    @State private var frequency: RecurrenceFrequency = .monthly
    @State private var didLoadInitial: Bool = false
    @FocusState private var focusedField: Field?

    private var canSave: Bool {
        !amountText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var showCardPicker: Bool {
        cardTrackingEnabled && !availableCards.isEmpty
    }

    private var sheetHeight: CGFloat {
        var h: CGFloat = isRecurring ? 556 : 504
        if showCardPicker { h += 46 }
        return h
    }

    private var currentAmount: Decimal {
        max(.zero, DecimalParser.parseExactDecimal(amountText) ?? .zero)
    }

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack(spacing: 10) {
                Text("Add Expense")
                    .font(.appScreenTitle)
                    .foregroundStyle(AppColor.inkPrimary)

                Spacer()

                if focusedField != nil {
                    Button("Done") {
                        dismissKeyboard()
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

            // Stepper + Centered Serif Amount + Quick Increment Chips
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        adjustAmount(by: -5)
                    } label: {
                        Image(systemName: "minus")
                            .font(.body.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                            .frame(width: 40, height: 40)
                            .background(AppColor.inset, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Subtract 5")

                    VStack(spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(BudgetCalculations.currencySymbol(for: homeCurrency))
                                .font(.appDisplay(28))
                                .foregroundStyle(AppColor.inkSecondary)

                            TextField("0", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(.appDisplay(38))
                                .monospacedDigit()
                                .multilineTextAlignment(.leading)
                                .foregroundStyle(AppColor.inkPrimary)
                                .focused($focusedField, equals: .amount)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .frame(minWidth: 44, maxWidth: 180)
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        Rectangle()
                            .fill(focusedField == .amount ? AppColor.sage : AppColor.hairline)
                            .frame(width: 132, height: 1)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { focusedField = .amount }

                    Button {
                        adjustAmount(by: 5)
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.medium))
                            .foregroundStyle(AppColor.inkPrimary)
                            .frame(width: 40, height: 40)
                            .background(AppColor.inset, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add 5")
                }

                HStack(spacing: 8) {
                    ForEach([10, 25, 50, 100], id: \.self) { step in
                        Button {
                            adjustAmount(by: Decimal(step))
                        } label: {
                            Text("+\(step)")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )

            // Grouped Fields Card
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("Name")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                    Spacer()
                    TextField("Expense Name", text: $name)
                        .font(.footnote.weight(.medium))
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(AppColor.inkPrimary)
                        .focused($focusedField, equals: .name)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .onSubmit { dismissKeyboard() }
                        .frame(minWidth: 140)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .contentShape(Rectangle())
                .onTapGesture { focusedField = .name }

                Divider().overlay(AppColor.hairline)

                HStack(spacing: 12) {
                    Text("Category")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                    Spacer()
                    Picker("Category", selection: $selectedCategoryID) {
                        ForEach(spendingCategories) { category in
                            Text(category.name).tag(Optional(category.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(AppColor.inkPrimary)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 46)

                if showCardPicker {
                    Divider().overlay(AppColor.hairline)

                    HStack(spacing: 12) {
                        Text("Card")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Picker("Card", selection: $selectedCardID) {
                            Text("None").tag(UUID?.none)
                            ForEach(availableCards) { card in
                                Text(card.displayName).tag(Optional(card.id))
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(AppColor.inkPrimary)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                }

                Divider().overlay(AppColor.hairline)

                DatePicker("Date", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .tint(AppColor.sage)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)

                Divider().overlay(AppColor.hairline)

                AppToggleRow(title: "Recurring", isOn: $isRecurring)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)

                if isRecurring {
                    Divider().overlay(AppColor.hairline)

                    HStack(spacing: 12) {
                        Text("Repeats")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Picker("Repeats", selection: $frequency) {
                            ForEach(RecurrenceFrequency.allCases, id: \.self) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(AppColor.inkPrimary)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                }
            }
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )

            Button {
                save()
            } label: {
                Text(isRecurring ? "Save Recurring" : "Save Expense")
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
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
        .onAppear {
            guard !didLoadInitial else { return }
            didLoadInitial = true
            date = defaultDate
            loadCategories()
        }
    }

    private func loadCategories() {
        let fetched = (try? modelContext.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        let filtered = fetched.filter { $0.name != "Income" && $0.name != "Transfers & Payments" }
        spendingCategories = filtered
        if selectedCategoryID == nil {
            selectedCategoryID = filtered.first?.id
        }
        if cardTrackingEnabled {
            let cards = (try? modelContext.fetch(FetchDescriptor<CardAccount>(sortBy: [SortDescriptor(\.displayName)]))) ?? []
            availableCards = cards.filter { !$0.isHidden }
        }
    }

    private func dismissKeyboard() {
        focusedField = nil
        #if canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
    }

    private func adjustAmount(by delta: Decimal) {
        let updated = max(.zero, currentAmount + delta)
        if updated == .zero {
            amountText = ""
            return
        }
        var value = updated
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        if updated == rounded {
            amountText = NSDecimalNumber(decimal: updated).stringValue
        } else {
            var scaled = updated
            var twoDecimals = Decimal()
            NSDecimalRound(&twoDecimals, &scaled, 2, .plain)
            amountText = String(format: "%.2f", NSDecimalNumber(decimal: twoDecimals).doubleValue)
        }
    }

    private func save() {
        guard let amount = DecimalParser.parseExactDecimal(amountText), amount > 0 else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = trimmed.isEmpty ? "Manual Expense" : trimmed
        let category = spendingCategories.first(where: { $0.id == selectedCategoryID })
        let card = availableCards.first(where: { $0.id == selectedCardID })

        if isRecurring {
            let expense = RecurringExpense(
                name: displayName,
                amount: amount,
                currencyCode: homeCurrency,
                frequency: frequency,
                startDate: date,
                nextDueDate: date,
                isActive: true,
                category: category
            )
            modelContext.insert(expense)

            let calendar = Calendar.current
            let now = Date()
            let endOfToday = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: now) ?? now
            var guardCount = 0
            while expense.nextDueDate <= endOfToday && guardCount < 24 {
                let tx = Transaction(
                    amount: expense.amount,
                    currencyCode: expense.currencyCode,
                    direction: .purchase,
                    occurredAt: expense.nextDueDate,
                    rawMerchant: expense.name,
                    cleanMerchant: expense.name,
                    verificationState: .userConfirmed,
                    confidenceScore: 1.0,
                    note: "Recurring · \(expense.frequency.displayName)",
                    hasVerifiedDate: true,
                    cardAccount: card,
                    category: expense.category
                )
                modelContext.insert(tx)
                expense.nextDueDate = expense.frequency.nextDate(after: expense.nextDueDate, calendar: calendar)
                guardCount += 1
            }
        } else {
            let tx = Transaction(
                amount: amount,
                currencyCode: homeCurrency,
                direction: .purchase,
                occurredAt: date,
                rawMerchant: displayName,
                cleanMerchant: displayName,
                verificationState: .userConfirmed,
                confidenceScore: 1.0,
                hasVerifiedDate: true,
                cardAccount: card,
                category: category
            )
            modelContext.insert(tx)
        }

        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    AddExpenseSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AddExpenseSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
