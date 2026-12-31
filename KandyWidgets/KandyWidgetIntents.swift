import AppIntents
import Foundation
import WidgetKit

// MARK: - Shared Generic Entry & Provider

struct KandyConfiguredEntry<Config: WidgetConfigurationIntent>: TimelineEntry {
    let date: Date
    let snapshot: KandyWidgetSnapshot
    let configuration: Config
}

struct KandyConfiguredProvider<Config: WidgetConfigurationIntent>: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> KandyConfiguredEntry<Config> {
        KandyConfiguredEntry(date: Date(), snapshot: .sample, configuration: Config())
    }

    func snapshot(for configuration: Config, in context: Context) async -> KandyConfiguredEntry<Config> {
        let snap = context.isPreview ? .sample : (KandyWidgetSnapshot.load() ?? .sample)
        return KandyConfiguredEntry(date: Date(), snapshot: snap, configuration: configuration)
    }

    func timeline(for configuration: Config, in context: Context) async -> Timeline<KandyConfiguredEntry<Config>> {
        let now = Date()
        let snap = KandyWidgetSnapshot.load() ?? .sample
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        let entry = KandyConfiguredEntry(date: now, snapshot: snap, configuration: configuration)
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }
}

// MARK: - Shared Widget Setting Enums

enum WidgetAmountDisplayMode: String, AppEnum {
    case spent
    case remaining

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Display Mode")
    static let caseDisplayRepresentations: [WidgetAmountDisplayMode: DisplayRepresentation] = [
        .spent: "Spent",
        .remaining: "Remaining"
    ]
}

enum WidgetDonutCenterMode: String, AppEnum {
    case spent
    case remaining
    case hidden

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Center Amount")
    static let caseDisplayRepresentations: [WidgetDonutCenterMode: DisplayRepresentation] = [
        .spent: "Spent",
        .remaining: "Remaining",
        .hidden: "Hidden"
    ]
}

enum WidgetSavingsBillsLayout: String, AppEnum {
    case both
    case savingsOnly
    case billsOnly

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Content")
    static let caseDisplayRepresentations: [WidgetSavingsBillsLayout: DisplayRepresentation] = [
        .both: "Savings & Bills",
        .savingsOnly: "Savings Only",
        .billsOnly: "Bills Only"
    ]
}

enum WidgetPinnedCount: Int, AppEnum {
    case four = 4
    case six = 6

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Pinned Categories")
    static let caseDisplayRepresentations: [WidgetPinnedCount: DisplayRepresentation] = [
        .four: "4 Categories",
        .six: "6 Categories"
    ]
}

enum WidgetPacingOption: String, AppEnum {
    case appDefault
    case linear
    case payday
    case historical
    case previousMonth
    case frontLoaded
    case weekendWeighted
    case off

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Pacing Mode")
    static let caseDisplayRepresentations: [WidgetPacingOption: DisplayRepresentation] = [
        .appDefault: "Same as App",
        .linear: "Linear Daily",
        .payday: "Payday",
        .historical: "Historical Avg",
        .previousMonth: "Last Month",
        .frontLoaded: "Bills First",
        .weekendWeighted: "Weekend Weighted",
        .off: "Off"
    ]
}

// MARK: - Category Entity (for Category Focus Widget)

struct WidgetCategoryEntity: AppEntity {
    let id: String
    let name: String
    let symbolName: String

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Category")
    static let defaultQuery = WidgetCategoryQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: symbolName))
    }
}

struct WidgetCategoryQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WidgetCategoryEntity] {
        let all = loadEntities()
        return all.filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WidgetCategoryEntity] {
        loadEntities()
    }

    func defaultResult() async -> WidgetCategoryEntity? {
        loadEntities().first
    }

    private func loadEntities() -> [WidgetCategoryEntity] {
        let snap = KandyWidgetSnapshot.load() ?? .sample
        let list = snap.allCategoryBars.isEmpty ? snap.pinnedCategories : snap.allCategoryBars
        return list.map { WidgetCategoryEntity(id: $0.id.uuidString, name: $0.name, symbolName: $0.symbolName) }
    }
}

// MARK: - Per-Widget Configuration Intents

struct MonthlySpendingWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Monthly Spending Settings"
    static let description = IntentDescription("Customize display mode, daily bar strip, and privacy.")

    @Parameter(title: "Headline Amount", default: .spent)
    var displayMode: WidgetAmountDisplayMode

    @Parameter(title: "Show Daily Bars", default: true)
    var showDailyBars: Bool

    @Parameter(title: "Show Daily Allowance", default: true)
    var showDailyAllowance: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}

