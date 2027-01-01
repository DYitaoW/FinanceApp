import SwiftUI

/// Full-screen interactive zoom & pan viewer for the uncondensed Cash-Flow Sankey diagram.
/// Supports pinch-to-zoom (`MagnifyGesture`), double-tap Fit/100% toggle, momentum scrolling
/// in both axes, and crisp `-` / `Fit` / `100%` / `+` controls.
struct CashFlowZoomView: View {
    @Environment(\.dismiss) private var dismiss

    let flow: InsightsFlowCalculations.CashFlowBreakdown
    let homeCurrency: String

    @State private var zoomScale: CGFloat = 1.0
    @GestureState private var pinchMultiplier: CGFloat = 1.0
    @State private var viewportSize: CGSize = CGSize(width: 390, height: 700)

    private let minZoom: CGFloat = 0.40
    private let maxZoom: CGFloat = 2.40

    private var baseWidth: CGFloat {
        CashFlowSankeyCard.preferredCanvasWidth(for: flow)
    }

    private var baseHeight: CGFloat {
        CashFlowSankeyCard.preferredCanvasHeight(for: flow)
    }

    private var fitZoom: CGFloat {
        guard viewportSize.width > 40, baseWidth > 0 else { return 0.5 }
        let widthFit = (viewportSize.width - 28) / baseWidth
        let heightFit = (viewportSize.height - 160) / baseHeight
        return max(minZoom, min(1.0, min(widthFit, heightFit)))
    }

    private var effectiveZoom: CGFloat {
        max(minZoom, min(maxZoom, zoomScale * pinchMultiplier))
    }

    var body: some View {
        ZStack {
            AppColor.canvas
                .ignoresSafeArea()

            GeometryReader { geo in
                ScrollView([.horizontal, .vertical], showsIndicators: true) {
                    ZStack(alignment: .topLeading) {
                        CashFlowSankeyCard(
                            flow: flow,
                            homeCurrency: homeCurrency,
                            style: .canvas
                        )
                        .scaleEffect(effectiveZoom, anchor: .topLeading)
                    }
                    .frame(
                        width: max(geo.size.width, baseWidth * effectiveZoom + 32),
                        height: max(geo.size.height - 120, baseHeight * effectiveZoom + 120),
                        alignment: .center
                    )
                    .padding(.vertical, 64)
                    .padding(.horizontal, 16)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            let isNearFit = abs(zoomScale - fitZoom) < 0.08
                            zoomScale = isNearFit ? 1.0 : fitZoom
                        }
                    }
                }
                .simultaneousGesture(
                    MagnifyGesture()
                        .updating($pinchMultiplier) { value, state, _ in
                            state = value.magnification
                        }
                        .onEnded { value in
                            zoomScale = max(minZoom, min(maxZoom, zoomScale * value.magnification))
                        }
                )
                .onAppear {
                    viewportSize = geo.size
                }
                .onChange(of: geo.size) { _, newSize in
                    viewportSize = newSize
                }
            }

