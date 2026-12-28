import SwiftUI

/// Shared orange review prompt banner placed directly beneath the hero card on
/// both `Home` (`BudgetView`) and `Transactions` (`LedgerView`) when items need review.
struct NeedsReviewBanner: View {
    let count: Int

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(AppColor.budgetOrange)
                .frame(width: 8, height: 8)
            Text("\(count) need review")
                .font(.appMerchant)
                .foregroundStyle(AppColor.inkPrimary)
            Spacer()
            Text("Review")
                .font(.appPill)
                .foregroundStyle(AppColor.budgetOrange)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(AppColor.budgetOrangeTint, in: Capsule())
        }
        .padding(.horizontal, AppMetrics.cardPadding)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.budgetOrange.opacity(0.35), lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

#Preview("Light") {
    NeedsReviewBanner(count: 2)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NeedsReviewBanner(count: 2)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
