import Foundation
import SwiftUI

/// Smart habit card for `MerchantInsightView`:
/// Mon–Sun visit distribution, busiest day callout, cadence, and annual "1 fewer visit/wk" estimate.
struct MerchantHabitCard: View {
    let transactions: [Transaction]
    let averageTicket: Decimal
    let homeCurrency: String

    private struct WeekdayBucket: Identifiable {
        let id: Int // 0 = Mon ... 6 = Sun
        let shortLetter: String
        let fullName: String
        let count: Int
    }

    private var weekdayBuckets: [WeekdayBucket] {
        var cal = Calendar.current
        cal.firstWeekday = 2 // Monday
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        let names = ["Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays"]
        var counts = Array(repeating: 0, count: 7)

        for tx in transactions {
            let wd = cal.component(.weekday, from: tx.occurredAt) // 1 = Sun, 2 = Mon, ... 7 = Sat
            let idx = (wd + 5) % 7
            counts[idx] += 1
        }
        return (0..<7).map {
            WeekdayBucket(id: $0, shortLetter: letters[$0], fullName: names[$0], count: counts[$0])
        }
    }

    private var peakBucket: WeekdayBucket? {
        let best = weekdayBuckets.max { $0.count < $1.count }
        guard let best, best.count > 0 else { return nil }
        return best
    }

    private var averageVisitsPerMonth: Double {
        guard let earliest = transactions.map(\.occurredAt).min() else { return 0 }
        let daysSpan = max(30.0, Date().timeIntervalSince(earliest) / 86400.0)
        return Double(transactions.count) / (daysSpan / 30.0)
    }

    private var annualOneLessVisitSavings: Decimal {
        guard averageTicket > 0 else { return .zero }
        var raw = averageTicket * Decimal(52)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .plain)
        return rounded
    }

    var body: some View {
        let buckets = weekdayBuckets
        let maxCount = max(1, buckets.map(\.count).max() ?? 1)
        let peakID = peakBucket?.id

        VStack(alignment: .leading, spacing: 14) {
            if let peak = peakBucket {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                    Text("Most visits happen on \(peak.fullName)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                    Spacer()
                    Text(String(format: "%.1f/mo", averageVisitsPerMonth))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(buckets) { bucket in
                    let ratio = Double(bucket.count) / Double(maxCount)
                    let isPeak = bucket.id == peakID && bucket.count > 0
                    VStack(spacing: 4) {
                        if bucket.count > 0 {
                            Text("\(bucket.count)")
                                .font(.system(size: 9.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(isPeak ? AppColor.sage : AppColor.inkTertiary)
                        } else {
                            Text(" ")
                                .font(.system(size: 9.5))
                        }

                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(isPeak ? AppColor.sage : (bucket.count > 0 ? AppColor.sage.opacity(0.45) : AppColor.inset))
                            .frame(height: max(6, CGFloat(ratio) * 52))

                        Text(bucket.shortLetter)
                            .font(.system(size: 10, weight: isPeak ? .semibold : .medium))
                            .foregroundStyle(isPeak ? AppColor.inkPrimary : AppColor.inkTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 82, alignment: .bottom)

            if transactions.count >= 2 && annualOneLessVisitSavings > 0 {
                Divider().overlay(AppColor.hairline)

                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                    Text("1 fewer visit per week saves ~\(BudgetCalculations.compactCurrency(annualOneLessVisitSavings, code: homeCurrency))/yr")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppColor.inkSecondary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(AppMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

#Preview("Light") {
    MerchantHabitCard(transactions: [], averageTicket: Decimal(string: "6.50")!, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    MerchantHabitCard(transactions: [], averageTicket: Decimal(string: "6.50")!, homeCurrency: "USD")
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
