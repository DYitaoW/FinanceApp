import SwiftUI

/// Horizontal filter options matching CategoryBudgetsView's compact capsule menu pattern.
enum TransactionFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case purchases = "Purchases"
    case refunds = "Refunds"
    case auto = "Auto"
    case manual = "Manual"
    case reviewed = "Reviewed"
    case foreignFX = "FX"

    var id: String { rawValue }

    func matches(_ tx: Transaction, homeCurrency: String, query: String = "") -> Bool {
        let matchesFilter: Bool
        switch self {
        case .all:
            matchesFilter = true
        case .purchases:
            matchesFilter = tx.direction == .purchase
        case .refunds:
            matchesFilter = tx.direction == .refund || tx.direction == .income
        case .auto:
            matchesFilter = tx.originBadge == "Auto"
        case .manual:
            matchesFilter = tx.originBadge == "Manual"
        case .reviewed:
            matchesFilter = tx.originBadge == "Reviewed"
        case .foreignFX:
            matchesFilter = tx.currencyCode.uppercased() != homeCurrency.uppercased()
        }

        guard matchesFilter else { return false }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return true }

        let tagNeedle = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        let matchesTag = !tagNeedle.isEmpty && tx.tags.contains { $0.lowercased().contains(tagNeedle) }

        let amountString = NSDecimalNumber(decimal: tx.amount).stringValue.lowercased()
        return tx.cleanMerchant.lowercased().contains(trimmed)
            || tx.rawMerchant.lowercased().contains(trimmed)
            || (tx.category?.name.lowercased().contains(trimmed) ?? false)
            || (tx.note?.lowercased().contains(trimmed) ?? false)
            || matchesTag
            || (tx.cardAccount?.shortLabel?.lowercased().contains(trimmed) ?? false)
            || (tx.cardAccount?.displayName.lowercased().contains(trimmed) ?? false)
            || (tx.cardAccount?.trimmedGroupName?.lowercased().contains(trimmed) ?? false)
            || amountString.contains(trimmed)
    }
}

/// Compact search bar paired with a `Filter` dropdown menu matching `CategoryBudgetsView`'s `Sort` pill.
struct TransactionFilterBar: View {
    @Binding var selection: TransactionFilter
    @Binding var searchText: String
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppColor.inkTertiary)

                TextField("Search purchases", text: $searchText)
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkPrimary)
                    .focused($isSearchFocused)
                    .autocorrectionDisabled()
                    .submitLabel(.search)

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(AppColor.surface, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(isSearchFocused ? AppColor.sage.opacity(0.65) : AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
            .contentShape(Capsule())
            .onTapGesture {
                isSearchFocused = true
            }

            Menu {
                ForEach(TransactionFilter.allCases) { option in
                    Button {
                        selection = option
                    } label: {
                        if selection == option {
                            Label(option.rawValue, systemImage: "checkmark")
                        } else {
                            Text(option.rawValue)
                        }
                    }
                }
            } label: {
                Label(
                    selection == .all ? "Filter" : selection.rawValue,
                    systemImage: "line.3.horizontal.decrease"
                )
                .font(.appPill)
                .foregroundStyle(selection == .all ? AppColor.inkPrimary : .white)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(selection == .all ? AppColor.surface : AppColor.sage, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(selection == .all ? AppColor.hairline : AppColor.sage, lineWidth: AppMetrics.hairlineWidth)
                )
            }
        }
        .padding(.horizontal, AppMetrics.screenMargin)
    }
}

#Preview("Light") {
    @Previewable @State var filter: TransactionFilter = .all
    @Previewable @State var query: String = ""
    TransactionFilterBar(selection: $filter, searchText: $query)
        .padding(.vertical)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    @Previewable @State var filter: TransactionFilter = .purchases
    @Previewable @State var query: String = "Coffee"
    TransactionFilterBar(selection: $filter, searchText: $query)
        .padding(.vertical)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
