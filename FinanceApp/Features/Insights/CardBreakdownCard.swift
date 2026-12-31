import SwiftData
import SwiftUI

/// Insights card displaying spending broken down per card/account for the active timeframe.
/// Shown only when the user enables optional card/account tracking in Settings.
struct CardBreakdownCard: View {
    let rows: [CardAccountDetector.CardSpendRow]
    let cards: [CardAccount]
    let homeCurrency: String
    /// When `false`, rows render without individual `NavigationLink`s so the entire card can act as one button.
    var allowsRowNavigation: Bool = true
    /// Optional subtle footer label with a disclosure chevron (used when the whole card opens a subpage).
    var footerText: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if rows.isEmpty {
                Text("No card activity in this period.")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                let maxSpend = max(Decimal(1), rows.map(\.spent).max() ?? Decimal(1))

                ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                    let barRatio = NSDecimalNumber(decimal: row.spent / maxSpend).doubleValue
                    let rowContent = VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(AppColor.inset)
                                    .frame(width: 32, height: 32)
                                Image(systemName: row.symbolName)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(row.isUnassigned ? AppColor.inkSecondary : AppColor.inkPrimary)
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                Text(row.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .lineLimit(1)
                                let countText = row.purchaseCount == 1 ? "1 transaction" : "\(row.purchaseCount) transactions"
                                Text(row.subtitle.isEmpty ? countText : "\(row.subtitle) · \(countText)")
                                    .font(.caption2)
                                    .foregroundStyle(AppColor.inkSecondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 6)

                            VStack(alignment: .trailing, spacing: 1) {
                                Text(BudgetCalculations.compactCurrency(row.spent, code: homeCurrency))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkPrimary)
                                Text("\(Int((row.share * 100).rounded()))%")
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(AppColor.inkTertiary)
                            }
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(AppColor.inset)
                                Capsule()
                                    .fill(row.isUnassigned ? AppColor.inkTertiary.opacity(0.55) : AppColor.sage)
                                    .frame(width: max(4, geo.size.width * min(1, max(0, barRatio))))
                            }
                        }
                        .frame(height: 5)
                    }

                    if allowsRowNavigation,
                       let groupKey = row.groupKey,
                       (row.memberCardIDs?.count ?? 0) > 1 {
                        NavigationLink {
                            CardGroupDetailView(groupKey: groupKey, initialName: row.name)
                        } label: {
                            rowContent
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .buttonStyle(.plain)
                    } else if allowsRowNavigation,
                              let cardID = row.id,
                              let card = cards.first(where: { $0.id == cardID }) {
                        NavigationLink {
                            CardAccountDetailView(card: card)
                        } label: {
                            rowContent
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .buttonStyle(.plain)
                    } else {
                        rowContent
                    }

                    if idx < rows.count - 1 {
                        Divider().overlay(AppColor.hairline)
                    }
                }
            }

            if let footerText {
                Divider().overlay(AppColor.hairline)
                HStack(spacing: 6) {
                    Text(footerText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppColor.inkSecondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
                .padding(.top, 2)
            }
        }
        .padding(AppMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

#Preview("Light") {
    CardBreakdownCard(
        rows: [
            .init(id: UUID(), name: "Sapphire ••4821", subtitle: "Credit · ••4821", symbolName: "creditcard", spent: 1240, purchaseCount: 28, share: 0.62, isUnassigned: false),
            .init(id: UUID(), name: "Gold ••1094", subtitle: "Credit · ••1094", symbolName: "creditcard", spent: 640, purchaseCount: 16, share: 0.32, isUnassigned: false),
            .init(id: nil, name: "Unassigned", subtitle: "Cash or no card detected", symbolName: "questionmark.circle", spent: 120, purchaseCount: 4, share: 0.06, isUnassigned: true)
        ],
        cards: [],
        homeCurrency: "USD"
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    CardBreakdownCard(
        rows: [
            .init(id: UUID(), name: "Sapphire ••4821", subtitle: "Credit · ••4821", symbolName: "creditcard", spent: 1240, purchaseCount: 28, share: 0.62, isUnassigned: false),
            .init(id: nil, name: "Unassigned", subtitle: "Cash or no card detected", symbolName: "questionmark.circle", spent: 120, purchaseCount: 4, share: 0.06, isUnassigned: true)
        ],
        cards: [],
        homeCurrency: "USD"
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
