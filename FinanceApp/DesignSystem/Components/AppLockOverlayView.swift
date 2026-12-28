import SwiftUI

/// Calm full-screen Face ID / Passcode gate overlaid when the app is locked.
struct AppLockOverlayView: View {
    let iconName: String
    let label: String
    let isAuthenticating: Bool
    let onUnlock: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .fill(AppColor.surface)
                    .frame(width: 84, height: 84)
                    .overlay(
                        Circle()
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )

                Image(systemName: iconName)
                    .font(.system(size: 36, weight: .regular))
                    .foregroundStyle(AppColor.sage)
            }

            VStack(spacing: 6) {
                Text("Kandy")
                    .font(.appScreenTitle)
                    .foregroundStyle(AppColor.inkPrimary)
                Text("Locked with \(label)")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            Button(action: onUnlock) {
                Text(isAuthenticating ? "Unlocking…" : "Unlock")
                    .font(.appMerchant)
                    .foregroundStyle(.white)
                    .frame(maxWidth: 200)
                    .frame(minHeight: AppMetrics.buttonMinHeight)
                    .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
            }
            .disabled(isAuthenticating)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas.ignoresSafeArea())
    }
}

#Preview("Light") {
    AppLockOverlayView(iconName: "faceid", label: "Face ID", isAuthenticating: false, onUnlock: {})
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AppLockOverlayView(iconName: "faceid", label: "Face ID", isAuthenticating: false, onUnlock: {})
        .preferredColorScheme(.dark)
}
