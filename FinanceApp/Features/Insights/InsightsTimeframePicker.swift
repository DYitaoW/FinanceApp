import SwiftUI

/// Shared segmented timeframe picker displayed at the top of Insights and all Insights subpages.
/// Selection persists across launches via `AppStorage` and defaults to `.monthly`.
struct InsightsTimeframePicker: View {
    @Binding var selectionRaw: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(InsightsCalculations.Timeframe.allCases) { timeframe in
                let isSelected = (selectionRaw == timeframe.rawValue)
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selectionRaw = timeframe.rawValue
                    }
                } label: {
                    Text(timeframe.displayName)
                        .font(.caption.weight(isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isSelected ? AppColor.inkPrimary : AppColor.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(AppColor.surface)
                                    .overlay(
                                        Capsule()
                                            .stroke(AppColor.hairline, lineWidth: 0.75)
                                    )
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(AppColor.inset, in: Capsule())
    }
}

#Preview("Light") {
    @Previewable @State var raw = InsightsCalculations.Timeframe.monthly.rawValue
    return InsightsTimeframePicker(selectionRaw: $raw)
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    @Previewable @State var raw = InsightsCalculations.Timeframe.quarterly.rawValue
    return InsightsTimeframePicker(selectionRaw: $raw)
        .padding()
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
