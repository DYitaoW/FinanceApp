import Foundation
import SwiftData
import SwiftUI

/// Lets users view, add, remove, and retroactively apply merchant → category rules (`MerchantAlias`).
struct MerchantRulesView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \MerchantAlias.displayName)
    private var aliases: [MerchantAlias]

    @Query(sort: \Category.sortOrder)
    private var categories: [Category]

    @State private var searchText: String = ""
    @State private var showingAddSheet: Bool = false
    @State private var statusMessage: String?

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
            if let statusMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(AppColor.sage)
                    Text(statusMessage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .listRowInsets(EdgeInsets(top: 6, leading: AppMetrics.screenMargin, bottom: 4, trailing: AppMetrics.screenMargin))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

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
                    .contextMenu {
                        Button("Apply to Past Matches", systemImage: "clock.arrow.circlepath") {
                            let updated = Self.applyRule(
                                pattern: alias.normalizedPattern,
                                displayName: alias.displayName,
                                category: alias.defaultCategory,
                                alias: alias,
                                modelContext: modelContext
                            )
                            showStatus(updated == 0
                                ? "No past matches needed updates for \(alias.displayName)."
                                : "Updated \(updated) past \(updated == 1 ? "transaction" : "transactions") for \(alias.displayName).")
                        }

                        Button("Remove Rule", systemImage: "trash", role: .destructive) {
                            modelContext.delete(alias)
                            try? modelContext.save()
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            let updated = Self.applyRule(
                                pattern: alias.normalizedPattern,
                                displayName: alias.displayName,
                                category: alias.defaultCategory,
                                alias: alias,
                                modelContext: modelContext
                            )
                            showStatus(updated == 0
                                ? "All \(alias.displayName) matches are already up to date."
                                : "Updated \(updated) past \(updated == 1 ? "transaction" : "transactions").")
                        } label: {
                            Label("Apply Past", systemImage: "clock.arrow.circlepath")
                        }
                        .tint(AppColor.sage)
                    }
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
            AddMerchantRuleSheet(categories: categories) { message in
                showStatus(message)
            }
        }
    }

    private func showStatus(_ message: String) {
        withAnimation(.easeOut(duration: 0.2)) {
            statusMessage = message
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.5))
            withAnimation(.easeInOut(duration: 0.25)) {
                if statusMessage == message { statusMessage = nil }
            }
        }
    }

    /// Returns active transactions whose normalized raw or clean merchant matches `pattern`.
    static func matchingTransactions(pattern: String, in transactions: [Transaction]) -> [Transaction] {
        let needle = pattern.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard needle.count >= 2 else { return [] }
        return transactions.filter { tx in
            guard tx.verificationState != .mergedArchive && tx.verificationState != .discarded else { return false }
            let normRaw = MerchantNormalizer.normalizedPattern(for: tx.rawMerchant)
            let normClean = MerchantNormalizer.normalizedPattern(for: tx.cleanMerchant)
            if normRaw == needle || normClean == needle { return true }
            if needle.count >= 4 {
                return normRaw.contains(needle) || normClean.contains(needle)
            }
            return false
        }
    }

    /// Retroactively applies a rule's display name and category to matching past transactions.
    @discardableResult
    static func applyRule(
        pattern: String,
        displayName: String,
        category: Category?,
        alias: MerchantAlias?,
        modelContext: ModelContext
    ) -> Int {
        let all = (try? modelContext.fetch(FetchDescriptor<Transaction>())) ?? []
        let matches = matchingTransactions(pattern: pattern, in: all)
        var updatedCount = 0

        for tx in matches {
            let needsName = tx.cleanMerchant != displayName
            let needsCategory = category != nil && tx.category?.id != category?.id
            let needsAlias = alias != nil && tx.merchantAlias?.id != alias?.id
            if needsName || needsCategory || needsAlias {
                tx.cleanMerchant = displayName
                if let category {
                    tx.category = category
                    tx.isCategoryAISuggested = false
                }
                if let alias {
                    tx.merchantAlias = alias
                }
                tx.updatedAt = Date()
                updatedCount += 1
            }
        }

        if let alias, matches.count > alias.matchCount {
            alias.matchCount = matches.count
            alias.lastUsedAt = Date()
        }

        if updatedCount > 0 {
            try? modelContext.save()
        }
        return updatedCount
    }
}

private struct AddMerchantRuleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let categories: [Category]
    var onSaved: (String) -> Void = { _ in }

    @State private var merchantText: String = ""
    @State private var selectedCategoryName: String = "Other"
    @State private var applyToPastMatches: Bool = true
    @State private var cachedTransactions: [Transaction] = []

    private var trimmedMerchant: String {
        merchantText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var normalizedPattern: String {
        MerchantNormalizer.normalizedPattern(for: trimmedMerchant)
    }

    private var matchingPastCount: Int {
        guard normalizedPattern.count >= 2 else { return 0 }
        return MerchantRulesView.matchingTransactions(pattern: normalizedPattern, in: cachedTransactions).count
    }

    private var canSave: Bool {
        !trimmedMerchant.isEmpty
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

                    Divider().overlay(AppColor.hairline)

                    VStack(alignment: .leading, spacing: 2) {
                        AppToggleRow(title: "Apply to past matches", isOn: $applyToPastMatches)
                        if normalizedPattern.count >= 2 {
                            Text(matchingPastCount == 0
                                 ? "No matching past transactions yet."
                                 : "Matches \(matchingPastCount) past \(matchingPastCount == 1 ? "transaction" : "transactions").")
                                .font(.caption2)
                                .foregroundStyle(matchingPastCount > 0 ? AppColor.sage : AppColor.inkTertiary)
                                .padding(.bottom, 8)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                Button {
                    save()
                } label: {
                    Text(applyToPastMatches && matchingPastCount > 0 ? "Save & Apply (\(matchingPastCount))" : "Save Rule")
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
            .task {
                if let first = categories.first(where: { $0.name == "Dining" }) ?? categories.first {
                    selectedCategoryName = first.name
                }
                cachedTransactions = (try? modelContext.fetch(FetchDescriptor<Transaction>())) ?? []
            }
        }
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.height(358)])
        .presentationDragIndicator(.visible)
    }

    private func save() {
        let trimmed = trimmedMerchant
        guard !trimmed.isEmpty else { return }
        let pattern = MerchantNormalizer.normalizedPattern(for: trimmed)
        let cat = categories.first { $0.name == selectedCategoryName }
        let descriptor = FetchDescriptor<MerchantAlias>(predicate: #Predicate { $0.normalizedPattern == pattern })
        let savedAlias: MerchantAlias
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.displayName = trimmed
            existing.defaultCategory = cat
            existing.createdByUser = true
            existing.isAISuggested = false
            existing.lastUsedAt = Date()
            savedAlias = existing
        } else {
            let created = MerchantAlias(
                normalizedPattern: pattern,
                displayName: trimmed,
                defaultCategory: cat,
                createdByUser: true,
                isAISuggested: false
            )
            modelContext.insert(created)
            savedAlias = created
        }
        try? modelContext.save()

        if applyToPastMatches {
            let updated = MerchantRulesView.applyRule(
                pattern: pattern,
                displayName: trimmed,
                category: cat,
                alias: savedAlias,
                modelContext: modelContext
            )
            onSaved(updated == 0
                ? "Saved rule for \(trimmed)."
                : "Saved \(trimmed) · updated \(updated) past \(updated == 1 ? "transaction" : "transactions").")
        } else {
            onSaved("Saved rule for \(trimmed).")
        }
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
