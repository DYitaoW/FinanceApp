import SwiftUI
import WidgetKit

@main
struct KandyWidgetsBundle: WidgetBundle {
    var body: some Widget {
        DailyPaceWidget()
        TodayQuickActionsWidget()
        BudgetWeekStripWidget()
        SavingsBillsWidget()
        HomeGlanceWidget()
        CategoryFocusWidget()
        SpendingMixWidget()
        CumulativePaceWidget()
        PeriodOverviewWidget()
        CompactOverviewWidget()
    }
}
