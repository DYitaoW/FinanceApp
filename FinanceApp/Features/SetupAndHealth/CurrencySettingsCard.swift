import SwiftData
import SwiftUI

struct CurrencySettingsCard: View {
    let modelContainer: ModelContainer
    @Binding var statusMessage: String?

    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.autoConvertFXKey) private var autoConvert: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CURRENCY")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)

            Picker("Home currency", selection: $homeCurrency) {
                ForEach(AppPreferences.supportedHomeCurrencies, id: \.self) { code in
                    Text(code).tag(code)
                }
            }
            .tint(AppColor.sage)
            .onChange(of: homeCurrency) { _, newCode in
                Task {
                    let coordinator = IngestionCoordinator(modelContainer: modelContainer)
                    let updated = await coordinator.backfillMissingConversions(defaultCurrency: newCode)
                    statusMessage = updated > 0 ? "Converted \(updated)" : nil
                }
            }

            Divider().overlay(AppColor.hairline)

            Toggle("Auto-convert", isOn: $autoConvert)
                .font(.footnote)
                .tint(AppColor.sage)
                .onChange(of: autoConvert) { _, enabled in
                    if enabled {
                        Task {
                            let coordinator = IngestionCoordinator(modelContainer: modelContainer)
                            let updated = await coordinator.backfillMissingConversions(defaultCurrency: homeCurrency)
                            statusMessage = updated > 0 ? "Converted \(updated)" : nil
                        }
                    }
                }
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

#Preview("Light") {
    @Previewable @State var message: String?
    CurrencySettingsCard(modelContainer: PersistenceController(inMemory: true).container, statusMessage: $message)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    @Previewable @State var message: String?
    CurrencySettingsCard(modelContainer: PersistenceController(inMemory: true).container, statusMessage: $message)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
