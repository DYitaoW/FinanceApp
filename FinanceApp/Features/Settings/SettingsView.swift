import Foundation
import SwiftData
import SwiftUI

/// Clean, grouped Settings hub linking to Capture Setup, Merchant Rules,
/// local Backup & Export, Currency preferences, and Developer Tools.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext

    @AppStorage(AppPreferences.faceIDEnabledKey) private var faceIDEnabled: Bool = false
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true
    @AppStorage(AppPreferences.homeHeroDisplayModeKey) private var heroDisplayMode: String = "remaining"
    @AppStorage(AppPreferences.introAnimationEnabledKey) private var introAnimationEnabled: Bool = true
    @AppStorage(AppPreferences.cardTrackingEnabledKey) private var cardTrackingEnabled: Bool = false
    @AppStorage(AppPreferences.alertsEnabledKey) private var alertsEnabled: Bool = false

    @State private var eventCount: Int = 0
    @State private var merchantAliasCount: Int = 0
    @State private var transactionCount: Int = 0
    @State private var cardAccountCount: Int = 0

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
                                trailing: "\(eventCount)",
                                tint: AppColor.sage
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // Merchants & Local Data Section
                    settingsSection("MERCHANTS & DATA") {
                        NavigationLink {
                            CardsAccountsView()
                        } label: {
                            settingsRow(
                                icon: "creditcard",
                                title: "Cards & Accounts",
                                subtitle: cardTrackingEnabled ? "Spending tracked per account" : "Optional · Off",
                                trailing: "\(cardAccountCount)",
                                tint: cardTrackingEnabled ? AppColor.sage : AppColor.inkPrimary
                            )
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(AppColor.hairline).padding(.leading, 62)

                        NavigationLink {
                            MerchantRulesView()
                        } label: {
                            settingsRow(
                                icon: "storefront",
                                title: "Merchant Rules",
                                subtitle: "Add or remove learned rules",
                                trailing: "\(merchantAliasCount)",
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
                                trailing: "\(transactionCount)",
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

                    // Display Preferences
                    settingsSection("DISPLAY") {
                        VStack(spacing: 0) {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(AppColor.inset)
                                        .frame(width: 36, height: 36)
                                    Image(systemName: "chart.bar")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(AppColor.sage)
                                }

                                Text("Hero amount")
                                    .font(.appMerchant)
                                    .foregroundStyle(AppColor.inkPrimary)

                                Spacer(minLength: 8)

                                Picker("Hero amount", selection: $heroDisplayMode) {
                                    Text("Remaining").tag("remaining")
                                    Text("Spent").tag("spent")
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 170)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)

                            Divider().overlay(AppColor.hairline).padding(.leading, 62)

                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(AppColor.inset)
                                        .frame(width: 36, height: 36)
                                    Image(systemName: "play.rectangle")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(introAnimationEnabled ? AppColor.sage : AppColor.inkTertiary)
                                }

                                AppToggleRow(title: "Intro animation", isOn: $introAnimationEnabled)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                        }
                    }

                    // Apple Intelligence Section
                    settingsSection("APPLE INTELLIGENCE") {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(AppColor.inset)
                                        .frame(width: 36, height: 36)
                                    Image(systemName: "sparkles")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle((aiFeaturesEnabled && AIModelRuntime.cachedIsAvailable) ? AppColor.sage : AppColor.inkTertiary)
                                }

                                AppToggleRow(title: "AI features", isOn: $aiFeaturesEnabled)
                                    .disabled(!AIModelRuntime.cachedIsAvailable)
                                    .opacity(AIModelRuntime.cachedIsAvailable ? 1.0 : 0.5)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)

                            if !AIModelRuntime.cachedIsAvailable {
                                Text("Apple Intelligence unavailable on this device.")
                                    .font(.caption2)
                                    .foregroundStyle(AppColor.inkTertiary)
                                    .padding(.leading, 62)
                                    .padding(.bottom, 10)
                            }
                        }
                    }

                    // Privacy Section
                    settingsSection("PRIVACY & WIDGETS") {
                        VStack(alignment: .leading, spacing: 0) {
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

                            Divider().overlay(AppColor.hairline).padding(.leading, 62)

                            NavigationLink {
                                AlertsSettingsView()
                            } label: {
                                settingsRow(
                                    icon: "bell.badge",
                                    title: "Alerts & Reminders",
                                    subtitle: "Budgets, bills, streaks & recaps",
                                    trailing: alertsEnabled ? "On" : "Off",
                                    tint: alertsEnabled ? AppColor.sage : AppColor.inkPrimary
                                )
                            }
                            .buttonStyle(.plain)

                            Divider().overlay(AppColor.hairline).padding(.leading, 62)

                            NavigationLink {
                                WidgetGalleryView()
                            } label: {
                                settingsRow(
                                    icon: "square.grid.2x2",
                                    title: "Widgets & Live Activities",
                                    subtitle: "Preview sizes & privacy mode",
                                    trailing: nil,
                                    tint: AppColor.sage
                                )
                            }
                            .buttonStyle(.plain)
                        }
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
        .onAppear {
            loadCounts()
        }
        .task {
            loadCounts()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func loadCounts() {
        eventCount = (try? modelContext.fetchCount(FetchDescriptor<RawCaptureEvent>())) ?? 0
        merchantAliasCount = (try? modelContext.fetchCount(FetchDescriptor<MerchantAlias>())) ?? 0
        transactionCount = (try? modelContext.fetchCount(FetchDescriptor<Transaction>())) ?? 0
        cardAccountCount = (try? modelContext.fetchCount(FetchDescriptor<CardAccount>())) ?? 0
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
