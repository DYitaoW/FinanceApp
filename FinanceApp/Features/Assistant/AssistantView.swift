import SwiftUI

/// On-device AI Assistant tab shown only when AI features are enabled in Settings
/// and Apple Intelligence is available on this device.
struct AssistantView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabHeaderView("Assistant") {
                    TabHeaderSettingsButton()
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppColor.inset)
                                    .frame(width: 38, height: 38)
                                Image(systemName: "sparkles")
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppColor.sage)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("On-device Assistant")
                                    .font(.appMerchant)
                                    .foregroundStyle(AppColor.inkPrimary)
                                Text("Private Apple Intelligence Q&A coming next.")
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkSecondary)
                            }

                            Spacer()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AppMetrics.cardPadding)
                        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppMetrics.screenMargin)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppColor.canvas)
            }
            .background(AppColor.canvas)
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

#Preview("Light") {
    AssistantView()
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AssistantView()
        .preferredColorScheme(.dark)
}
