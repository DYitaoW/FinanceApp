import SwiftUI

/// Neutral placeholder view styled with the Warm Editorial Finance (Direction B) palette.
/// Replace with real Ledger / Review / Trends / Sources tabs during Phase 2.
struct ContentView: View {
    var body: some View {
        ZStack {
            AppColor.canvas
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Spending")
                        .font(.appScreenTitle)
                        .foregroundStyle(AppColor.inkPrimary)

                    Spacer()

                    Text("PRIVATE • ON-DEVICE")
                        .font(.appPill)
                        .tracking(0.6)
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppColor.sageTint, in: Capsule())
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("CAPTURED SPENDING")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)

                    Text("$0.00")
                        .font(.appDisplay(40))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)

                    Text("iOS 27+ · Ready for Phase 1 capture engine")
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AppMetrics.heroPadding)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )

                Spacer()
            }
            .padding(AppMetrics.screenMargin)
        }
    }
}

#Preview("Light") {
    ContentView()
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    ContentView()
        .preferredColorScheme(.dark)
}
