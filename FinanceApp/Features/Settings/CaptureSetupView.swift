import SwiftData
import SwiftUI

/// Submenu containing Shortcuts setup instructions and live capture source counts.
struct CaptureSetupView: View {
    @Query(sort: \RawCaptureEvent.receivedAt, order: .reverse)
    private var allEvents: [RawCaptureEvent]

    private var hasRedactedPreviews: Bool {
        allEvents.contains {
            $0.processingStatus == .needsReview && ($0.filterReason?.contains("preview") == true)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if hasRedactedPreviews {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hidden previews")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppColor.budgetOrange)
                        Text("Enable Show Previews for bank alerts.")
                            .font(.caption)
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(AppColor.budgetOrangeTint, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                }

                VStack(spacing: 0) {
                    row(for: .notification, title: "Notifications", subtitle: "Bank & store apps")
                    Divider().overlay(AppColor.hairline)
                    row(for: .wallet, title: "Apple Pay", subtitle: "Wallet tap trigger")
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                ShortcutsSetupCard()
            }
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Capture Sources")
        .navigationBarTitleDisplayMode(.inline)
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
    NavigationStack {
        CaptureSetupView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        CaptureSetupView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
