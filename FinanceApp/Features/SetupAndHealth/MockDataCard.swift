import SwiftData
import SwiftUI

/// Developer card to populate 14 months of realistic mock history and current data,
/// or wipe all local records cleanly after testing graphs and widgets.
struct MockDataCard: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Binding var statusMessage: String?

    @State private var isWorking: Bool = false
    @State private var showReplaceDialog: Bool = false
    @State private var showClearAlert: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MOCK DATA")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                Spacer()

                Text("14 MO HISTORY")
                    .font(.appPill)
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppColor.inset, in: Capsule())
            }

            Text("Fill the app with realistic transactions across 14 months, budgets, savings goals, recurring bills, trips, and review items to test graphs and widgets.")
                .font(.caption)
                .foregroundStyle(AppColor.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    handleFillTap()
                } label: {
                    HStack(spacing: 6) {
                        if isWorking {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "chart.bar.doc.horizontal")
                        }
                        Text(isWorking ? "Seeding…" : "Fill Mock Data")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
                .disabled(isWorking)

                Button(role: .destructive) {
                    showClearAlert = true
                } label: {
                    Text("Clear Data")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.budgetRed)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(AppColor.budgetRedTint, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
                .disabled(isWorking)
            }
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
        .confirmationDialog(
            "Existing Data Found",
            isPresented: $showReplaceDialog,
            titleVisibility: .visible
        ) {
            Button("Replace All with Mock Data", role: .destructive) {
                runSeed(replaceExisting: true)
            }
            Button("Add Mock Data Alongside Existing") {
                runSeed(replaceExisting: false)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Replacing clears current transactions, budgets, goals, bills, and trips before loading fresh mock history.")
        }
        .alert("Clear All Data?", isPresented: $showClearAlert) {
            Button("Clear Everything", role: .destructive) {
                runClear()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes all transactions, budgets, savings goals, bills, trips, reviews, and rules on this device.")
        }
    }

    private func handleFillTap() {
        if MockDataSeeder.existingTransactionCount(in: modelContext) > 0 {
            showReplaceDialog = true
        } else {
            runSeed(replaceExisting: true)
        }
    }

    private func runSeed(replaceExisting: Bool) {
        isWorking = true
        Task { @MainActor in
            defer { isWorking = false }
            do {
                let summary = try MockDataSeeder.seedFullHistory(
                    in: modelContext,
                    homeCurrency: homeCurrency,
                    replaceExisting: replaceExisting
                )
                statusMessage = summary.displayText
            } catch {
                statusMessage = "Failed to seed mock data: \(error.localizedDescription)"
            }
        }
    }

    private func runClear() {
        isWorking = true
        Task { @MainActor in
            defer { isWorking = false }
            do {
                try MockDataSeeder.clearAllEntities(in: modelContext, keepDefaultCategories: false)
                statusMessage = "Cleared all local data and refreshed widgets."
            } catch {
                statusMessage = "Failed to clear data: \(error.localizedDescription)"
            }
        }
    }
}

#Preview("Light") {
    MockDataCard(statusMessage: .constant(nil))
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    MockDataCard(statusMessage: .constant(nil))
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
