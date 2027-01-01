import SwiftUI

/// Isolated input bar for the AI Assistant so `@FocusState` and per-keystroke text updates
/// never force a re-render of the chat transcript or the navigation bar's Lottie mascot.
struct AssistantInputBar: View {
    let canRunAI: Bool
    let isThinking: Bool
    let clearTrigger: Int
    let dismissTrigger: Int
    let onSend: (String) -> Void
    let onScanCamera: () -> Void
    let onPickPhoto: () -> Void
    let onTypingChanged: (Bool) -> Void

    @State private var inputText: String = ""
    @FocusState private var isInputFocused: Bool

    private var canSend: Bool {
        canRunAI && !isThinking && !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Menu {
                    if DocumentCameraView.isSupported {
                        Button("Scan Paper Receipt", systemImage: "camera.viewfinder") {
                            isInputFocused = false
                            onScanCamera()
                        }
                    }
                    Button("Choose Screenshot or Photo", systemImage: "photo.on.rectangle.angled") {
                        isInputFocused = false
                        onPickPhoto()
                    }
                } label: {
                    Image(systemName: "camera.viewfinder")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                        .frame(width: 38, height: 38)
                        .background(AppColor.surface, in: Circle())
                        .overlay(Circle().stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth))
                }
                .menuOrder(.fixed)
                .disabled(isThinking)
                .accessibilityLabel("Scan receipt or screenshot")

                TextField(canRunAI ? "Ask Kandy anything…" : "AI unavailable", text: $inputText, axis: .vertical)
                    .font(.body)
                    .lineLimit(1...4)
                    .focused($isInputFocused)
                    .disabled(!canRunAI)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .frame(minHeight: 40)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(isInputFocused ? AppColor.sage.opacity(0.65) : AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .onTapGesture {
                        if canRunAI {
                            isInputFocused = true
                        }
                    }
                    .submitLabel(.send)
                    .onSubmit {
                        submit()
                    }

                Button(action: submit) {
                    Image(systemName: "arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(canSend ? AppColor.sage : AppColor.inkTertiary.opacity(0.4), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel("Send message")
            }

            Text("Responses may be inaccurate. Always double-check your numbers.")
                .font(.system(size: 10.5))
                .foregroundStyle(AppColor.inkTertiary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 4)
        }
        .padding(.horizontal, 14)
        .padding(.top, 9)
        .padding(.bottom, 6)
        .background(AppColor.canvas)
        .onChange(of: clearTrigger) { _, _ in
            inputText = ""
        }
        .onChange(of: dismissTrigger) { _, _ in
            isInputFocused = false
        }
        .onChange(of: isInputFocused) { _, focused in
            onTypingChanged(focused || !inputText.isEmpty)
        }
    }

    private func submit() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, canRunAI, !isThinking else { return }
        inputText = ""
        isInputFocused = false
        onSend(trimmed)
    }
}

#Preview("Light") {
    VStack {
        Spacer()
        Divider().overlay(AppColor.hairline)
        AssistantInputBar(
            canRunAI: true,
            isThinking: false,
            clearTrigger: 0,
            dismissTrigger: 0,
            onSend: { _ in },
            onScanCamera: {},
            onPickPhoto: {},
            onTypingChanged: { _ in }
        )
    }
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    VStack {
        Spacer()
        Divider().overlay(AppColor.hairline)
        AssistantInputBar(
            canRunAI: true,
            isThinking: false,
            clearTrigger: 0,
            dismissTrigger: 0,
            onSend: { _ in },
            onScanCamera: {},
            onPickPhoto: {},
            onTypingChanged: { _ in }
        )
    }
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
