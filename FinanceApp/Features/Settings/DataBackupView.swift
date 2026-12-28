import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Local backup, CSV export, and JSON restore screen (on-device only, no iCloud yet).
struct DataBackupView: View {
    @Environment(\.modelContext) private var modelContext

    @Query private var transactions: [Transaction]
    @Query private var goals: [SavingsGoal]
    @Query private var aliases: [MerchantAlias]

    @State private var exportDoc: ExportedDataDocument?
    @State private var exportType: UTType = .json
    @State private var exportFilename: String = "Kandy-Backup"
    @State private var showingExporter: Bool = false
    @State private var showingImporter: Bool = false
    @State private var pendingRestoreData: Data?
    @State private var showingRestoreConfirm: Bool = false
    @State private var statusMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Summary counts
                HStack(spacing: 10) {
                    statTile("Transactions", value: "\(transactions.count)")
                    statTile("Goals", value: "\(goals.count)")
                    statTile("Merchants", value: "\(aliases.count)")
                }

                // Actions Card
                VStack(spacing: 0) {
                    actionRow(
                        icon: "arrow.down.doc",
                        title: "Save Backup (JSON)",
                        subtitle: "Full local snapshot",
                        tint: AppColor.sage
                    ) {
                        prepareJSONExport()
                    }

                    Divider().overlay(AppColor.hairline)

                    actionRow(
                        icon: "tablecells",
                        title: "Export Transactions (CSV)",
                        subtitle: "Spreadsheet compatible",
                        tint: AppColor.inkPrimary
                    ) {
                        prepareCSVExport()
                    }

                    Divider().overlay(AppColor.hairline)

                    NavigationLink {
                        StatementImportView()
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppColor.inset)
                                    .frame(width: 36, height: 36)
                                Image(systemName: "doc.badge.plus")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppColor.sage)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Import Statement (CSV / PDF)")
                                    .font(.appMerchant)
                                    .foregroundStyle(AppColor.inkPrimary)
                                Text("Backfill bank or card statements")
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkSecondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
                    .buttonStyle(.plain)

                    Divider().overlay(AppColor.hairline)

                    actionRow(
                        icon: "arrow.up.doc",
                        title: "Restore from Backup",
                        subtitle: "Load a saved JSON file",
                        tint: AppColor.budgetOrange
                    ) {
                        showingImporter = true
                    }
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                Text("Stored on this device only. No iCloud sync yet.")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkTertiary)
                    .padding(.horizontal, 4)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.sage)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                }
            }
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Backup & Export")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $showingExporter,
            document: exportDoc,
            contentType: exportType,
            defaultFilename: exportFilename
        ) { result in
            switch result {
            case .success:
                statusMessage = exportType == .json ? "Backup saved." : "CSV exported."
            case .failure(let error):
                statusMessage = "Export failed: \(error.localizedDescription)"
            }
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.json]
        ) { result in
            switch result {
            case .success(let url):
                let didAccess = url.startAccessingSecurityScopedResource()
                defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    pendingRestoreData = data
                    showingRestoreConfirm = true
                } else {
                    statusMessage = "Could not read backup file."
                }
            case .failure(let error):
                statusMessage = "Import failed: \(error.localizedDescription)"
            }
        }
        .alert("Replace current data?", isPresented: $showingRestoreConfirm) {
            Button("Cancel", role: .cancel) { pendingRestoreData = nil }
            Button("Restore", role: .destructive) {
                guard let data = pendingRestoreData else { return }
                pendingRestoreData = nil
                do {
                    let summary = try DataBackupService.restore(from: data, into: modelContext)
                    statusMessage = "Restored \(summary.transactions) transactions, \(summary.goals) goals, \(summary.rules) rules."
                } catch {
                    statusMessage = "Restore failed: \(error.localizedDescription)"
                }
            }
        } message: {
            Text("Restoring replaces all local transactions, budgets, goals, and rules with the saved backup.")
        }
    }

    private func statTile(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.appCardAmount)
                .monospacedDigit()
                .foregroundStyle(AppColor.inkPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppColor.inkTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func actionRow(
        icon: String,
        title: String,
        subtitle: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppColor.inset)
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColor.inkTertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func prepareJSONExport() {
        do {
            let data = try DataBackupService.makeJSONData(from: modelContext)
            exportDoc = ExportedDataDocument(data: data)
            exportType = .json
            exportFilename = "Kandy-Backup-\(dateStamp())"
            showingExporter = true
        } catch {
            statusMessage = "Backup failed: \(error.localizedDescription)"
        }
    }

    private func prepareCSVExport() {
        do {
            let data = try DataBackupService.makeCSVData(from: modelContext)
            exportDoc = ExportedDataDocument(data: data)
            exportType = .commaSeparatedText
            exportFilename = "Kandy-Transactions-\(dateStamp())"
            showingExporter = true
        } catch {
            statusMessage = "CSV failed: \(error.localizedDescription)"
        }
    }

    private func dateStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}

#Preview("Light") {
    NavigationStack {
        DataBackupView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        DataBackupView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
