import Foundation
import SwiftUI

/// Ranked top merchants card with a `Spend` / `Visits` toggle.
struct TopMerchantsCard: View {
    let bySpend: [InsightsCalculations.MerchantStat]
    let byVisits: [InsightsCalculations.MerchantStat]
    let homeCurrency: String

    @State private var sortByVisits: Bool = false

    private var displayed: [InsightsCalculations.MerchantStat] {
        sortByVisits ? byVisits : bySpend
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Top places")
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)

                Spacer()

                HStack(spacing: 2) {
                    togglePill("Spend", isSelected: !sortByVisits) {
                        withAnimation(.easeInOut(duration: 0.15)) { sortByVisits = false }
                    }
                    togglePill("Visits", isSelected: sortByVisits) {
                        withAnimation(.easeInOut(duration: 0.15)) { sortByVisits = true }
                    }
                }
                .padding(2)
                .background(AppColor.inset, in: Capsule())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            if displayed.isEmpty {
                Divider()
                    .overlay(AppColor.hairline)

                Text("No merchant activity this month.")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(14)
            } else {
                ForEach(displayed) { merchant in
                    Divider()
                        .overlay(AppColor.hairline)

                    NavigationLink {
                        MerchantInsightView(
                            merchantName: merchant.name,
                            symbolName: merchant.symbolName
                        )
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppColor.inset)
                                    .frame(width: 34, height: 34)
                                Image(systemName: merchant.symbolName)
                                    .font(.footnote)
                                    .foregroundStyle(AppColor.inkPrimary)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(merchant.name)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .lineLimit(1)

                                Text("\(merchant.visitCount == 1 ? "1 visit" : "\(merchant.visitCount) visits") · \(BudgetCalculations.compactCurrency(merchant.averageTicket, code: homeCurrency)) avg")
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkTertiary)
                            }

                            Spacer(minLength: 8)

                            Text(BudgetCalculations.compactCurrency(merchant.totalSpent, code: homeCurrency))
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkPrimary)

                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .navigationLinkIndicatorVisibility(.hidden)
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func togglePill(_ label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isSelected ? AppColor.inkPrimary : AppColor.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(isSelected ? AppColor.surface : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview("Light") {
    let items: [InsightsCalculations.MerchantStat] = [
        .init(id: "costco", name: "Costco", symbolName: "cart", totalSpent: 412, visitCount: 3, averageTicket: 137.33),
        .init(id: "blue bottle", name: "Blue Bottle", symbolName: "cup.and.saucer", totalSpent: 54, visitCount: 8, averageTicket: 6.75),
        .init(id: "sweetgreen", name: "Sweetgreen", symbolName: "fork.knife", totalSpent: 72, visitCount: 4, averageTicket: 18)
    ]
    return TopMerchantsCard(bySpend: items, byVisits: items.sorted { $0.visitCount > $1.visitCount }, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let items: [InsightsCalculations.MerchantStat] = [
        .init(id: "target", name: "Target", symbolName: "bag", totalSpent: 198, visitCount: 2, averageTicket: 99),
        .init(id: "trader joes", name: "Trader Joe's", symbolName: "cart", totalSpent: 164, visitCount: 4, averageTicket: 41)
    ]
    return TopMerchantsCard(bySpend: items, byVisits: items.sorted { $0.visitCount > $1.visitCount }, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
