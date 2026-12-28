import SwiftUI

/// Fixed-width inline month switcher (`‹  December  ›`) so chevrons never shift
/// horizontally across short (`May`) and long (`September` / `Dec 2025`) month labels.
struct InlineMonthSwitcher: View {
    let label: String
    let canGoNext: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onPrevious) {
                Image(systemName: "chevron.left")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColor.inkSecondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous month")

            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppColor.inkSecondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(width: 102, alignment: .center)

            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(canGoNext ? AppColor.inkSecondary : AppColor.inkTertiary.opacity(0.3))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canGoNext)
            .accessibilityLabel("Next month")
        }
    }
}

#Preview("Light") {
    VStack(spacing: 12) {
        InlineMonthSwitcher(label: "May", canGoNext: true, onPrevious: {}, onNext: {})
        InlineMonthSwitcher(label: "September", canGoNext: true, onPrevious: {}, onNext: {})
        InlineMonthSwitcher(label: "Dec 2025", canGoNext: false, onPrevious: {}, onNext: {})
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    VStack(spacing: 12) {
        InlineMonthSwitcher(label: "May", canGoNext: true, onPrevious: {}, onNext: {})
        InlineMonthSwitcher(label: "September", canGoNext: false, onPrevious: {}, onNext: {})
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
