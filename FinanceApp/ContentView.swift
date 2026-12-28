import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case home
    case insights
    case assistant
    case transactions
}

/// 3-tab shell (`Home · Insights · Transactions`), dynamically expanding to 4 tabs
/// with `Assistant` whenever AI features are enabled in Settings and supported on device.
/// Settings is accessible from the top header of every tab.
struct ContentView: View {
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true

    @Query(
        filter: #Predicate<ReviewItem> { $0.statusRaw == "open" }
    )
    private var openReviews: [ReviewItem]

    @State private var selectedTab: AppTab = .home
    @State private var focusedTransactionDay: Date?

    private var showAssistantTab: Bool {
        aiFeaturesEnabled && FoundationModelCategorizer.isAvailable
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                BudgetView(onOpenTransactionsDay: { day in
                    focusedTransactionDay = day
                    selectedTab = .transactions
                })
            }
            .badge(openReviews.count)

            Tab("Insights", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.insights) {
                InsightsView()
            }

            if showAssistantTab {
                Tab("Assistant", systemImage: "sparkles", value: AppTab.assistant) {
                    AssistantView()
                }
            }

            Tab("Transactions", systemImage: "list.bullet.rectangle", value: AppTab.transactions) {
                LedgerView(focusedDay: $focusedTransactionDay)
            }
        }
        .tint(AppColor.sage)
        .onChange(of: showAssistantTab) { _, isVisible in
            if !isVisible && selectedTab == .assistant {
                selectedTab = .home
            }
        }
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
