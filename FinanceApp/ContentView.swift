import SwiftData
import SwiftUI

/// 5-tab bottom bar shell: Ledger · Review · Budget · Insights · Settings.
struct ContentView: View {
    @Query(
        filter: #Predicate<ReviewItem> { $0.statusRaw == "open" }
    )
    private var openReviews: [ReviewItem]

    var body: some View {
        TabView {
            Tab("Ledger", systemImage: "list.bullet.rectangle") {
                LedgerView()
            }

            Tab("Review", systemImage: "tray") {
                ReviewInboxView()
            }
            .badge(openReviews.count)

            Tab("Budget", systemImage: "target") {
                BudgetView()
            }

            Tab("Insights", systemImage: "chart.line.uptrend.xyaxis") {
                InsightsView()
            }

            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
        .tint(AppColor.sage)
    }
}

#Preview("Light") {
    ContentView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    ContentView()
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
