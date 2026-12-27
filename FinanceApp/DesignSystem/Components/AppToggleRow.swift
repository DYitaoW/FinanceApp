import SwiftUI

/// Instant, full-row toggle switch styled for Warm Editorial Finance.
/// Avoids UIKit `UISwitch` gesture contention inside SwiftUI `ScrollView`s and sheets.
struct AppToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                isOn.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)

                Spacer()

                Capsule()
                    .fill(isOn ? AppColor.sage : AppColor.inset)
                    .frame(width: 46, height: 28)
                    .overlay(
                        Capsule()
                            .stroke(isOn ? Color.clear : AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 22, height: 22)
                            .padding(3)
                            .shadow(color: Color.black.opacity(0.12), radius: 2, x: 0, y: 1)
                    }
            }
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}

#Preview("Light") {
    @Previewable @State var a = true
    @Previewable @State var b = false
    return VStack(spacing: 8) {
        AppToggleRow(title: "Unlimited", isOn: $a)
        AppToggleRow(title: "Rollover unused", isOn: $b)
    }
    .padding()
    .background(AppColor.surface)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    @Previewable @State var a = true
    @Previewable @State var b = false
    return VStack(spacing: 8) {
        AppToggleRow(title: "Unlimited", isOn: $a)
        AppToggleRow(title: "Rollover unused", isOn: $b)
    }
    .padding()
    .background(AppColor.surface)
    .preferredColorScheme(.dark)
}
