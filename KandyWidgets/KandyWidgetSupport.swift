import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Shared widget-side constants matching `FinanceApp/App/AppEnvironment.swift`
/// and `FinanceApp/Features/Widgets/WidgetSnapshot.swift`.
nonisolated enum KandyWidgetConfig {
    static let appGroupID = "group.com.dylanyitaowang.Kandy"
    static let snapshotKey = "kandy.widget.snapshot.v1"
}

/// Deep-link URLs handled by `ContentView.handleDeepLink(_:)`.
nonisolated enum KandyWidgetDeepLink {
    static let home = URL(string: "kandy://home")!
    static let insights = URL(string: "kandy://insights")!
    static let add = URL(string: "kandy://add")!
    static let scan = URL(string: "kandy://scan")!
    static let review = URL(string: "kandy://review")!
    static let transactions = URL(string: "kandy://transactions")!
    static let assistant = URL(string: "kandy://assistant")!
}

/// Wire-compatible read-only mirror of `WidgetSnapshot` in `FinanceApp`.
/// Kept self-contained so the widget extension does not depend on SwiftData app models.
nonisolated struct KandyWidgetSnapshot: Codable, Sendable, Equatable {
    struct DayBar: Identifiable, Codable, Sendable, Equatable {
        let id: String
        let label: String
        let amount: Decimal
        let isToday: Bool
    }

    struct GoalBar: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let current: Decimal
        let target: Decimal
        let progress: Double
    }

    struct BillItem: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let amount: Decimal
        let dueLabel: String
    }

    struct CategoryBar: Identifiable, Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let symbolName: String
        let spent: Decimal
        let limit: Decimal
        let progress: Double
    }

    struct CategorySlice: Identifiable, Codable, Sendable, Equatable {
        let id: String
        let name: String
        let spent: Decimal
        let share: Double
        let colorIndex: Int
    }

    struct CumulativePoint: Identifiable, Codable, Sendable, Equatable {
        var id: Int { day }
        let day: Int
        let cumulative: Decimal
    }

    struct PacingData: Codable, Sendable, Equatable {
        let fraction: Double
        let label: String
        let note: String?
        let curve: [CumulativePoint]
        let periodLabel: String?
        let periodCap: Decimal?
        let periodSpent: Decimal?
        let periodRemaining: Decimal?
        let periodPerDayLeft: Decimal?
        let periodUpcomingBills: Decimal?
        let periodDays: Int?
        let periodCumulative: [CumulativePoint]?
    }

    struct TripStatus: Codable, Sendable, Equatable {
        let name: String
        let dayLabel: String
        let spent: Decimal
        let budget: Decimal
        let remaining: Decimal
        let perDayLeft: Decimal?
        let purchaseCount: Int
        let progress: Double
    }

    let updatedAt: Date
    let monthLabel: String
    let priorMonthLabel: String
    let homeCurrency: String
    let cap: Decimal
    let spent: Decimal
    let todaySpent: Decimal
    let todayPurchaseCount: Int
    let upcomingBills: Decimal
    let remaining: Decimal
    let perDayLeft: Decimal?
    let daysRemainingInMonth: Int
    let paceFraction: Double
    let usedFraction: Double
    let priorMonthDeltaPercent: Double?
    let reviewCount: Int
    let hideAmounts: Bool
    let weekDays: [DayBar]
    let topGoals: [GoalBar]
    let upcomingBillsList: [BillItem]
    let pinnedCategories: [CategoryBar]
    let allCategoryBars: [CategoryBar]
    let categorySlices: [CategorySlice]
    let cumulativePoints: [CumulativePoint]
    let daysInMonth: Int
    let activeTrip: TripStatus?
    let defaultPacingModeRaw: String
    let pacingEnabled: Bool
    let pacingOptions: [String: PacingData]

    init(
        updatedAt: Date,
        monthLabel: String,
        priorMonthLabel: String = "Prev",
        homeCurrency: String,
        cap: Decimal,
        spent: Decimal,
        todaySpent: Decimal,
        todayPurchaseCount: Int,
        upcomingBills: Decimal,
        remaining: Decimal,
        perDayLeft: Decimal?,
        daysRemainingInMonth: Int = 1,
        paceFraction: Double,
        usedFraction: Double,
        priorMonthDeltaPercent: Double? = nil,
        reviewCount: Int,
        hideAmounts: Bool,
        weekDays: [DayBar],
        topGoals: [GoalBar],
        upcomingBillsList: [BillItem],
        pinnedCategories: [CategoryBar],
        allCategoryBars: [CategoryBar] = [],
        categorySlices: [CategorySlice] = [],
        cumulativePoints: [CumulativePoint] = [],
        daysInMonth: Int = 30,
        activeTrip: TripStatus?,
        defaultPacingModeRaw: String = "linear",
        pacingEnabled: Bool = true,
        pacingOptions: [String: PacingData] = [:]
    ) {
        self.updatedAt = updatedAt
        self.monthLabel = monthLabel
        self.priorMonthLabel = priorMonthLabel
        self.homeCurrency = homeCurrency
        self.cap = cap
        self.spent = spent
        self.todaySpent = todaySpent
        self.todayPurchaseCount = todayPurchaseCount
        self.upcomingBills = upcomingBills
        self.remaining = remaining
        self.perDayLeft = perDayLeft
        self.daysRemainingInMonth = daysRemainingInMonth
        self.paceFraction = paceFraction
        self.usedFraction = usedFraction
        self.priorMonthDeltaPercent = priorMonthDeltaPercent
        self.reviewCount = reviewCount
        self.hideAmounts = hideAmounts
        self.weekDays = weekDays
        self.topGoals = topGoals
        self.upcomingBillsList = upcomingBillsList
        self.pinnedCategories = pinnedCategories
        self.allCategoryBars = allCategoryBars
        self.categorySlices = categorySlices
        self.cumulativePoints = cumulativePoints
        self.daysInMonth = daysInMonth
        self.activeTrip = activeTrip
        self.defaultPacingModeRaw = defaultPacingModeRaw
        self.pacingEnabled = pacingEnabled
        self.pacingOptions = pacingOptions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        monthLabel = try c.decode(String.self, forKey: .monthLabel)
        priorMonthLabel = try c.decodeIfPresent(String.self, forKey: .priorMonthLabel) ?? "Prev"
        homeCurrency = try c.decode(String.self, forKey: .homeCurrency)
        cap = try c.decode(Decimal.self, forKey: .cap)
        spent = try c.decode(Decimal.self, forKey: .spent)
        todaySpent = try c.decode(Decimal.self, forKey: .todaySpent)
        todayPurchaseCount = try c.decode(Int.self, forKey: .todayPurchaseCount)
        upcomingBills = try c.decode(Decimal.self, forKey: .upcomingBills)
        remaining = try c.decode(Decimal.self, forKey: .remaining)
        perDayLeft = try c.decodeIfPresent(Decimal.self, forKey: .perDayLeft)
        daysRemainingInMonth = try c.decodeIfPresent(Int.self, forKey: .daysRemainingInMonth) ?? 1
        paceFraction = try c.decode(Double.self, forKey: .paceFraction)
        usedFraction = try c.decode(Double.self, forKey: .usedFraction)
        priorMonthDeltaPercent = try c.decodeIfPresent(Double.self, forKey: .priorMonthDeltaPercent)
        reviewCount = try c.decode(Int.self, forKey: .reviewCount)
        hideAmounts = try c.decode(Bool.self, forKey: .hideAmounts)
        weekDays = try c.decode([DayBar].self, forKey: .weekDays)
        topGoals = try c.decode([GoalBar].self, forKey: .topGoals)
        upcomingBillsList = try c.decode([BillItem].self, forKey: .upcomingBillsList)
        pinnedCategories = try c.decode([CategoryBar].self, forKey: .pinnedCategories)
        allCategoryBars = try c.decodeIfPresent([CategoryBar].self, forKey: .allCategoryBars) ?? pinnedCategories
        categorySlices = try c.decodeIfPresent([CategorySlice].self, forKey: .categorySlices) ?? []
        cumulativePoints = try c.decodeIfPresent([CumulativePoint].self, forKey: .cumulativePoints) ?? []
        daysInMonth = try c.decodeIfPresent(Int.self, forKey: .daysInMonth) ?? 30
        activeTrip = try c.decodeIfPresent(TripStatus.self, forKey: .activeTrip)
        defaultPacingModeRaw = try c.decodeIfPresent(String.self, forKey: .defaultPacingModeRaw) ?? "linear"
        pacingEnabled = try c.decodeIfPresent(Bool.self, forKey: .pacingEnabled) ?? true
        pacingOptions = try c.decodeIfPresent([String: PacingData].self, forKey: .pacingOptions) ?? [:]
    }

    static func load() -> KandyWidgetSnapshot? {
        let defaults = UserDefaults(suiteName: KandyWidgetConfig.appGroupID) ?? .standard
        guard let data = defaults.data(forKey: KandyWidgetConfig.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(KandyWidgetSnapshot.self, from: data)
    }

    static let sample = KandyWidgetSnapshot(
        updatedAt: Date(),
        monthLabel: "December",
        priorMonthLabel: "Nov",
        homeCurrency: "USD",
        cap: 2000,
        spent: 1120,
        todaySpent: Decimal(string: "42.50")!,
        todayPurchaseCount: 3,
        upcomingBills: 138,
        remaining: 742,
        perDayLeft: 58,
        daysRemainingInMonth: 12,
        paceFraction: 0.62,
        usedFraction: 0.63,
        priorMonthDeltaPercent: -8,
        reviewCount: 2,
        hideAmounts: false,
        weekDays: [
            .init(id: "mon", label: "M", amount: 65, isToday: false),
            .init(id: "tue", label: "T", amount: 28, isToday: false),
            .init(id: "wed", label: "W", amount: 84, isToday: false),
            .init(id: "thu", label: "T", amount: 42, isToday: true),
            .init(id: "fri", label: "F", amount: 0, isToday: false),
            .init(id: "sat", label: "S", amount: 0, isToday: false),
            .init(id: "sun", label: "S", amount: 0, isToday: false)
        ],
        topGoals: [
            .init(id: UUID(), name: "Japan Trip", current: 3400, target: 5000, progress: 0.68),
            .init(id: UUID(), name: "Emergency", current: 8200, target: 10000, progress: 0.82)
        ],
        upcomingBillsList: [
            .init(id: UUID(), name: "Rent", amount: 1650, dueLabel: "Jan 1"),
            .init(id: UUID(), name: "Spotify", amount: Decimal(string: "11.99")!, dueLabel: "Dec 30")
        ],
        pinnedCategories: [
            .init(id: UUID(), name: "Dining", symbolName: "fork.knife", spent: 190, limit: 400, progress: 0.48),
            .init(id: UUID(), name: "Groceries", symbolName: "cart", spent: 255, limit: 400, progress: 0.64),
            .init(id: UUID(), name: "Coffee", symbolName: "cup.and.saucer", spent: 52, limit: 80, progress: 0.65),
            .init(id: UUID(), name: "Shopping", symbolName: "bag", spent: 105, limit: 200, progress: 0.53)
        ],
        allCategoryBars: [
            .init(id: UUID(), name: "Dining", symbolName: "fork.knife", spent: 190, limit: 400, progress: 0.48),
            .init(id: UUID(), name: "Groceries", symbolName: "cart", spent: 255, limit: 400, progress: 0.64),
            .init(id: UUID(), name: "Coffee", symbolName: "cup.and.saucer", spent: 52, limit: 80, progress: 0.65),
            .init(id: UUID(), name: "Shopping", symbolName: "bag", spent: 105, limit: 200, progress: 0.53)
        ],
        categorySlices: [
            .init(id: "groceries", name: "Groceries", spent: 420, share: 0.37, colorIndex: 0),
            .init(id: "dining", name: "Dining", spent: 260, share: 0.23, colorIndex: 1),
            .init(id: "transit", name: "Transit", spent: 190, share: 0.17, colorIndex: 2),
            .init(id: "other", name: "Other", spent: 250, share: 0.23, colorIndex: 3)
        ],
        cumulativePoints: [
            .init(day: 1, cumulative: 45),
            .init(day: 4, cumulative: 180),
            .init(day: 7, cumulative: 340),
            .init(day: 10, cumulative: 510),
            .init(day: 13, cumulative: 680),
            .init(day: 16, cumulative: 890),
            .init(day: 19, cumulative: 1120)
        ],
        daysInMonth: 31,
        activeTrip: nil
    )
}

