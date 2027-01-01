import SwiftData
import SwiftUI

struct LedgerRowView: View {
    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    let transaction: Transaction
    var showDirectionBadge: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppColor.inset)
                    .frame(width: 36, height: 36)
                Image(systemName: transaction.category?.symbolName ?? "tag")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(transaction.cleanMerchant)
                        .font(.appMerchant)
                        .foregroundStyle(AppColor.inkPrimary)
                        .lineLimit(1)

                    if transaction.isCategoryAISuggested {
                        Image(systemName: "sparkles")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColor.budgetOrange)
                            .accessibilityLabel("AI category, review")
                    } else {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 6, height: 6)
                    }
                }

                HStack(spacing: 6) {
                    if showDirectionBadge {
                        Text(transaction.direction.displayName)
                            .font(.appPill)
                            .foregroundStyle(directionBadgeColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(directionBadgeTint, in: Capsule())
                    }

                    Text(transaction.originBadge)
                        .font(.appPill)
                        .foregroundStyle(transaction.originBadge == "Reviewed" ? AppColor.sage : AppColor.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(transaction.originBadge == "Reviewed" ? AppColor.sageTint : AppColor.inset, in: Capsule())

                    if let cardLabel = transaction.cardAccount?.shortLabel {
                        Text(cardLabel)
                            .font(.appPill)
                            .foregroundStyle(AppColor.inkTertiary)
                    }

                    if transaction.isSplit {
                        Text("Split · \(transaction.splits.count)")
                            .font(.appPill)
                            .foregroundStyle(AppColor.todaySpend)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(AppColor.todaySpend.opacity(0.12), in: Capsule())
                    }

                    if let firstTag = transaction.tags.first {
                        Text("#\(firstTag)")
                            .font(.appPill)
                            .foregroundStyle(AppColor.sage)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(AppColor.sageTint, in: Capsule())
                            .lineLimit(1)
                    }

                    if transaction.isPending {
                        Text("Pending")
                            .font(.appPill)
                            .foregroundStyle(AppColor.terracotta)
                    }
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(signedDisplayAmount)
                    .font(.appMerchant)
                    .monospacedDigit()
                    .foregroundStyle(amountColor)

                if let originalSubtitle {
                    Text(originalSubtitle)
                        .font(.appPill)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .opacity(transaction.isPending ? 0.72 : 1.0)
    }

    private var directionBadgeColor: Color {
        switch transaction.direction {
        case .refund, .income: AppColor.refund
        case .declined: AppColor.terracotta
        case .cardPayment, .transfer, .nonTransaction: AppColor.inkSecondary
        case .purchase: AppColor.inkPrimary
        }
    }

    private var directionBadgeTint: Color {
        switch transaction.direction {
        case .refund, .income: AppColor.sageTint
        case .declined: AppColor.terracottaTint
        case .cardPayment, .transfer, .nonTransaction, .purchase: AppColor.inset
        }
    }

    private var statusDotColor: Color {
        transaction.verificationState == .needsReview ? AppColor.budgetOrange : AppColor.sage
    }

    private var signedDisplayAmount: String {
        let target = homeCurrency.uppercased()
        let displayAmount = transaction.amountInCurrency(target) ?? transaction.amount
        let displayCode = transaction.amountInCurrency(target) != nil ? target : transaction.currencyCode
        let formatted = formatCurrency(displayAmount, code: displayCode)
        switch transaction.direction {
        case .refund, .income: return "+\(formatted)"
        case .purchase: return "-\(formatted)"
        default: return formatted
        }
    }

    private var originalSubtitle: String? {
        let target = homeCurrency.uppercased()
        guard transaction.currencyCode.uppercased() != target else { return nil }
        let original = formatCurrency(transaction.amount, code: transaction.currencyCode)
        if transaction.amountInCurrency(target) != nil {
            return original
        }
        return "\(original) · Pending FX"
    }

    private var amountColor: Color {
        if transaction.direction == .refund || transaction.direction == .income {
            return AppColor.refund
        }
        if transaction.isExcludedFromTotals {
            return AppColor.inkTertiary
        }
        if transaction.direction == .purchase {
            return AppColor.budgetRed
        }
        return AppColor.inkPrimary
    }
}

#Preview("Light") {
    let container = PreviewFixtures.populatedContainer()
    let tx = (try? container.mainContext.fetch(FetchDescriptor<Transaction>()).first)
    return Group {
        if let tx {
            LedgerRowView(transaction: tx)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius))
                .padding()
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .modelContainer(container)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let container = PreviewFixtures.populatedContainer()
    let tx = (try? container.mainContext.fetch(FetchDescriptor<Transaction>()).first)
    return Group {
        if let tx {
            LedgerRowView(transaction: tx)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius))
                .padding()
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
