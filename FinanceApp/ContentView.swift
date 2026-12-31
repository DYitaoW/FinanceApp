import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case home
    case insights
    case transactions
    case assistant
}

/// Native `TabView` shell (`Home · Insights · Transactions`, plus attached `Assistant` when
/// AI features are enabled, available on device, and not hidden from the dock in Settings).
struct ContentView: View {
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"

    @Query(
        filter: #Predicate<ReviewItem> { $0.statusRaw == "open" }
    )
    private var openReviews: [ReviewItem]

    @State private var selectedTab: AppTab = .home
    @State private var focusedTransactionDay: Date?
    @State private var quickAddSheetPresented: Bool = false
    @State private var quickScanSheetPresented: Bool = false
    @State private var quickAssistantSheetPresented: Bool = false

    private var canShowAssistant: Bool {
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
            .badge(ReviewItem.visibleOpenItems(from: openReviews).count)

            Tab("Insights", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.insights) {
                InsightsView()
            }

            Tab("Transactions", systemImage: "list.bullet.rectangle", value: AppTab.transactions) {
                LedgerView(focusedDay: $focusedTransactionDay)
            }
        }
        .tint(AppColor.sage)
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .sheet(isPresented: $quickAddSheetPresented) {
            AddExpenseSheet(defaultDate: Date(), homeCurrency: homeCurrency)
        }
        .sheet(isPresented: $quickScanSheetPresented) {
            ReceiptScannerSheet(homeCurrency: homeCurrency)
        }
        .sheet(isPresented: $quickAssistantSheetPresented) {
            NavigationStack {
                AssistantView(isPushed: true)
            }
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "kandy" else { return }
        switch url.host?.lowercased() {
        case "home":
            selectedTab = .home
        case "insights":
            selectedTab = .insights
        case "transactions":
            selectedTab = .transactions
        case "assistant":
            if canShowAssistant { quickAssistantSheetPresented = true }
        case "add":
            selectedTab = .home
            quickAddSheetPresented = true
        case "scan":
            selectedTab = .home
            quickScanSheetPresented = true
        case "review":
            selectedTab = .transactions
        default:
            break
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
