import SwiftData
import SwiftUI

struct FilteredOutLogView: View {
    let events: [RawCaptureEvent]
    let modelContainer: ModelContainer
    let onRescue: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FILTERED OUT · \(events.count)")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            if events.isEmpty {
                Text("None ignored")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            } else {
                ForEach(events.prefix(10)) { event in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(event.combinedDisplayText)
                            .font(.appRawAlert)
                            .foregroundStyle(AppColor.inkSecondary)
                            .lineLimit(3)

                        HStack {
                            Text(event.filterReason ?? "filtered")
                                .font(.appPill)
                                .foregroundStyle(AppColor.inkTertiary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(AppColor.inset, in: Capsule())

                            Spacer()

                            Button("Not spam?") {
                                Task {
                                    let coordinator = IngestionCoordinator(modelContainer: modelContainer)
                                    if let res = try? await coordinator.rescueFilteredEvent(id: event.id) {
                                        onRescue(res.message)
                                    }
                                }
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.sage)
                        }
                    }
                    .padding(12)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                }
            }
        }
    }
}

#Preview {
    let container = PreviewFixtures.populatedContainer()
    let filtered = (try? container.mainContext.fetch(FetchDescriptor<RawCaptureEvent>()))?.filter {
        $0.processingStatus == .filteredOut
    } ?? []
    FilteredOutLogView(events: filtered, modelContainer: container) { _ in }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .modelContainer(container)
}
