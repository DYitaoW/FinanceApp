import Foundation
import SwiftUI

/// Subscriptions & Recurring Radar card combining manual recurring bills with
/// auto-detected repeating charges and subtle price-hike flags.
struct InsightsRecurringCard: View {
    let items: [InsightsCalculations.RadarItem]
    let monthlyEstimate: Decimal
    let homeCurrency: String

    var body: some View {
        NavigationLink {
            RecurringExpensesView()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(BudgetCalculations.compactCurrency(monthlyEstimate, code: homeCurrency))/mo")
                            .font(.appCardAmount)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)

                        Text(items.isEmpty ? "None detected yet" : "\(items.count) active or detected")
                            .font(.caption)
                            .foregroundStyle(AppColor.inkSecondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                if !items.isEmpty {
                    ForEach(items.prefix(6)) { item in
                        Divider()
                            .overlay(AppColor.hairline)

                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppColor.inset)
                                    .frame(width: 34, height: 34)
                                Image(systemName: item.symbolName)
                                    .font(.footnote)
                                    .foregroundStyle(AppColor.inkPrimary)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(item.name)
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(AppColor.inkPrimary)
                                        .lineLimit(1)

                                    if item.isAutoDetected {
                                        Text("Detected")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(AppColor.inkSecondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(AppColor.inset, in: Capsule())
                                    }
                                }

                                Text(item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(AppColor.inkTertiary)
                            }

                            Spacer(minLength: 8)

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(BudgetCalculations.compactCurrency(item.amount, code: item.currencyCode))
                                    .font(.footnote.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkPrimary)

                                if let increase = item.priceIncrease {
                                    Text("↑ \(BudgetCalculations.compactCurrency(increase, code: item.currencyCode))")
                                        .font(.system(size: 10, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(AppColor.budgetOrange)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }

                    if items.count > 6 {
                        Divider()
                            .overlay(AppColor.hairline)

                        Text("+\(items.count - 6) more")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
            .contentShape(RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
    }
}

#Preview("Light") {
    let items: [InsightsCalculations.RadarItem] = [
        .init(id: "1", name: "Rent", symbolName: "house", amount: 1850, currencyCode: "USD", cadenceLabel: "Monthly", subtitle: "Monthly · Next Jan 1", isAutoDetected: false, priceIncrease: nil),
        .init(id: "2", name: "Spotify", symbolName: "music.note", amount: 11.99, currencyCode: "USD", cadenceLabel: "Monthly", subtitle: "Monthly · Last Dec 12", isAutoDetected: true, priceIncrease: 1)
    ]
    return NavigationStack {
        InsightsRecurringCard(items: items, monthlyEstimate: 1862, homeCurrency: "USD")
            .padding()
            .background(AppColor.canvas)
    }
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let items: [InsightsCalculations.RadarItem] = [
        .init(id: "1", name: "Internet", symbolName: "wifi", amount: 65, currencyCode: "USD", cadenceLabel: "Monthly", subtitle: "Monthly · Next Jan 8", isAutoDetected: false, priceIncrease: nil)
    ]
    return NavigationStack {
        InsightsRecurringCard(items: items, monthlyEstimate: 65, homeCurrency: "USD")
            .padding()
            .background(AppColor.canvas)
    }
    .preferredColorScheme(.dark)
}