struct TodaySpendWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Today's Spend Settings"
    static let description = IntentDescription("Customize weekly bars, transaction count, and privacy.")

    @Parameter(title: "Show Weekly Bars", default: true)
    var showWeeklyBars: Bool

    @Parameter(title: "Show Transaction Count", default: true)
    var showTransactionCount: Bool

    @Parameter(title: "Show Daily Allowance", default: true)
    var showDailyAllowance: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}

struct BudgetPaceWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Budget Pace Settings"
    static let description = IntentDescription("Choose Spent or Remaining and toggle chart sections.")

    @Parameter(title: "Headline Amount", default: .remaining)
    var displayMode: WidgetAmountDisplayMode

    @Parameter(title: "Show Monthly Curve", default: true)
    var showMonthlyCurve: Bool

    @Parameter(title: "Show Weekly Bars", default: true)
    var showWeeklyBars: Bool

    @Parameter(title: "Show Daily Allowance", default: true)
    var showDailyAllowance: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}

struct SavingsBillsWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Savings & Bills Settings"
    static let description = IntentDescription("Choose which sections and details appear.")

    @Parameter(title: "Content", default: .both)
    var layout: WidgetSavingsBillsLayout

    @Parameter(title: "Show Section Totals", default: true)
    var showTotals: Bool

    @Parameter(title: "Show Goal Percentages", default: true)
    var showPercentages: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}

struct HomeGlanceWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Home Glance Settings"
    static let description = IntentDescription("Customize headline mode, pinned categories, and footer actions.")

    @Parameter(title: "Headline Amount", default: .remaining)
    var displayMode: WidgetAmountDisplayMode

    @Parameter(title: "Pinned Categories", default: .six)
    var pinnedCount: WidgetPinnedCount

    @Parameter(title: "Show Today's Spend", default: true)
    var showTodaySpend: Bool

    @Parameter(title: "Show Review Badge", default: true)
    var showReviewBadge: Bool

    @Parameter(title: "Show Quick Actions", default: true)
    var showQuickActions: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}

struct SelectWidgetCategoryIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Category Focus Settings"
    static let description = IntentDescription("Pick a category, display mode, and visible details.")

    @Parameter(title: "Category")
    var category: WidgetCategoryEntity?

    @Parameter(title: "Headline Amount", default: .remaining)
    var displayMode: WidgetAmountDisplayMode

    @Parameter(title: "Show Progress Bar", default: true)
    var showProgressBar: Bool

    @Parameter(title: "Show Daily Allowance", default: true)
    var showDailyAllowance: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}

struct SpendingMixWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Spending Mix Settings"
    static let description = IntentDescription("Choose the donut center label and category footer.")

    @Parameter(title: "Center Amount", default: .spent)
    var centerMode: WidgetDonutCenterMode

    @Parameter(title: "Show Top Category", default: true)
    var showTopCategory: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}

struct CumulativePaceWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Cumulative Pace Settings"
    static let description = IntentDescription("Choose headline mode, pace line, and prior month comparison.")

    @Parameter(title: "Headline Amount", default: .spent)
    var displayMode: WidgetAmountDisplayMode

    @Parameter(title: "Show Pace Line", default: true)
    var showPaceLine: Bool

    @Parameter(title: "Show vs Last Month", default: true)
    var showPriorMonthDelta: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}

struct PeriodOverviewWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Period Overview Settings"
    static let description = IntentDescription("Choose Spent or Remaining, pacing mode, and visible charts.")

    @Parameter(title: "Headline Amount", default: .spent)
    var displayMode: WidgetAmountDisplayMode

    @Parameter(title: "Pacing", default: .appDefault)
    var pacingMode: WidgetPacingOption

    @Parameter(title: "Show Today's Spend", default: true)
    var showTodaySpend: Bool

    @Parameter(title: "Show Cumulative Graph", default: true)
    var showCumulativeGraph: Bool

    @Parameter(title: "Show Weekly Chart", default: true)
    var showWeeklyChart: Bool

    @Parameter(title: "Show vs Last Month", default: true)
    var showPriorMonthDelta: Bool

    @Parameter(title: "Hide Amounts", default: false)
    var hideAmounts: Bool
}
