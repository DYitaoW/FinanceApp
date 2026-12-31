import SwiftData
import SwiftUI

/// Submenu hosting debug/testing tools so the main Settings screen stays clean.
struct DeveloperToolsView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \RawCaptureEvent.receivedAt, order: .reverse)
    private var allEvents: [RawCaptureEvent]

    @State private var statusMessage: String?

    private var filteredEvents: [RawCaptureEvent] {
        allEvents.filter { $0.processingStatus == .filteredOut }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.sage)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                }

                MockDataCard(statusMessage: $statusMessage)

                AIDiagnosticCard()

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
            .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Developer Tools")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Light") {
    NavigationStack {
        DeveloperToolsView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        DeveloperToolsView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