/// Pure math & formatting helpers matching `BudgetCalculations` in `FinanceApp`.
nonisolated enum KandyWidgetFormat {
    static func ratio(_ amount: Decimal, of limit: Decimal) -> Double {
        guard limit > 0 else { return 0 }
        return min(1, max(0, NSDecimalNumber(decimal: amount / limit).doubleValue))
    }

    static func rawRatio(_ amount: Decimal, of limit: Decimal) -> Double {
        guard limit > 0 else { return 0 }
        return max(0, NSDecimalNumber(decimal: amount / limit).doubleValue)
    }

    static func compactCurrency(_ amount: Decimal, code: String) -> String {
        var value = amount
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        if amount == rounded {
            return amount.formatted(.currency(code: code).precision(.fractionLength(0)))
        }
        return amount.formatted(.currency(code: code).precision(.fractionLength(2)))
    }

    static func money(_ value: Decimal, code: String, hidden: Bool) -> String {
        hidden ? "••••" : compactCurrency(value, code: code)
    }

    static func donutFontSize(for text: String, holeDiameter: CGFloat) -> CGFloat {
        let baseMax = min(22, holeDiameter * 0.29)
        let centerWidth = holeDiameter * 0.80
        let units = max(3.0, text.reduce(0.0) { acc, ch in
            acc + ((ch == "." || ch == "," || ch == " ") ? 0.48 : 1.0)
        })
        let fit = centerWidth / (CGFloat(units) * 0.60)
        return max(9, min(baseMax, fit))
    }
}

