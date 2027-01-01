import SwiftUI

/// Curated light/dark-safe colors users can assign to full-calendar spend zones and Today/Selection.
enum CalendarColorOption: String, CaseIterable, Identifiable {
    case sage
    case yellow
    case orange
    case red
    case terracotta
    case blue
    case teal
    case purple
    case neutral

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sage: "Green"
        case .yellow: "Yellow"
        case .orange: "Orange"
        case .red: "Red"
        case .terracotta: "Clay"
        case .blue: "Blue"
        case .teal: "Teal"
        case .purple: "Plum"
        case .neutral: "Gray"
        }
    }

    var color: Color {
        switch self {
        case .sage: AppColor.sage
        case .yellow: AppColor.budgetYellow
        case .orange: AppColor.budgetOrange
        case .red: AppColor.budgetRed
        case .terracotta: AppColor.terracotta
        case .blue: AppColor.todaySpend
        case .teal: Color.dynamic(light: 0x3D8078, dark: 0x6DB0A8)
        case .purple: Color.dynamic(light: 0x7A618D, dark: 0xA890BB)
        case .neutral: AppColor.inkSecondary
        }
    }

    static func resolve(_ raw: String, fallback: CalendarColorOption) -> CalendarColorOption {
        CalendarColorOption(rawValue: raw) ?? fallback
    }
}

