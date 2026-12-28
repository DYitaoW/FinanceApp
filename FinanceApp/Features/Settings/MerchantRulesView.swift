import Foundation
import SwiftData
import SwiftUI

/// Lets users view, add, and remove merchant → category rules (`MerchantAlias`).
struct MerchantRulesView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \MerchantAlias.displayName)
    private var aliases: [MerchantAlias]

    @Query(sort: \Category.sortOrder)
    private var categories: [Category]

    @State private var searchText: String = ""
    @State private var showingAddSheet: Bool = false

    private var filteredAliases: [MerchantAlias] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return aliases }
        return aliases.filter {
            $0.displayName.lowercased().contains(q)
                || $0.normalizedPattern.lowercased().contains(q)
                || ($0.defaultCategory?.name.lowercased().contains(q) ?? false)
        }
    }

    var body: some View {
        List {
            if filteredAliases.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(aliases.isEmpty ? "No merchant rules yet" : "No matches")
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)
                    Text("Tap + to map a merchant to a category.")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AppMetrics.cardPadding)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
                .listRowInsets(EdgeInsets(top: 12, leading: AppMetrics.screenMargin, bottom: 12, trailing: AppMetrics.screenMargin))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                ForEach(filteredAliases) { alias in
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppColor.inset)
                                .frame(width: 34, height: 34)
                            Image(systemName: alias.defaultCategory?.symbolName ?? "tag")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkSecondary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(alias.displayName)
                                    .font(.appMerchant)
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .lineLimit(1)

                                if alias.createdByUser {
                                    Text("Learned")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(AppColor.sage)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(AppColor.sageTint, in: Capsule())
                                }
                            }

                            Text(alias.defaultCategory?.name ?? "Other")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkSecondary)
                        }

                        Spacer()

                        Text("\(alias.matchCount)×")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .listRowInsets(EdgeInsets(top: 3, leading: AppMetrics.screenMargin, bottom: 3, trailing: AppMetrics.screenMargin))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            modelContext.delete(alias)
                            try? modelContext.save()
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                        .tint(AppColor.budgetRed)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(AppColor.canvas)
        .searchable(text: $searchText, prompt: "Search merchants")
        .navigationTitle("Merchant Rules")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .accessibilityLabel("Add merchant rule")
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            AddMerchantRuleSheet(categories: categories)
        }
    }
}

private struct AddMerchantRuleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let categories: [Category]

    @State private var merchantText: String = ""
    @State private var selectedCategoryName: String = "Other"

    private var canSave: Bool {
        !merchantText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("New Merchant")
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

                VStack(spacing: 0) {
                    HStack {
                        Text("Merchant")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                        TextField("Blue Bottle", text: $merchantText)
                            .font(.footnote.weight(.medium))
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                            .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)

                    Divider().overlay(AppColor.hairline)

                    HStack {
                        Text("Category")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkSecondary)
                        Spacer()
                        Picker("Category", selection: $selectedCategoryName) {
                            ForEach(categories) { cat in
                                Text(cat.name).tag(cat.name)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(AppColor.inkPrimary)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                Button {
                    save()
                } label: {
                    Text("Save Rule")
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
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppColor.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                if let first = categories.first(where: { $0.name == "Dining" }) ?? categories.first {
                    selectedCategoryName = first.name
                }
            }
        }
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.height(290)])
        .presentationDragIndicator(.visible)
    }

    private func save() {
        let trimmed = merchantText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pattern = MerchantNormalizer.normalizedPattern(for: trimmed)
        let cat = categories.first { $0.name == selectedCategoryName }
        let descriptor = FetchDescriptor<MerchantAlias>(predicate: #Predicate { $0.normalizedPattern == pattern })
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.displayName = trimmed
            existing.defaultCategory = cat
            existing.createdByUser = true
            existing.isAISuggested = false
            existing.lastUsedAt = Date()
        } else {
            modelContext.insert(
                MerchantAlias(
                    normalizedPattern: pattern,
                    displayName: trimmed,
                    defaultCategory: cat,
                    createdByUser: true,
                    isAISuggested: false
                )
            )
        }
        try? modelContext.save()
        dismiss()
    }
}

#Preview("Light") {
    NavigationStack {
        MerchantRulesView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        MerchantRulesView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
