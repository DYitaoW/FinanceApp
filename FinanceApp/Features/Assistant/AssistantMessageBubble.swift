import SwiftUI

/// Renders a single User (iMessage-style outgoing blob) or Assistant (editorial text box) message inside the chat stream.
struct AssistantMessageBubble: View {
    let message: AssistantChatMessage
    var isLatestAssistant: Bool = false
    var onSaveDraft: ((AssistantResultCard.DraftExpenseCardData) -> Void)?
    var onSaveRule: ((AssistantResultCard.DraftMerchantRuleCardData) -> Void)?
    var onSaveContribution: ((AssistantResultCard.DraftSavingsContributionCardData) -> Void)?
    var onSaveBudgetUpdate: ((AssistantResultCard.DraftBudgetUpdateCardData) -> Void)?
    var onDismissDraft: ((UUID) -> Void)?
    var onOpenTransaction: ((UUID) -> Void)?
    var onOpenMerchant: ((String) -> Void)?
    var onTapFollowUp: ((String) -> Void)?

    private static let userBubbleFill = Color.dynamic(light: 0x4F6F5E, dark: 0x3D5E4C)
    private static let userBubbleShape = UserMessageBubbleShape()

    var body: some View {
        if message.role == .user {
            HStack(alignment: .bottom, spacing: 0) {
                Spacer(minLength: 52)
                Text(message.text)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
                    .padding(.leading, 14)
                    .padding(.trailing, 14 + UserMessageBubbleShape.tailWidth)
                    .padding(.vertical, 10)
                    .background(Self.userBubbleFill, in: Self.userBubbleShape)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 0) {
                    Text(message.text)
                        .font(.subheadline)
                        .foregroundStyle(AppColor.inkPrimary)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                    Spacer(minLength: 28)
                }

                ForEach(message.cards) { card in
                    AssistantResultCardView(
                        card: card,
                        onSaveDraft: onSaveDraft,
                        onSaveRule: onSaveRule,
                        onSaveContribution: onSaveContribution,
                        onSaveBudgetUpdate: onSaveBudgetUpdate,
                        onDismissDraft: onDismissDraft,
                        onOpenTransaction: onOpenTransaction,
                        onOpenMerchant: onOpenMerchant
                    )
                }

                if isLatestAssistant && !message.followUps.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(message.followUps, id: \.self) { chip in
                                Button {
                                    onTapFollowUp?(chip)
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(chip)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(AppColor.sage)
                                        Image(systemName: "arrow.up.right")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(AppColor.sage.opacity(0.75))
                                    }
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(AppColor.sageTint, in: Capsule())
                                    .overlay(Capsule().stroke(AppColor.sage.opacity(0.22), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Outgoing iMessage-style rounded blob with a smooth bottom-right tail.
private nonisolated struct UserMessageBubbleShape: Shape {
    static let tailWidth: CGFloat = 6
    let cornerRadius: CGFloat = 18

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let tail = Self.tailWidth
        let bodyRight = max(tail, w - tail)
        let r = min(cornerRadius, min(bodyRight / 2, h / 2))
        let tailStartY = max(r, h - 11)

        var path = Path()
        path.move(to: CGPoint(x: r, y: 0))
        path.addLine(to: CGPoint(x: bodyRight - r, y: 0))
        path.addQuadCurve(to: CGPoint(x: bodyRight, y: r), control: CGPoint(x: bodyRight, y: 0))
        path.addLine(to: CGPoint(x: bodyRight, y: tailStartY))
        // Smooth outward curve to tail tip
        path.addCurve(
            to: CGPoint(x: w, y: h),
            control1: CGPoint(x: bodyRight, y: h - 4),
            control2: CGPoint(x: w - 1.5, y: h - 0.5)
        )
        // Return curve under tail into the bottom edge
        path.addCurve(
            to: CGPoint(x: bodyRight - 8, y: h - 2),
            control1: CGPoint(x: w - 4.2, y: h),
            control2: CGPoint(x: bodyRight - 2.5, y: h - 0.8)
        )
        path.addQuadCurve(to: CGPoint(x: bodyRight - 14, y: h), control: CGPoint(x: bodyRight - 11, y: h))
        path.addLine(to: CGPoint(x: r, y: h))
        path.addQuadCurve(to: CGPoint(x: 0, y: h - r), control: CGPoint(x: 0, y: h))
        path.addLine(to: CGPoint(x: 0, y: r))
        path.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: 0, y: 0))
        path.closeSubpath()
        return path
    }
}

#Preview("Light") {
    VStack(spacing: 14) {
        AssistantMessageBubble(message: .init(role: .user, text: "How's my budget this month?"))
        AssistantMessageBubble(message: .init(role: .user, text: "Also check if I have any big bills coming up before payday next week."))
        AssistantMessageBubble(message: .init(
            role: .assistant,
            text: "You have $700 left this month after $180 in upcoming bills.",
            cards: [.budgetStatus(.init(
                id: UUID(), title: "Overall Budget", periodLabel: "December",
                spent: 1120, upcomingBills: 180, limit: 2000, remaining: 700,
                perDayLeft: 58, currencyCode: "USD", isOverall: true
            ))]
        ))
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    VStack(spacing: 14) {
        AssistantMessageBubble(message: .init(role: .user, text: "How's my budget this month?"))
        AssistantMessageBubble(message: .init(
            role: .assistant,
            text: "You have $700 left this month after $180 in upcoming bills."
        ))
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
