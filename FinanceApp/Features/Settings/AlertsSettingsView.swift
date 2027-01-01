import Foundation
import SwiftData
import SwiftUI
import UserNotifications

/// Customizable on-device alert preferences for budget thresholds, dollar spend warnings,
/// upcoming bill reminders, no/low-spend streaks, and weekly recaps.
struct AlertsSettingsView: View {
    @Environment(\.modelContext) private var modelContext

    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.alertsEnabledKey) private var alertsEnabled: Bool = false

    @AppStorage(AppPreferences.alertBudgetThresholdEnabledKey) private var budgetThresholdEnabled: Bool = true
    @AppStorage(AppPreferences.alertBudgetThresholdPercentKey) private var budgetThresholdPercent: Int = 80

    @AppStorage(AppPreferences.alertCategoryThresholdEnabledKey) private var categoryThresholdEnabled: Bool = true
    @AppStorage(AppPreferences.alertCategoryThresholdPercentKey) private var categoryThresholdPercent: Int = 90

    @AppStorage(AppPreferences.alertSpendAmountEnabledKey) private var spendAmountEnabled: Bool = false
    @AppStorage(AppPreferences.alertSpendAmountValueKey) private var spendAmountValue: String = ""

    @AppStorage(AppPreferences.alertBillReminderEnabledKey) private var billReminderEnabled: Bool = true
    @AppStorage(AppPreferences.alertBillReminderDaysKey) private var billReminderDays: Int = 2

    @AppStorage(AppPreferences.alertStreakEnabledKey) private var streakEnabled: Bool = false
    @AppStorage(AppPreferences.alertStreakDaysKey) private var streakDays: Int = 3
    @AppStorage(AppPreferences.alertStreakLowSpendCapKey) private var streakLowSpendCap: String = "0"

    @AppStorage(AppPreferences.alertWeeklyRecapEnabledKey) private var weeklyRecapEnabled: Bool = false

    @State private var authStatus: UNAuthorizationStatus = .notDetermined
    @State private var statusMessage: String?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case spendAmount
        case streakCap
    }

    private var currencySymbol: String {
        BudgetCalculations.currencySymbol(for: homeCurrency)
    }

    private var masterToggleBinding: Binding<Bool> {
        Binding(
            get: { alertsEnabled },
            set: { newValue in
                if newValue {
                    Task {
                        let current = await LocalAlertManager.authorizationStatus()
                        let granted = (current == .authorized || current == .provisional || current == .ephemeral)
                            ? true
                            : await LocalAlertManager.requestPermission()
                        authStatus = await LocalAlertManager.authorizationStatus()
                        if granted {
                            alertsEnabled = true
                            statusMessage = "Alerts enabled."
                            await LocalAlertManager.syncScheduledReminders(container: modelContext.container)
                        } else {
                            alertsEnabled = false
                            statusMessage = "Allow notifications in iOS Settings to enable alerts."
                        }
                    }
                } else {
                    alertsEnabled = false
                    statusMessage = "Alerts turned off."
                    Task {
                        await LocalAlertManager.syncScheduledReminders(container: modelContext.container)
                    }
                }
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Master toggle card
                section("NOTIFICATIONS") {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 12) {
                            iconWell("bell.badge", tint: alertsEnabled ? AppColor.sage : AppColor.inkSecondary)
                            AppToggleRow(title: "Enable local alerts", isOn: masterToggleBinding)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        if authStatus == .denied {
                            Divider().overlay(AppColor.hairline)
                            Text("Notifications are currently denied in iOS Settings.")
                                .font(.caption)
                                .foregroundStyle(AppColor.budgetOrange)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                        }
                    }
                }

                // Budget & Spend Alerts
                section("SPENDING & BUDGETS") {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            iconWell("gauge.medium", tint: AppColor.sage)
                            AppToggleRow(title: "Overall budget alert", isOn: $budgetThresholdEnabled)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)

                        if budgetThresholdEnabled {
                            HStack {
                                Text("Warn when spent reaches")
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkSecondary)
                                Spacer()
                                Picker("Threshold", selection: $budgetThresholdPercent) {
                                    ForEach([50, 65, 75, 80, 90, 100], id: \.self) { pct in
                                        Text("\(pct)%").tag(pct)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(AppColor.inkPrimary)
                            }
                            .padding(.leading, 62)
                            .padding(.trailing, 14)
                            .padding(.bottom, 10)
                        }

                        Divider().overlay(AppColor.hairline).padding(.leading, 62)

                        HStack(spacing: 12) {
                            iconWell("square.grid.2x2", tint: AppColor.terracotta)
                            AppToggleRow(title: "Category budget alert", isOn: $categoryThresholdEnabled)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)

                        if categoryThresholdEnabled {
                            HStack {
                                Text("Warn when a category reaches")
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkSecondary)
                                Spacer()
                                Picker("Category threshold", selection: $categoryThresholdPercent) {
                                    ForEach([70, 80, 90, 100], id: \.self) { pct in
                                        Text("\(pct)%").tag(pct)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(AppColor.inkPrimary)
                            }
                            .padding(.leading, 62)
                            .padding(.trailing, 14)
                            .padding(.bottom, 10)
                        }

                        Divider().overlay(AppColor.hairline).padding(.leading, 62)

                        HStack(spacing: 12) {
                            iconWell("exclamationmark.circle", tint: AppColor.budgetOrange)
                            AppToggleRow(title: "Custom spend warning", isOn: $spendAmountEnabled)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)

                        if spendAmountEnabled {
                            HStack(spacing: 6) {
                                Text("Warn when period hits")
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkSecondary)
                                Spacer()
                                Text(currencySymbol)
                                    .font(.footnote)
                                    .foregroundStyle(AppColor.inkTertiary)
                                TextField("500", text: $spendAmountValue)
                                    .keyboardType(.decimalPad)
                                    .font(.footnote.weight(.semibold))
                                    .monospacedDigit()
                                    .multilineTextAlignment(.trailing)
                                    .foregroundStyle(AppColor.inkPrimary)
                                    .focused($focusedField, equals: .spendAmount)
                                    .frame(width: 84)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .padding(.leading, 62)
                            .padding(.trailing, 14)
                            .padding(.bottom, 10)
                        }
                    }
                }
                .disabled(!alertsEnabled)
                .opacity(alertsEnabled ? 1.0 : 0.55)

                // Streaks & Reminders
                section("STREAKS & REMINDERS") {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            iconWell("repeat", tint: AppColor.budgetOrange)
                            AppToggleRow(title: "Upcoming bills", isOn: $billReminderEnabled)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)

                        if billReminderEnabled {
                            HStack {
                                Text("Remind me")
                                    .font(.caption)
                                    .foregroundStyle(AppColor.inkSecondary)
                                Spacer()
                                Picker("Days ahead", selection: $billReminderDays) {
                                    Text("1 day before").tag(1)
                                    Text("2 days before").tag(2)
                                    Text("3 days before").tag(3)
                                    Text("7 days before").tag(7)
                                }
                                .pickerStyle(.menu)
                                .tint(AppColor.inkPrimary)
                            }
                            .padding(.leading, 62)
                            .padding(.trailing, 14)
                            .padding(.bottom, 10)
                        }

                        Divider().overlay(AppColor.hairline).padding(.leading, 62)

                        HStack(spacing: 12) {
                            iconWell("flame", tint: AppColor.sage)
                            AppToggleRow(title: "No / low-spend streaks", isOn: $streakEnabled)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)

                        if streakEnabled {
                            VStack(spacing: 8) {
                                HStack {
                                    Text("Celebrate every")
                                        .font(.caption)
                                        .foregroundStyle(AppColor.inkSecondary)
                                    Spacer()
                                    Picker("Streak days", selection: $streakDays) {
                                        ForEach([2, 3, 5, 7, 14], id: \.self) { d in
                                            Text("\(d) days").tag(d)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                    .tint(AppColor.inkPrimary)
                                }

                                HStack(spacing: 6) {
                                    Text("Daily cap (0 = no-spend)")
                                        .font(.caption)
                                        .foregroundStyle(AppColor.inkSecondary)
                                    Spacer()
                                    Text(currencySymbol)
                                        .font(.footnote)
                                        .foregroundStyle(AppColor.inkTertiary)
                                    TextField("0", text: $streakLowSpendCap)
                                        .keyboardType(.decimalPad)
                                        .font(.footnote.weight(.semibold))
                                        .monospacedDigit()
                                        .multilineTextAlignment(.trailing)
                                        .foregroundStyle(AppColor.inkPrimary)
                                        .focused($focusedField, equals: .streakCap)
                                        .frame(width: 72)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                            .padding(.leading, 62)
                            .padding(.trailing, 14)
                            .padding(.bottom, 10)
                        }

                        Divider().overlay(AppColor.hairline).padding(.leading, 62)

                        HStack(spacing: 12) {
                            iconWell("calendar.badge.clock", tint: AppColor.todaySpend)
                            AppToggleRow(title: "Weekly recap (Sundays)", isOn: $weeklyRecapEnabled)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                    }
                }
                .disabled(!alertsEnabled)
                .opacity(alertsEnabled ? 1.0 : 0.55)

                if alertsEnabled {
                    Button {
                        Task {
                            await LocalAlertManager.sendTestNotification()
                            statusMessage = "Test alert scheduled."
                        }
                    } label: {
                        Text("Send Test Alert")
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.sage)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppMetrics.buttonMinHeight)
                            .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppColor.sage)
                        .padding(.horizontal, 4)
                }

                Text("All alerts run 100% locally on your iPhone. No spending data leaves this device.")
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkTertiary)
                    .padding(.horizontal, 4)
            }
            .padding(AppMetrics.screenMargin)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppColor.canvas)
        .navigationTitle("Alerts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if focusedField != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        focusedField = nil
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppColor.sage)
                }
            }
        }
        .task {
            authStatus = await LocalAlertManager.authorizationStatus()
        }
        .onChange(of: billReminderEnabled) { _, _ in resync() }
        .onChange(of: billReminderDays) { _, _ in resync() }
        .onChange(of: weeklyRecapEnabled) { _, _ in resync() }
    }

    private func resync() {
        Task {
            await LocalAlertManager.syncScheduledReminders(container: modelContext.container)
        }
    }

    private func iconWell(_ systemName: String, tint: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppColor.inset)
                .frame(width: 36, height: 36)
            Image(systemName: systemName)
                .font(.footnote.weight(.medium))
                .foregroundStyle(tint)
        }
    }

    private func section<Content: View>(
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
}

#Preview("Light") {
    NavigationStack {
        AlertsSettingsView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        AlertsSettingsView()
    }
    .modelContainer(PreviewFixtures.populatedContainer())
    .preferredColorScheme(.dark)
}
