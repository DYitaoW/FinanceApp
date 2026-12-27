import SwiftUI

/// Schedules real local push notifications so the user can test
/// iOS 27+ Shortcuts `Notification` automations end-to-end.
struct MockNotificationCard: View {
    private enum Field: Hashable {
        case title
        case body
    }

    @State private var selectedGroup: String = "Purchase"
    @State private var customTitle: String = MockAlertPreset.all[0].title
    @State private var customBody: String = MockAlertPreset.all[0].body
    @State private var statusText: String?
    @FocusState private var focusedField: Field?

    private var groupPresets: [MockAlertPreset] {
        MockAlertPreset.all.filter { $0.group == selectedGroup }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("MOCK NOTIFICATION")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                Spacer()

                Button {
                    pickRandom()
                } label: {
                    Label("Random", systemImage: "shuffle")
                        .font(.appPill)
                        .foregroundStyle(AppColor.sage)
                }
                .buttonStyle(.plain)
            }

            TextField("Title", text: $customTitle)
                .font(.footnote)
                .focused($focusedField, equals: .title)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.next)
                .onSubmit { focusedField = .body }
                .padding(10)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

            TextField("Alert body", text: $customBody)
                .font(.footnote)
                .focused($focusedField, equals: .body)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.send)
                .onSubmit { sendNotification() }
                .padding(10)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(MockAlertPreset.groups, id: \.self) { group in
                        Button {
                            selectedGroup = group
                        } label: {
                            Text(group)
                                .font(.appPill)
                                .foregroundStyle(selectedGroup == group ? .white : AppColor.inkSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(selectedGroup == group ? AppColor.sage : AppColor.inset, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(groupPresets) { preset in
                        Button {
                            customTitle = preset.title
                            customBody = preset.body
                        } label: {
                            Text(preset.label)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button {
                sendNotification()
            } label: {
                Text("Send in 3s")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(AppColor.sage, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
            }

            if let statusText {
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(AppColor.sage)
            }
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    private func pickRandom() {
        guard let preset = MockAlertPreset.all.randomElement() else { return }
        selectedGroup = preset.group
        customTitle = preset.title
        customBody = preset.body
    }

    private func sendNotification() {
        focusedField = nil
        let title = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = customBody.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            statusText = await MockNotificationScheduler.send(
                title: title,
                body: body,
                delaySeconds: 3
            )
        }
    }
}

#Preview("Light") {
    MockNotificationCard()
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    MockNotificationCard()
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.canvas)
        .preferredColorScheme(.dark)
}
