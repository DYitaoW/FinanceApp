import Foundation
import SwiftUI

struct SourceStatusRow: View {
    let title: String
    let subtitle: String
    let eventCount: Int
    let latestDate: Date?

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(eventCount == 0 ? AppColor.inkTertiary : AppColor.sage)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)

                Text(latestDate.map { "\(eventCount) · \($0.formatted(date: .omitted, time: .shortened))" } ?? subtitle)
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

#Preview {
    VStack(spacing: 0) {
        SourceStatusRow(title: "Apple Pay", subtitle: "Tap trigger", eventCount: 4, latestDate: Date())
        Divider().overlay(AppColor.hairline)
        SourceStatusRow(title: "SMS", subtitle: "Text alerts", eventCount: 0, latestDate: nil)
    }
    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius))
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
}
