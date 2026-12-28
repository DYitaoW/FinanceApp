import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Local CSV and PDF bank/card statement importer with preview, duplicate detection,
/// and selective import straight into SwiftData.
struct StatementImportView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Query(sort: \Transaction.occurredAt, order: .reverse)
    private var existingTransactions: [Transaction]

    @Query(sort: \Category.sortOrder)
    private var categories: [Category]

    @Query private var aliases: [MerchantAlias]

    @State private var showingPicker: Bool = false
    @State private var parsedRows: [StatementImporter.ParsedRow] = []
    @State private var sourceFilename: String?
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    private var selectedCount: Int {
        parsedRows.filter(\.isSelected).count
    }

    private var selectedTotal: Decimal {
        parsedRows.filter(\.isSelected).reduce(Decimal.zero) { partial, row in
            row.direction == .refund ? partial - row.amount : partial + row.amount
        }
    }

    private var duplicateCount: Int {
        parsedRows.filter(\.isPossibleDuplicate).count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Choose file card
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppColor.inset)
                                .frame(width: 40, height: 40)
                            Image(systemName: "doc.badge.plus")
                                .font(.body.weight(.medium))
                                .foregroundStyle(AppColor.sage)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Import Statement")
                                .font(.appMerchant)
                                .foregroundStyle(AppColor.inkPrimary)
                            Text("CSV or PDF bank/card statements")
                                .font(.caption)
                                .foregroundStyle(AppColor.inkSecondary)
                        }

                        Spacer()
                    }

                    Button {
                        errorMessage = nil
                        statusMessage = nil
                        showingPicker = true
                    } label: {
                        Text(parsedRows.isEmpty ? "Choose CSV or PDF" : "Choose Different File")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppMetrics.buttonMinHeight)
                            .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Text("Parsed 100% on this device. Nothing is uploaded anywhere.")
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkTertiary)
                }
                .padding(AppMetrics.cardPadding)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.budgetRed)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColor.budgetRedTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.sage)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                }

                if !parsedRows.isEmpty {
                    // Summary bar
                    HStack(spacing: 10) {
                        miniStat("Found", value: "\(parsedRows.count)")
                        miniStat("Selected", value: "\(selectedCount)")
                        miniStat("Duplicates", value: "\(duplicateCount)")
                    }

                    // Preview Rows
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(sourceFilename?.uppercased() ?? "PREVIEW")
                                .font(.appSectionHeader)
                                .tracking(0.8)
                                .foregroundStyle(AppColor.inkTertiary)
                                .lineLimit(1)

                            Spacer()

                            Button(selectedCount == parsedRows.count ? "Deselect all" : "Select all") {
                                let target = selectedCount != parsedRows.count
                                for i in parsedRows.indices {
                                    parsedRows[i].isSelected = target
                                }
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.sage)
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            ForEach($parsedRows) { $row in
                                let isFirst = row.id == parsedRows.first?.id
                                if !isFirst {
                                    Divider().overlay(AppColor.hairline)
                                }
                                Button {
                                    row.isSelected.toggle()
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: row.isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.body)
                                            .foregroundStyle(row.isSelected ? AppColor.sage : AppColor.inkTertiary)

                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Text(row.merchant)
                                                    .font(.footnote.weight(.medium))
                                                    .foregroundStyle(AppColor.inkPrimary)
                                                    .lineLimit(1)

                                                if row.isPossibleDuplicate {
                                                    Text("Duplicate?")
                                                        .font(.system(size: 9, weight: .semibold))
                                                        .foregroundStyle(AppColor.budgetOrange)
                                                        .padding(.horizontal, 5)
                                                        .padding(.vertical, 2)
                                                        .background(AppColor.budgetOrangeTint, in: Capsule())
                                                }
                                            }

                                            Text(row.date.formatted(.dateTime.month(.abbreviated).day().year()))
                                                .font(.caption2)
                                                .foregroundStyle(AppColor.inkTertiary)
                                        }

                                        Spacer(minLength: 8)

                                        Text(BudgetCalculations.compactCurrency(row.amount, code: row.currencyCode))
                                            .font(.footnote.weight(.semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(row.direction == .refund ? AppColor.refund : AppColor.budgetRed)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                        .clipped()
                    }

                    Button {
                        importSelectedRows()
                    } label: {
                        Text(selectedCount == 0
                             ? "Select rows to import"
                             : "Import \(selectedCount) · \(BudgetCalculations.compactCurrency(max(.zero, selectedTotal), code: homeCurrency))")
                            .font(.appMerchant)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppMetrics.buttonMinHeight)
                            .background(selectedCount == 0 ? AppColor.sage.opacity(0.45) : AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedCount == 0)
                }
            }
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Import Statement")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showingPicker,
            allowedContentTypes: [.commaSeparatedText, .pdf]
        ) { result in
            handleFileSelection(result)
        }
    }

    private func miniStat(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.appCardAmount)
                .monospacedDigit()
                .foregroundStyle(AppColor.inkPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppColor.inkSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func handleFileSelection(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let didAccess = url.startAccessingSecurityScopedResource()
            defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let ext = url.pathExtension.lowercased()
                let rows: [StatementImporter.ParsedRow]
                if ext == "pdf" {
                    rows = try StatementImporter.parsePDF(
                        data: data,
                        defaultCurrency: homeCurrency,
                        existingTransactions: existingTransactions
                    )
                } else {
                    rows = try StatementImporter.parseCSV(
                        data: data,
                        defaultCurrency: homeCurrency,
                        existingTransactions: existingTransactions
                    )
                }
                parsedRows = rows
                sourceFilename = url.lastPathComponent
                errorMessage = nil
                statusMessage = nil
            } catch {
                parsedRows = []
                errorMessage = error.localizedDescription
            }
        case .failure(let error):
            errorMessage = "Could not open file: \(error.localizedDescription)"
        }
    }

    private func importSelectedRows() {
        let toImport = parsedRows.filter(\.isSelected)
        guard !toImport.isEmpty else { return }

        let otherCategory = categories.first { $0.name == "Other" }
        var importedCount = 0

        for row in toImport {
            let lowerMerchant = row.merchant.lowercased()
            let matchedAlias = aliases.first {
                lowerMerchant.contains($0.normalizedPattern) || $0.displayName.lowercased() == lowerMerchant
            }
            let hintedCategory: Category? = row.categoryHint.flatMap { hint in
                categories.first { $0.name.lowercased() == hint.lowercased() }
            }
            let category = matchedAlias?.defaultCategory ?? hintedCategory ?? otherCategory

            let tx = Transaction(
                amount: row.amount,
                currencyCode: row.currencyCode,
                direction: row.direction,
                occurredAt: row.date,
                rawMerchant: row.merchant,
                cleanMerchant: matchedAlias?.displayName ?? row.merchant,
                verificationState: .userConfirmed,
                confidenceScore: 1.0,
                note: "Imported from \(sourceFilename ?? "statement")",
                highestSourcePriority: 2,
                category: category,
                merchantAlias: matchedAlias
            )
            modelContext.insert(tx)
            importedCount += 1
        }

        try? modelContext.save()
        parsedRows = []
        sourceFilename = nil
        statusMessage = importedCount == 1 ? "Imported 1 transaction." : "Imported \(importedCount) transactions."
    }
}

#Preview("Light") {
    NavigationStack {
        StatementImportView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        StatementImportView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
