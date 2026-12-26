import Foundation
import SwiftData
import SwiftUI

/// Combined Settings, Capture Sources, Setup, and Diagnostics tab.
/// See `docs/pages/settings.md` for planned sub-pages.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \RawCaptureEvent.receivedAt, order: .reverse)
    private var allEvents: [RawCaptureEvent]

    @State private var statusMessage: String?

    private var filteredEvents: [RawCaptureEvent] {
        allEvents.filter { $0.processingStatus == .filteredOut }
    }

    private var hasRedactedPreviews: Bool {
        allEvents.contains {
            $0.processingStatus == .needsReview && ($0.filterReason?.contains("preview") == true)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Settings")
                        .font(.appScreenTitle)
                        .foregroundStyle(AppColor.inkPrimary)

                    if hasRedactedPreviews {
                        redactedWarningBanner
                    }

                    sourcesCard

                    AIDiagnosticCard()

                    ShortcutsSetupCard()

                    CurrencySettingsCard(
                        modelContainer: modelContext.container,
                        statusMessage: $statusMessage
                    )

                    MockNotificationCard()

                    TestCaptureSimulatorCard(
                        modelContainer: modelContext.container,
                        statusMessage: $statusMessage
                    )

                    FilteredOutLogView(
                        events: filteredEvents,
                        modelContainer: modelContext.container
                    ) { message in
                        statusMessage = message
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AppMetrics.screenMargin)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppColor.canvas)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var redactedWarningBanner: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Hidden previews")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(AppColor.terracotta)
            Text("Enable Show Previews for bank alerts.")
                .font(.caption)
                .foregroundStyle(AppColor.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AppColor.terracottaTint, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
    }

    private var sourcesCard: some View {
        VStack(spacing: 0) {
            row(for: .notification, title: "Notifications", subtitle: "Bank, Wallet, Mail & Messages")
            Divider().overlay(AppColor.hairline)
            row(for: .wallet, title: "Apple Pay", subtitle: "Wallet tap trigger")
        }
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func row(for type: CaptureSourceType, title: String, subtitle: String) -> some View {
        let matching = allEvents.filter { $0.sourceType == type }
        return SourceStatusRow(
            title: title,
            subtitle: subtitle,
            eventCount: matching.count,
            latestDate: matching.first?.receivedAt
        )
    }
}

#Preview("Light") {
    SettingsView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    SettingsView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
