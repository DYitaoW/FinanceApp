import SwiftUI

/// Schedules real local push notifications so the user can test
/// iOS 27+ Shortcuts `Notification` automations end-to-end.
struct MockNotificationCard: View {
    @State private var customTitle: String = "Chase"
    @State private var customBody: String = "You spent $24.50 at SQ *TEST CAFE on card ending in 4821."
    @State private var statusText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MOCK NOTIFICATION")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            TextField("Title", text: $customTitle)
                .font(.footnote)
                .padding(10)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

            TextField("Alert body", text: $customBody, axis: .vertical)
                .font(.footnote)
                .lineLimit(2...4)
                .padding(10)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

            HStack(spacing: 8) {
                presetButton("Chase") {
                    customTitle = "Chase"
                    customBody = "You spent $42.18 at SQ *RAMEN SHOP on card ending in 4821."
                }
                presetButton("Refund") {
                    customTitle = "Amex"
                    customBody = "Your refund of $14.99 from TARGET #1042 was credited back to card ending in 1102."
                }
                presetButton("EUR") {
                    customTitle = "N26"
                    customBody = "You paid 18,50 € at BISTRO LUMIERE PARIS."
                }
                presetButton("OTP") {
                    customTitle = "Chase"
                    customBody = "Your verification code is 492811."
                }
            }

            Button {
                Task {
                    statusText = await MockNotificationScheduler.send(
                        title: customTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                        body: customBody.trimmingCharacters(in: .whitespacesAndNewlines),
                        delaySeconds: 3
                    )
                }
            } label: {
                Text("Send in 3s")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
            }

            if let statusText {
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(AppColor.sage)
            }
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func presetButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppColor.inkPrimary)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 34)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
        }
    }
}

#Preview("Light") {
    MockNotificationCard()
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    MockNotificationCard()
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