            // Floating translucent top bar
            VStack {
                topBar
                Spacer()
                bottomZoomControls
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AppColor.inkPrimary)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(AppColor.hairline.opacity(0.8), lineWidth: 0.75))
            }
            .accessibilityLabel("Close expanded cash flow")

            VStack(alignment: .leading, spacing: 1) {
                Text("Cash Flow")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppColor.inkPrimary)
                if !flow.periodLabel.isEmpty {
                    Text(flow.periodLabel)
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    zoomScale = 1.0
                }
            } label: {
                Text("\(Int((effectiveZoom * 100).rounded()))%")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(AppColor.inkPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(AppColor.hairline.opacity(0.8), lineWidth: 0.75))
            }
            .accessibilityLabel("Reset zoom to 100 percent")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var bottomZoomControls: some View {
        HStack(spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    zoomScale = max(minZoom, (zoomScale - 0.25).rounded(to: 0.05))
                }
            } label: {
                Image(systemName: "minus.magnifyingglass")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(effectiveZoom <= minZoom + 0.01 ? AppColor.inkTertiary : AppColor.inkPrimary)
                    .frame(width: 40, height: 38)
            }
            .disabled(effectiveZoom <= minZoom + 0.01)
            .accessibilityLabel("Zoom out")

            Divider()
                .frame(height: 18)
                .overlay(AppColor.hairline)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    zoomScale = fitZoom
                }
            } label: {
                Text("Fit")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(abs(zoomScale - fitZoom) < 0.05 ? AppColor.sage : AppColor.inkPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 38)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    zoomScale = 1.0
                }
            } label: {
                Text("100%")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(abs(zoomScale - 1.0) < 0.05 ? AppColor.sage : AppColor.inkPrimary)
                    .padding(.horizontal, 10)
                    .frame(height: 38)
            }

            Divider()
                .frame(height: 18)
                .overlay(AppColor.hairline)

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    zoomScale = min(maxZoom, (zoomScale + 0.25).rounded(to: 0.05))
                }
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(effectiveZoom >= maxZoom - 0.01 ? AppColor.inkTertiary : AppColor.inkPrimary)
                    .frame(width: 40, height: 38)
            }
            .disabled(effectiveZoom >= maxZoom - 0.01)
            .accessibilityLabel("Zoom in")
        }
        .padding(.horizontal, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(AppColor.hairline.opacity(0.85), lineWidth: 0.75))
        .padding(.bottom, 16)
    }
}

private extension CGFloat {
    func rounded(to step: CGFloat) -> CGFloat {
        (self / step).rounded() * step
    }
}

#Preview("Light") {
    CashFlowZoomView(
        flow: .init(
            periodLabel: "December",
            hasIncome: true,
            isConfiguredIncome: true,
            incomeTotal: 5200,
            loggedIncome: 0,
            configuredIncome: 5200,
            refunds: 0,
            totalOutflows: 3450,
            fixedBills: 1750,
            fixedCategories: [
                .init(id: "bills", name: "Bills & Utilities", amount: 1250, shareOfOutflows: 0.36),
                .init(id: "subs", name: "Subscriptions & Apps", amount: 500, shareOfOutflows: 0.14)
            ],
            flexibleTotal: 1700,
            flexibleCategories: [
                .init(id: "trans", name: "Transportation", amount: 610, shareOfOutflows: 0.18),
                .init(id: "health", name: "Health & Wellness", amount: 480, shareOfOutflows: 0.14),
                .init(id: "dining", name: "Dining & Coffee", amount: 350, shareOfOutflows: 0.10),
                .init(id: "other", name: "Other", amount: 260, shareOfOutflows: 0.08)
            ],
            savingsAdded: 750,
            savingsGoals: [
                .init(id: "emerg", name: "Emergency Fund", amount: 450, shareOfOutflows: 0.25),
                .init(id: "home", name: "Home Down Payment", amount: 300, shareOfOutflows: 0.17)
            ],
            surplus: 1750,
            unallocatedSurplus: 1000,
            deficit: 0
        ),
        homeCurrency: "USD"
    )
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    CashFlowZoomView(
        flow: .init(
            periodLabel: "December",
            hasIncome: true,
            isConfiguredIncome: true,
            incomeTotal: 3200,
            loggedIncome: 0,
            configuredIncome: 3200,
            refunds: 0,
            totalOutflows: 4450,
            fixedBills: 1950,
            fixedCategories: [
                .init(id: "rent", name: "Housing", amount: 1550, shareOfOutflows: 0.35),
                .init(id: "subs", name: "Bills & Utilities", amount: 400, shareOfOutflows: 0.09)
            ],
            flexibleTotal: 2500,
            flexibleCategories: [
                .init(id: "groceries", name: "Groceries", amount: 720, shareOfOutflows: 0.16),
                .init(id: "dining", name: "Dining", amount: 680, shareOfOutflows: 0.15),
                .init(id: "travel", name: "Travel", amount: 640, shareOfOutflows: 0.14),
                .init(id: "other", name: "Other", amount: 460, shareOfOutflows: 0.10)
            ],
            savingsAdded: 0,
            savingsGoals: [],
            surplus: 0,
            unallocatedSurplus: 0,
            deficit: 1250
        ),
        homeCurrency: "USD"
    )
    .preferredColorScheme(.dark)
}