/// Warm Editorial Finance color tokens matching `AppColor` in `AppTheme.swift`.
nonisolated enum KandyWidgetColors {
    static let surface = Color.dynamic(light: 0xFBF9F5, dark: 0x20221E)
    static let inset = Color.dynamic(light: 0xF0ECE3, dark: 0x292B26)
    static let hairline = Color.dynamic(light: 0xE4DED3, dark: 0x32352F)
    static let inkPrimary = Color.dynamic(light: 0x1F211E, dark: 0xF2EFE9)
    static let inkSecondary = Color.dynamic(light: 0x6D6E68, dark: 0x9C9D95)
    static let inkTertiary = Color.dynamic(light: 0x97968E, dark: 0x6E7068)
    static let sage = Color.dynamic(light: 0x4F6F5E, dark: 0x84AA93)
    static let sageTint = Color.dynamic(light: 0xE7EFE9, dark: 0x222E27)
    static let budgetYellow = Color.dynamic(light: 0xC9A23F, dark: 0xDFBF65)
    static let budgetOrange = Color.dynamic(light: 0xD47A3C, dark: 0xE5955D)
    static let budgetOrangeTint = Color.dynamic(light: 0xF9EAE0, dark: 0x38271D)
    static let budgetRed = Color.dynamic(light: 0xB84B47, dark: 0xDE6E68)
    static let budgetRedBright = Color.dynamic(light: 0xE53935, dark: 0xFF5A52)
    static let reserve = Color.dynamic(light: 0xD6CFC1, dark: 0x5B5E55)
    static let todaySpend = Color.dynamic(light: 0x4A7C9B, dark: 0x6FA3C2)

    static func cumulativeLineGradient(
        values: [Double],
        budget: Double,
        underColor: Color = sage,
        overColor: Color = budgetRedBright
    ) -> LinearGradient {
        guard budget > 0, let maxVal = values.max(), maxVal > budget else {
            return LinearGradient(colors: [underColor, underColor], startPoint: .bottom, endPoint: .top)
        }
        let minVal = values.min() ?? 0
        if minVal >= budget {
            return LinearGradient(colors: [overColor, overColor], startPoint: .bottom, endPoint: .top)
        }
        let stop = max(0, min(1, (budget - minVal) / max(0.0001, maxVal - minVal)))
        return LinearGradient(
            stops: [
                .init(color: underColor, location: 0),
                .init(color: underColor, location: stop),
                .init(color: overColor, location: stop),
                .init(color: overColor, location: 1)
            ],
            startPoint: .bottom,
            endPoint: .top
        )
    }

    static func cumulativeAreaGradient(
        values: [Double],
        budget: Double,
        underColor: Color = sage,
        overColor: Color = budgetRedBright
    ) -> LinearGradient {
        guard budget > 0, let maxVal = values.max(), maxVal > budget else {
            return LinearGradient(
                colors: [underColor.opacity(0.28), underColor.opacity(0.02)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        let stop = max(0, min(1, budget / max(0.0001, maxVal)))
        return LinearGradient(
            stops: [
                .init(color: underColor.opacity(0.02), location: 0),
                .init(color: underColor.opacity(0.24), location: stop),
                .init(color: overColor.opacity(0.24), location: stop),
                .init(color: overColor.opacity(0.34), location: 1)
            ],
            startPoint: .bottom,
            endPoint: .top
        )
    }

    static let chartPalette: [Color] = [
        sage,
        todaySpend,
        budgetOrange,
        Color.dynamic(light: 0xC06C52, dark: 0xD9886C),
        reserve
    ]

    static func categoryColor(at index: Int) -> Color {
        chartPalette[abs(index) % chartPalette.count]
    }

    static func budgetStatusColor(forFraction fraction: Double) -> Color {
        switch fraction {
        case 1.0...: budgetRed
        case 0.80..<1.0: budgetOrange
        case 0.65..<0.80: budgetYellow
        default: sage
        }
    }
}

/// Crisp dotted vertical pacing line for widget budget progress bars.
nonisolated struct KandyDottedVerticalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

private extension Color {
    nonisolated static func dynamic(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(
            UIColor { traits in
                let hex = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                    green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                    blue: CGFloat(hex & 0xFF) / 255.0,
                    alpha: 1.0
                )
            }
        )
        #else
        return Color(
            .sRGB,
            red: Double((light >> 16) & 0xFF) / 255.0,
            green: Double((light >> 8) & 0xFF) / 255.0,
            blue: Double(light & 0xFF) / 255.0,
            opacity: 1.0
        )
        #endif
    }
}
