import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Warm Editorial Finance (Direction B) Design Tokens.
/// Supports Light (Alabaster) and Warm Dark (Espresso) appearances.
/// App name is intentionally TBD; use neutral `App*` identifiers until finalized.
public nonisolated enum AppColor {

    // MARK: - Surfaces & Borders

    /// Main screen canvas (#F7F4EE Light / #161715 Warm Dark)
    public static let canvas = Color.dynamic(light: 0xF7F4EE, dark: 0x161715)

    /// Elevated cards, sheets, and tab bar backing (#FBF9F5 Light / #20221E Warm Dark)
    public static let surface = Color.dynamic(light: 0xFBF9F5, dark: 0x20221E)

    /// Inset raw bank alert boxes & icon wells (#F0ECE3 Light / #292B26 Warm Dark)
    public static let inset = Color.dynamic(light: 0xF0ECE3, dark: 0x292B26)

    /// 1px card strokes and hairline list dividers (#E4DED3 Light / #32352F Warm Dark)
    public static let hairline = Color.dynamic(light: 0xE4DED3, dark: 0x32352F)

    // MARK: - Typography Ink

    /// Headlines, hero totals, merchant names (#1F211E Light / #F2EFE9 Warm Dark)
    public static let inkPrimary = Color.dynamic(light: 0x1F211E, dark: 0xF2EFE9)

    /// Metadata labels, dates, secondary copy (#6D6E68 Light / #9C9D95 Warm Dark)
    public static let inkSecondary = Color.dynamic(light: 0x6D6E68, dark: 0x9C9D95)

    /// Small-caps section headers, subtle hints (#97968E Light / #6E7068 Warm Dark)
    public static let inkTertiary = Color.dynamic(light: 0x97968E, dark: 0x6E7068)

    // MARK: - Semantic Accents

    /// Primary actions, verified status, active bars (#4F6F5E Light / #84AA93 Warm Dark)
    public static let sage = Color.dynamic(light: 0x4F6F5E, dark: 0x84AA93)

    /// Soft pill background for Verified / Category / Match (#E7EFE9 Light / #222E27 Warm Dark)
    public static let sageTint = Color.dynamic(light: 0xE7EFE9, dark: 0x222E27)

    /// Soft alert accent for Review, Duplicates, Over-budget (#C06C52 Light / #D9886C Warm Dark)
    public static let terracotta = Color.dynamic(light: 0xC06C52, dark: 0xD9886C)

    /// Soft background for Duplicate & Over-budget cards (#F7E8E2 Light / #362520 Warm Dark)
    public static let terracottaTint = Color.dynamic(light: 0xF7E8E2, dark: 0x362520)

    /// Positive credits, refunds, income (#3E6B5C Light / #7DB49C Warm Dark)
    public static let refund = Color.dynamic(light: 0x3E6B5C, dark: 0x7DB49C)

    // MARK: - Budget Threshold Colors (<65% sage · 65–79% yellow · 80–99% orange · 100%+ red)

    /// 65%–79% warm ochre yellow (#C9A23F Light / #DFBF65 Warm Dark)
    public static let budgetYellow = Color.dynamic(light: 0xC9A23F, dark: 0xDFBF65)

    /// 80%–99% warm amber orange (#D47A3C Light / #E5955D Warm Dark)
    public static let budgetOrange = Color.dynamic(light: 0xD47A3C, dark: 0xE5955D)

    /// 100%+ muted editorial red (#B84B47 Light / #DE6E68 Warm Dark)
    public static let budgetRed = Color.dynamic(light: 0xB84B47, dark: 0xDE6E68)

    /// Bright red for spending strictly past the 100% budget threshold (#E53935 Light / #FF5A52 Warm Dark)
    public static let budgetRedBright = Color.dynamic(light: 0xE53935, dark: 0xFF5A52)

    /// Upcoming bills reserve sand segment (#D6CFC1 Light / #5B5E55 Warm Dark)
    public static let reserve = Color.dynamic(light: 0xD6CFC1, dark: 0x5B5E55)

    /// Current day's spending segment — calm editorial slate blue (#4A7C9B Light / #6FA3C2 Warm Dark)
    public static let todaySpend = Color.dynamic(light: 0x4A7C9B, dark: 0x6FA3C2)

    public static let budgetYellowTint = Color.dynamic(light: 0xF7F1DD, dark: 0x332D1B)
    public static let budgetOrangeTint = Color.dynamic(light: 0xF9EAE0, dark: 0x38271D)
    public static let budgetRedTint = Color.dynamic(light: 0xF7E4E3, dark: 0x382221)

    public static func budgetStatusColor(forFraction fraction: Double) -> Color {
        switch fraction {
        case 1.0...: budgetRed
        case 0.80..<1.0: budgetOrange
        case 0.65..<0.80: budgetYellow
        default: sage
        }
    }

    public static func budgetStatusTint(forFraction fraction: Double) -> Color {
        switch fraction {
        case 1.0...: budgetRedTint
        case 0.80..<1.0: budgetOrangeTint
        case 0.65..<0.80: budgetYellowTint
        default: sageTint
        }
    }
}

// MARK: - Layout & Spacing Constants

public enum AppMetrics {
    public static let screenMargin: CGFloat = 20
    public static let cardPadding: CGFloat = 16
    public static let heroPadding: CGFloat = 20
    public static let heroHeight: CGFloat = 200
    public static let cardRadius: CGFloat = 16
    public static let insetRadius: CGFloat = 10
    public static let buttonRadius: CGFloat = 12
    public static let buttonMinHeight: CGFloat = 48
    public static let hairlineWidth: CGFloat = 1
}

// MARK: - Typography Helpers

public extension Font {
    static func appDisplay(_ size: CGFloat = 40) -> Font {
        .system(size: size, weight: .regular, design: .serif)
    }

    static var appScreenTitle: Font {
        .system(.largeTitle, design: .serif, weight: .regular)
    }

    static var appCardAmount: Font {
        .system(.title2, design: .serif, weight: .regular)
    }

    static var appMerchant: Font {
        .system(.body, design: .default, weight: .medium)
    }

    static var appRawAlert: Font {
        .system(.footnote, design: .monospaced, weight: .regular)
    }

    static var appSectionHeader: Font {
        .system(.caption2, design: .default, weight: .semibold)
    }

    static var appPill: Font {
        .system(.caption2, design: .default, weight: .medium)
    }
}

// MARK: - Dynamic Hex Color Helper

public extension Color {
    nonisolated static func dynamic(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(
            UIColor { traits in
                let hex = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(hex: hex)
            }
        )
        #else
        return Color(hex: light)
        #endif
    }

    nonisolated init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

#if canImport(UIKit)
private extension UIColor {
    nonisolated convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}
#endif