/// Settings sheet for customizing the full calendar's daily-average threshold percentages and colors.
struct CalendarSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage(AppPreferences.calendarLowThresholdPercentKey) private var lowPercent: Int = 50
    @AppStorage(AppPreferences.calendarHighThresholdPercentKey) private var highPercent: Int = 115
    @AppStorage(AppPreferences.calendarLowColorKey) private var lowColorRaw: String = CalendarColorOption.sage.rawValue
    @AppStorage(AppPreferences.calendarMidColorKey) private var midColorRaw: String = CalendarColorOption.yellow.rawValue
    @AppStorage(AppPreferences.calendarHighColorKey) private var highColorRaw: String = CalendarColorOption.red.rawValue
    @AppStorage(AppPreferences.calendarTodayColorKey) private var todayColorRaw: String = CalendarColorOption.blue.rawValue

    private var lowColor: CalendarColorOption {
        .resolve(lowColorRaw, fallback: .sage)
    }

    private var midColor: CalendarColorOption {
        .resolve(midColorRaw, fallback: .yellow)
    }

    private var highColor: CalendarColorOption {
        .resolve(highColorRaw, fallback: .red)
    }

    private var todayColor: CalendarColorOption {
        .resolve(todayColorRaw, fallback: .blue)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    previewCard

                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle("SPEND THRESHOLDS")
                        VStack(spacing: 0) {
                            thresholdStepperRow(
                                title: "Low cutoff",
                                subtitle: "Below \(lowPercent)% of daily average",
                                value: Binding(
                                    get: { lowPercent },
                                    set: { newVal in
                                        let clamped = max(10, min(newVal, highPercent - 5))
                                        lowPercent = clamped
                                    }
                                )
                            )

                            Divider().overlay(AppColor.hairline).padding(.leading, 16)

                            thresholdStepperRow(
                                title: "High cutoff",
                                subtitle: "Above \(highPercent)% of daily average",
                                value: Binding(
                                    get: { highPercent },
                                    set: { newVal in
                                        let clamped = min(300, max(newVal, lowPercent + 5))
                                        highPercent = clamped
                                    }
                                )
                            )
                        }
                        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle("COLORS")
                        VStack(spacing: 14) {
                            colorRow(
                                title: "Below \(lowPercent)%",
                                selectionRaw: $lowColorRaw,
                                fallback: .sage
                            )
                            Divider().overlay(AppColor.hairline)
                            colorRow(
                                title: "\(lowPercent)% – \(highPercent)%",
                                selectionRaw: $midColorRaw,
                                fallback: .yellow
                            )
                            Divider().overlay(AppColor.hairline)
                            colorRow(
                                title: "Above \(highPercent)%",
                                selectionRaw: $highColorRaw,
                                fallback: .red
                            )
                            Divider().overlay(AppColor.hairline)
                            colorRow(
                                title: "Today & Selected",
                                selectionRaw: $todayColorRaw,
                                fallback: .blue
                            )
                        }
                        .padding(AppMetrics.cardPadding)
                        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            lowPercent = 50
                            highPercent = 115
                            lowColorRaw = CalendarColorOption.sage.rawValue
                            midColorRaw = CalendarColorOption.yellow.rawValue
                            highColorRaw = CalendarColorOption.red.rawValue
                            todayColorRaw = CalendarColorOption.blue.rawValue
                        }
                    } label: {
                        Text("Reset to defaults")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(AppMetrics.screenMargin)
            }
            .background(AppColor.canvas)
            .navigationTitle("Calendar Colors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .tint(AppColor.sage)
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PREVIEW")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            HStack(spacing: 8) {
                previewTile(day: "4", label: "<\(lowPercent)%", color: lowColor.color, isEmphasis: false)
                previewTile(day: "12", label: "\(lowPercent)–\(highPercent)%", color: midColor.color, isEmphasis: false)
                previewTile(day: "19", label: ">\(highPercent)%", color: highColor.color, isEmphasis: false)
                previewTile(day: "27", label: "Today", color: todayColor.color, isEmphasis: true)
            }
        }
        .padding(AppMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func previewTile(day: String, label: String, color: Color, isEmphasis: Bool) -> some View {
        VStack(spacing: 3) {
            Text(day)
                .font(.caption.weight(isEmphasis ? .bold : .semibold))
                .monospacedDigit()
                .foregroundStyle(isEmphasis ? color : AppColor.inkPrimary)
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(AppColor.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(color.opacity(isEmphasis ? 0.20 : 0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(color.opacity(isEmphasis ? 1.0 : 0.50), lineWidth: isEmphasis ? 1.4 : 0.8)
        )
    }

    private func thresholdStepperRow(title: String, subtitle: String, value: Binding<Int>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            Spacer()

            Stepper("\(value.wrappedValue)%", value: value, in: 10...300, step: 5)
                .labelsHidden()

            Text("\(value.wrappedValue)%")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(AppColor.inkPrimary)
                .frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.horizontal, AppMetrics.cardPadding)
        .padding(.vertical, 12)
    }

    private func colorRow(title: String, selectionRaw: Binding<String>, fallback: CalendarColorOption) -> some View {
        let current = CalendarColorOption.resolve(selectionRaw.wrappedValue, fallback: fallback)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                Spacer()
                Text(current.displayName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(current.color)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(CalendarColorOption.allCases) { option in
                        let isSelected = (current == option)
                        Button {
                            withAnimation(.easeInOut(duration: 0.14)) {
                                selectionRaw.wrappedValue = option.rawValue
                            }
                        } label: {
                            Circle()
                                .fill(option.color)
                                .frame(width: 28, height: 28)
                                .overlay {
                                    if isSelected {
                                        Circle()
                                            .stroke(AppColor.surface, lineWidth: 2)
                                            .padding(2)
                                    }
                                }
                                .overlay {
                                    Circle()
                                        .stroke(isSelected ? AppColor.inkPrimary : AppColor.hairline, lineWidth: isSelected ? 1.5 : 0.75)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(option.displayName) color")
                    }
                }
                .padding(.vertical, 2)
                .padding(.horizontal, 1)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.appSectionHeader)
            .tracking(0.8)
            .foregroundStyle(AppColor.inkTertiary)
            .padding(.leading, 4)
    }
}

#Preview("Light") {
    CalendarSettingsSheet()
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    CalendarSettingsSheet()
        .preferredColorScheme(.dark)
}
