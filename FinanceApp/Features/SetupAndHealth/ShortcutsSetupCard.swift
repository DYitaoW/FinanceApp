import AppIntents
import SwiftUI

/// Exact iOS 27 Shortcuts automation setup guide verified on-device.
/// Uses `Notification` and `Wallet` triggers only (Email/Message triggers require sender filters).
struct ShortcutsSetupCard: View {
    @Environment(\.openURL) private var openURL
    @State private var selectedTrigger: SetupTrigger = .notification

    private enum SetupTrigger: String, CaseIterable, Identifiable {
        case notification
        case wallet

        var id: String { rawValue }

        var label: String {
            switch self {
            case .notification: "Alerts"
            case .wallet: "Apple Pay"
            }
        }

        var steps: [String] {
            switch self {
            case .notification:
                [
                    "Tap Edit (top right) → Automation",
                    "Scroll down → Notification → pick bank apps",
                    "Search Log Spending Alert",
                    "Tap Body → Select Variable → Notification",
                    "Turn off Show When Run"
                ]
            case .wallet:
                [
                    "Tap Edit (top right) → Automation",
                    "Scroll down → Wallet",
                    "Search Log Wallet Transaction",
                    "Tap 0 → Select Variable → Transaction",
                    "Turn off Show When Run"
                ]
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SHORTCUTS SETUP")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            VStack(alignment: .leading, spacing: 14) {
                Picker("Trigger", selection: $selectedTrigger) {
                    ForEach(SetupTrigger.allCases) { trigger in
                        Text(trigger.label).tag(trigger)
                    }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(selectedTrigger.steps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColor.sage)
                                .frame(width: 20, height: 20)
                                .background(AppColor.sageTint, in: Circle())

                            Text(step)
                                .font(.footnote)
                                .foregroundStyle(AppColor.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    openAutomations()
                } label: {
                    Text("Open Automations →")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: AppMetrics.buttonMinHeight)
                        .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
            }
            .padding(AppMetrics.cardPadding)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )

            ShortcutsLink()
                .shortcutsLinkStyle(.automaticOutline)
                .frame(maxWidth: .infinity)
        }
    }

    @MainActor
    private func openAutomations() {
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        if let url = URL(string: "shortcuts://create-automation") {
            openURL(url) { accepted in
                if !accepted, let fallbackURL = URL(string: "shortcuts://automations") {
                    Task { @MainActor in
                        openURL(fallbackURL)
                    }
                }
            }
        }
    }
}

#Preview("Light") {
    ShortcutsSetupCard()
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    ShortcutsSetupCard()
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
