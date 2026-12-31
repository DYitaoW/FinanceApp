import SwiftData
import SwiftUI

/// Live in-app gallery displaying all Home Screen widgets, Lock Screen concepts,
/// and Trip Live Activity powered by the user's real `WidgetSnapshotStore` data.
struct WidgetGalleryView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.hideWidgetAmountsKey) private var hideWidgetAmounts: Bool = false

    @State private var snapshot: WidgetSnapshot = WidgetSnapshotStore.load() ?? .sample

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppColor.inset)
                                .frame(width: 36, height: 36)
                            Image(systemName: "eye.slash")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(hideWidgetAmounts ? AppColor.sage : AppColor.inkPrimary)
                        }
                        AppToggleRow(title: "Hide amounts on widgets", isOn: $hideWidgetAmounts)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                Text("SMALL (2×2)")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                HStack(spacing: 12) {
                    DailyPaceWidgetCard(snapshot: snapshot)
                    TodayQuickActionsWidgetCard(snapshot: snapshot)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 12) {
                    CategoryFocusWidgetCard(snapshot: snapshot)
                    SpendingMixWidgetCard(snapshot: snapshot)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 12) {
                    PeriodOverviewSmallCard(snapshot: snapshot)
                    CompactOverviewSmallCard(snapshot: snapshot)
                }
                .frame(maxWidth: .infinity)

                Text("MEDIUM (4×2)")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                PeriodOverviewMediumCard(snapshot: snapshot)
                BudgetWeekStripWidgetCard(snapshot: snapshot)
                CumulativePaceWidgetCard(snapshot: snapshot)
                SavingsBillsWidgetCard(snapshot: snapshot)

                Text("LARGE (4×4)")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                PeriodOverviewLargeCard(snapshot: snapshot)
                HomeGlanceWidgetCard(snapshot: snapshot)

                if let trip = snapshot.activeTrip {
                    Text("LIVE ACTIVITY · ACTIVE TRIP")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)

                    ActiveTripLiveActivityBanner(
                        trip: trip,
                        currencyCode: snapshot.homeCurrency,
                        hideAmounts: snapshot.hideAmounts
                    )
                }

                Text("To pin widgets on your iPhone Home Screen, enable the KandyWidgets extension target & App Group in Xcode (see docs/widgets-setup.md).")
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkTertiary)
                    .padding(.horizontal, 4)
            }
            .padding(AppMetrics.screenMargin)
        }
        .background(AppColor.canvas)
        .navigationTitle("Widgets")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            refreshSnapshot()
        }
        .onChange(of: hideWidgetAmounts) { _, _ in
            refreshSnapshot()
        }
    }

    private func refreshSnapshot() {
        snapshot = WidgetSnapshotStore.buildAndSaveNow(container: modelContext.container)
    }
}

#Preview("Light") {
    NavigationStack {
        WidgetGalleryView()
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.light)
}
