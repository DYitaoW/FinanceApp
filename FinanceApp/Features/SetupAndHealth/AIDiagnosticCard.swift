import SwiftUI

/// Temporary diagnostic card showing Apple Intelligence availability and the latest AI run.
/// Safe to remove once categorization behavior is confirmed on-device.
struct AIDiagnosticCard: View {
    @AppStorage(AIDiagnosticLog.defaultsKey) private var lastDiagnostic: String = "No AI checks yet"
    @AppStorage(AIDiagnosticLog.didUseKey) private var didUseAI: Bool = false
    @State private var isTesting: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("AI DEBUG (TEMP)", systemImage: "sparkles")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(didUseAI ? AppColor.sage : AppColor.inkTertiary)

                Spacer()

                Text(FoundationModelCategorizer.availabilityDescription)
                    .font(.appPill)
                    .foregroundStyle(FoundationModelCategorizer.isAvailable ? AppColor.sage : AppColor.terracotta)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        FoundationModelCategorizer.isAvailable ? AppColor.sageTint : AppColor.terracottaTint,
                        in: Capsule()
                    )
            }

            Text(lastDiagnostic)
                .font(.appRawAlert)
                .foregroundStyle(AppColor.inkPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

            Button {
                isTesting = true
                Task {
                    _ = await FoundationModelCategorizer.suggest(
                        rawMerchant: "BLUEFIN POKE BOWL",
                        amount: Decimal(string: "18.75"),
                        currencyCode: "USD",
                        contextSnippet: "You spent $18.75 at BLUEFIN POKE BOWL SAN FRANCISCO CA on card ending in 4821."
                    )
                    isTesting = false
                }
            } label: {
                Text(isTesting ? "Running..." : "Test AI")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 38)
                    .background(AppColor.sage, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .disabled(isTesting)
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(didUseAI ? AppColor.sage : AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

#Preview("Light") {
    AIDiagnosticCard()
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AIDiagnosticCard()
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
