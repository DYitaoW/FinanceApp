import SwiftData
import SwiftUI

/// 4-tab bottom bar shell: Home · Insights · Transactions · Settings.
struct ContentView: View {
    @Query(
        filter: #Predicate<ReviewItem> { $0.statusRaw == "open" }
    )
    private var openReviews: [ReviewItem]

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house") {
                BudgetView()
            }
            .badge(openReviews.count)

            Tab("Insights", systemImage: "chart.line.uptrend.xyaxis") {
                InsightsView()
            }

            Tab("Transactions", systemImage: "list.bullet.rectangle") {
                LedgerView()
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
