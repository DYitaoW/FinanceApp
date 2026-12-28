import Foundation
import SwiftData
import SwiftUI

struct TestCaptureSimulatorCard: View {
    let modelContainer: ModelContainer
    @Binding var statusMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("TEST CAPTURE")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            HStack(spacing: 8) {
                simButton("Wallet + Push") { await simulateWalletPlusAlert() }
                simButton("Chase Alert") {
                    await simulate(
                        CapturePayload(
                            sourceType: .notification,
                            sourceAppOrSender: "Chase",
                            title: "Transaction Alert",
                            rawBody: "You spent $42.18 at SQ *RAMEN SHOP on card ending in 4821."
                        )
                    )
                }
            }

            HStack(spacing: 8) {
                simButton("OTP") {
                    await simulate(
                        CapturePayload(
                            sourceType: .sms,
                            sourceAppOrSender: "Chase",
                            rawBody: "CHASE: Your verification code is 492811."
                        )
                    )
                }
                simButton("Tip Update") { await simulateTipPair() }
            }

            HStack(spacing: 8) {
                simButton("EUR Alert") {
                    await simulate(
                        CapturePayload(
                            sourceType: .email,
                            sourceAppOrSender: "N26",
                            title: "Purchase",
                            rawBody: "You paid 18,50 € at BISTRO LUMIERE PARIS."
                        )
                    )
                }
                simButton("Refund") {
                    await simulate(
                        CapturePayload(
                            sourceType: .notification,
                            sourceAppOrSender: "Amex",
                            title: "Credit",
                            rawBody: "Your refund of $14.99 from TARGET #1042 was credited back to card ending in 1102."
                        )
                    )
                }
            }

            if let statusMessage {
                Text(statusMessage)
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

    private func simButton(_ label: String, action: @escaping () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppColor.inkPrimary)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 38)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
        }
    }

    private func simulate(_ payload: CapturePayload) async {
        let coordinator = IngestionCoordinator(modelContainer: modelContainer)
        let result = await coordinator.ingest(payload, allowOnDeviceAI: AppPreferences.isAIFeaturesEnabled)
        statusMessage = result.message
    }

    private func simulateWalletPlusAlert() async {
        let now = Date()
        let coordinator = IngestionCoordinator(modelContainer: modelContainer)
        _ = await coordinator.ingest(
            CapturePayload(
                sourceType: .wallet,
                sourceAppOrSender: "Apple Wallet",
                rawBody: "BLUE BOTTLE #104 — USD 6.75",
                structuredAmount: Decimal(string: "6.75"),
                structuredCurrency: "USD",
                structuredMerchant: "BLUE BOTTLE #104",
                structuredCardName: "Sapphire 4821",
                receivedAt: now
            )
        )
        let second = await coordinator.ingest(
            CapturePayload(
                sourceType: .notification,
                sourceAppOrSender: "Chase",
                title: "Purchase Alert",
                rawBody: "You spent $6.75 at SQ *BLUE BOTTLE on card ending in 4821.",
                receivedAt: now.addingTimeInterval(20)
            )
        )
        statusMessage = second.message
    }

    private func simulateTipPair() async {
        let now = Date()
        let coordinator = IngestionCoordinator(modelContainer: modelContainer)
        _ = await coordinator.ingest(
            CapturePayload(
                sourceType: .notification,
                sourceAppOrSender: "Chase",
                title: "Pending",
                rawBody: "Pending authorization of $50.00 at TST* OSTERIA BISTRO on card ending in 4821.",
                receivedAt: now.addingTimeInterval(-86400)
            )
        )
        let second = await coordinator.ingest(
            CapturePayload(
                sourceType: .notification,
                sourceAppOrSender: "Chase",
                title: "Posted",
                rawBody: "Your transaction of $60.00 at OSTERIA BISTRO posted on card ending in 4821.",
                receivedAt: now
            )
        )
        statusMessage = second.message
    }
}

#Preview {
    @Previewable @State var message: String? = "Captured Ramen Shop (USD 42.18)."
    let container = PersistenceController(inMemory: true).container
    TestCaptureSimulatorCard(modelContainer: container, statusMessage: $message)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
}
