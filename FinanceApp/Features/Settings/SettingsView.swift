import Foundation
import SwiftData
import SwiftUI

/// Clean, grouped Settings hub linking to Capture Setup, Merchant Rules,
/// local Backup & Export, Currency preferences, and Developer Tools.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext

    @AppStorage(AppPreferences.faceIDEnabledKey) private var faceIDEnabled: Bool = false
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true

    @Query private var allEvents: [RawCaptureEvent]
    @Query private var merchantAliases: [MerchantAlias]
    @Query private var transactions: [Transaction]

    @State private var statusMessage: String?
    @State private var lockHelper = AppLockManager()

    private var faceIDBinding: Binding<Bool> {
        Binding(
            get: { faceIDEnabled },
            set: { newValue in
                if newValue {
                    Task {
                        let ok = await lockHelper.verifyCanEnable()
                        if ok {
                            faceIDEnabled = true
                            statusMessage = "\(lockHelper.biometryLabel) lock enabled."
                        } else {
                            faceIDEnabled = false
                            statusMessage = lockHelper.lastError ?? "Could not enable lock."
                        }
                    }
                } else {
                    faceIDEnabled = false
                    statusMessage = nil
                }
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Capture Section
                    settingsSection("CAPTURE") {
                        NavigationLink {
                            CaptureSetupView()
                        } label: {
                            settingsRow(
                                icon: "bolt.badge.checkmark",
                                title: "Capture Sources",
                                subtitle: "Alerts & Apple Pay setup",
                                trailing: "\(allEvents.count)",
                                tint: AppColor.sage
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // Merchants & Local Data Section
                    settingsSection("MERCHANTS & DATA") {
                        NavigationLink {
                            MerchantRulesView()
                        } label: {
                            settingsRow(
                                icon: "storefront",
                                title: "Merchant Rules",
                                subtitle: "Add or remove learned rules",
                                trailing: "\(merchantAliases.count)",
                                tint: AppColor.inkPrimary
                            )
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(AppColor.hairline).padding(.leading, 62)

                        NavigationLink {
                            DataBackupView()
                        } label: {
                            settingsRow(
                                icon: "externaldrive",
                                title: "Backup & Export",
                                subtitle: "Save, CSV export, restore",
                                trailing: "\(transactions.count)",
                                tint: AppColor.inkPrimary
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // Currency Preferences
                    CurrencySettingsCard(
                        modelContainer: modelContext.container,
                        statusMessage: $statusMessage
                    )

                    // Apple Intelligence Section
                    settingsSection("APPLE INTELLIGENCE") {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(AppColor.inset)
                                        .frame(width: 36, height: 36)
                                    Image(systemName: "sparkles")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle((aiFeaturesEnabled && FoundationModelCategorizer.isAvailable) ? AppColor.sage : AppColor.inkTertiary)
                                }

                                AppToggleRow(title: "AI features & Assistant tab", isOn: $aiFeaturesEnabled)
                                    .disabled(!FoundationModelCategorizer.isAvailable)
                                    .opacity(FoundationModelCategorizer.isAvailable ? 1.0 : 0.5)
                            }

                            if !FoundationModelCategorizer.isAvailable {
                                Text("Apple Intelligence unavailable on this device.")
                                    .font(.caption2)
                                    .foregroundStyle(AppColor.inkTertiary)
                                    .padding(.leading, 48)
                                    .padding(.bottom, 2)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                    }

                    // Privacy Section
                    settingsSection("PRIVACY") {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppColor.inset)
                                    .frame(width: 36, height: 36)
                                Image(systemName: lockHelper.biometryIconName)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(faceIDEnabled ? AppColor.sage : AppColor.inkPrimary)
                            }

                            AppToggleRow(title: "\(lockHelper.biometryLabel) lock", isOn: faceIDBinding)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.sage)
                            .padding(.horizontal, 4)
                    }

                    // Developer / Testing Submenu
                    settingsSection("DEVELOPER") {
                        NavigationLink {
                            DeveloperToolsView()
                        } label: {
                            settingsRow(
                                icon: "wrench.and.screwdriver",
                                title: "Developer Tools",
                                subtitle: "Mock alerts, tester & diagnostics",
                                trailing: nil,
                                tint: AppColor.inkSecondary
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Text("Kandy · Stored on this device")
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkTertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AppMetrics.screenMargin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func settingsSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
        }
    }

    private func settingsRow(
        icon: String,
        title: String,
        subtitle: String,
        trailing: String?,
        tint: Color
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppColor.inset)
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            Spacer()

            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkTertiary)
            }

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AppColor.inkTertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

#Preview("Light") {
    NavigationStack {
        SettingsView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        SettingsView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
