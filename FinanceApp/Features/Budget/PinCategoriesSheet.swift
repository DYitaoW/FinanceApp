import Foundation
import SwiftData
import SwiftUI

/// Compact sheet allowing users to pin real spending categories onto the main Budget screen
/// right below the hero card.
struct PinCategoriesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @AppStorage(AppPreferences.pinnedCategoryIDsKey) private var pinnedIDsRaw: String = ""

    @Query private var budgetRules: [BudgetRule]

    private var availableCategories: [Category] {
        var seen: Set<UUID> = []
        return budgetRules
            .compactMap { rule -> Category? in
                guard !rule.isOverallCap, let cat = rule.category else { return nil }
                guard seen.insert(cat.id).inserted else { return nil }
                return cat
            }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    private var pinnedIDs: Set<String> {
        Set(pinnedIDsRaw.split(separator: ",").map(String.init).filter { !$0.isEmpty })
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Text("Pin Categories")
                        .font(.appScreenTitle)
                        .foregroundStyle(AppColor.inkPrimary)

                    Spacer()

                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.inkSecondary)
                            .frame(width: 32, height: 32)
                            .background(AppColor.inset, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, AppMetrics.screenMargin)
                .padding(.top, 20)
                .padding(.bottom, 16)

                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(availableCategories.enumerated()), id: \.element.id) { idx, category in
                            let key = category.id.uuidString
                            let isPinned = pinnedIDs.contains(key)

                            Button {
                                togglePin(key)
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(isPinned ? AppColor.sageTint : AppColor.inset)
                                            .frame(width: 34, height: 34)
                                        Image(systemName: category.symbolName)
                                            .font(.footnote.weight(.medium))
                                            .foregroundStyle(isPinned ? AppColor.sage : AppColor.inkPrimary)
                                    }

                                    Text(category.name)
                                        .font(.appMerchant)
                                        .foregroundStyle(AppColor.inkPrimary)

                                    Spacer()

                                    Image(systemName: isPinned ? "pin.fill" : "pin")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(isPinned ? AppColor.sage : AppColor.inkTertiary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if idx < availableCategories.count - 1 {
                                Divider()
                                    .overlay(AppColor.hairline)
                                    .padding(.leading, 60)
                            }
                        }
                    }
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .padding(.horizontal, AppMetrics.screenMargin)
                    .padding(.bottom, 20)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func togglePin(_ key: String) {
        var set = pinnedIDs
        if set.contains(key) {
            set.remove(key)
        } else {
            set.insert(key)
        }
        pinnedIDsRaw = set.sorted().joined(separator: ",")
        WidgetSnapshotStore.buildAndSave(container: modelContext.container)
    }
}

#Preview("Light") {
    PinCategoriesSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    PinCategoriesSheet()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
