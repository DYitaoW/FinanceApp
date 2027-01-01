import SwiftUI

/// Shared warm editorial palette for Cash-Flow Sankey tiers, links, and detail ledger rows.
/// Color families reinforce the hierarchy:
/// - **Sources:** Slate Blue (`Income`) · Bright Red (`Extra spend`)
/// - **Saved family:** Sage (`Saved`) · Mineral Teal (`Goals`) · Fresh Sage (`Remaining`)
/// - **Spend family:** Terracotta (`Spend`) · Warm Amber/Clay (`Fixed`) · Plum/Ochre/Rose/Taupe (`Flexible`)
enum CashFlowPalette {
    static let income = AppColor.todaySpend
    static let extraSpend = AppColor.budgetRedBright

    static let saved = AppColor.sage
    static let goals = Color.dynamic(light: 0x5E7E7A, dark: 0x88ACA7)       // mineral teal
    static let remaining = Color.dynamic(light: 0x628C71, dark: 0x8BB89B)   // fresh sage

    static let spend = AppColor.terracotta
    static let fixedBills = AppColor.budgetOrange
    static let flexible = Color.dynamic(light: 0x7A7288, dark: 0xA89FB8)    // muted plum

    static let goalColors: [Color] = [
        Color.dynamic(light: 0x5E7E7A, dark: 0x88ACA7), // mineral teal
        AppColor.refund,                                // deep sage-teal
        Color.dynamic(light: 0x72A18D, dark: 0x99C4B1)  // soft eucalyptus
    ]

    static let fixedColors: [Color] = [
        AppColor.budgetOrange,                          // warm amber
        Color.dynamic(light: 0xB58463, dark: 0xD4A484), // clay
        Color.dynamic(light: 0x9A7355, dark: 0xC49C7E)  // toasted ochre
    ]

    static let flexibleColors: [Color] = [
        Color.dynamic(light: 0x7A7288, dark: 0xA89FB8), // muted plum
        AppColor.budgetYellow,                          // ochre yellow
        Color.dynamic(light: 0x9E5D66, dark: 0xC98A93), // dusty rose
        Color.dynamic(light: 0x8A7F6B, dark: 0xB5AA96), // warm taupe
        Color.dynamic(light: 0x6D7B9C, dark: 0x98A6C7)  // slate periwinkle
    ]

    static func goalColor(at index: Int) -> Color {
        goalColors[index % goalColors.count]
    }

    static func fixedColor(at index: Int) -> Color {
        fixedColors[index % fixedColors.count]
    }

    static func flexibleColor(at index: Int) -> Color {
        flexibleColors[index % flexibleColors.count]
    }
}

/// Full-width hierarchical 4-tier Sankey Cash-Flow Breakdown.
/// Bars span edge-to-edge regardless of text length:
/// - **Tier 1 labels** float just right of the left bar over the wide inflow ribbon.
/// - **Tier 2 labels** sit cleanly above/below their bars (zero horizontal collision).
/// - **Tier 3 labels** sit right-aligned inside the middle ribbon gutter (left of Tier 3 bar).
/// - **Tier 4 labels** sit right-aligned inside the right ribbon gutter (left of the right-edge bar).
struct CashFlowSankeyCard: View {
    enum Style {
        case compact
        case expanded
        /// Full uncondensed wide diagram without card chrome (used inside `CashFlowZoomView`).
        case canvas
    }

    let flow: InsightsFlowCalculations.CashFlowBreakdown
    let homeCurrency: String
    var style: Style = .compact
    var showChevron: Bool = false
    var showExpandHint: Bool = false
    var showIncomeHint: Bool = true
    var onSetIncome: (() -> Void)? = nil
    var onExpand: (() -> Void)? = nil

    /// Natural uncondensed canvas width for `.canvas` mode.
    static func preferredCanvasWidth(for flow: InsightsFlowCalculations.CashFlowBreakdown) -> CGFloat {
        flow.hasIncome ? 780 : 620
    }

    /// Natural uncondensed canvas height for `.canvas` mode.
    static func preferredCanvasHeight(for flow: InsightsFlowCalculations.CashFlowBreakdown) -> CGFloat {
        let count = leafCount(for: flow)
        return flow.hasIncome
            ? max(460, CGFloat(count) * 64 + 130)
            : max(380, CGFloat(count) * 58 + 110)
    }

    private static func leafCount(for flow: InsightsFlowCalculations.CashFlowBreakdown) -> Int {
        var count = 0
        if flow.hasIncome && flow.surplus > 0 && flow.savingsAdded > 0 {
            count += max(1, flow.savingsGoals.count)
        }
        if flow.totalOutflows > 0 {
            if flow.fixedBills > 0 {
                count += max(1, flow.fixedCategories.count)
            }
            if flow.flexibleTotal > 0 {
                count += max(1, flow.flexibleCategories.count)
            }
        }
        return max(2, count)
    }

    private var rightLeafCount: Int {
        Self.leafCount(for: flow)
    }

    private var diagramHeight: CGFloat {
        switch style {
        case .canvas:
            return Self.preferredCanvasHeight(for: flow)
        case .expanded:
            return flow.hasIncome
                ? max(410, CGFloat(rightLeafCount) * 52 + 96)
                : max(315, CGFloat(rightLeafCount) * 48 + 84)
        case .compact:
            return flow.hasIncome
                ? max(276, CGFloat(rightLeafCount) * 34 + 78)
                : max(220, CGFloat(rightLeafCount) * 32 + 68)
        }
    }

    var body: some View {
        if style == .canvas {
            sankeyDiagram
                .frame(width: Self.preferredCanvasWidth(for: flow), height: diagramHeight)
        } else {
            cardBody
        }
    }

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if flow.totalOutflows <= 0 && !flow.hasIncome {
                Text("No income or spending logged in this period yet.")
                    .font(.footnote)
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(.vertical, 12)
            } else if let onExpand {
                sankeyDiagram
                    .frame(height: diagramHeight)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onExpand)
            } else {
                sankeyDiagram
                    .frame(height: diagramHeight)
            }

            if showExpandHint && (flow.totalOutflows > 0 || flow.hasIncome) {
                if let onExpand {
                    Button(action: onExpand) {
                        HStack(spacing: 5) {
                            Spacer()
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Tap to expand & zoom")
                                .font(.caption2.weight(.medium))
                        }
                        .foregroundStyle(AppColor.inkTertiary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Expands cash flow diagram to zoom and pan")
                } else {
                    HStack(spacing: 5) {
                        Spacer()
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Tap to expand & zoom")
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(AppColor.inkTertiary)
                }
            }

            if !flow.hasIncome, let onSetIncome {
                Divider().overlay(AppColor.hairline)
                Button(action: onSetIncome) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                            .font(.caption)
                            .foregroundStyle(AppColor.sage)
                        Text("Add monthly income to see saved vs spend flow")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.sage)
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            } else if showIncomeHint && !flow.hasIncome {
                Text("Add monthly income in Budget Settings to see saved vs spend flow.")
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkTertiary)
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

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(flow.hasIncome ? "Income to outflows" : "Where spending went")
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)

                if flow.hasIncome {
                    if flow.deficit > 0 {
                        Text("\(BudgetCalculations.compactCurrency(flow.deficit, code: homeCurrency)) extra spend over income")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(CashFlowPalette.extraSpend)
                    } else if flow.savingsAdded > 0 && flow.unallocatedSurplus > 0 {
                        Text("\(BudgetCalculations.compactCurrency(flow.surplus, code: homeCurrency)) saved · \(BudgetCalculations.compactCurrency(flow.unallocatedSurplus, code: homeCurrency)) remaining")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(CashFlowPalette.saved)
                    } else if flow.surplus > 0 {
                        Text("\(BudgetCalculations.compactCurrency(flow.surplus, code: homeCurrency)) remaining")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(CashFlowPalette.saved)
                    } else {
                        Text("Balanced with income")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                } else {
                    Text("\(BudgetCalculations.compactCurrency(flow.totalOutflows, code: homeCurrency)) total spend")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                if flow.hasIncome && flow.incomeTotal > 0 {
                    let pct = Int((flow.outflowShareOfIncome * 100).rounded())
                    Text("\(pct)% spent")
                        .font(.appPill)
                        .monospacedDigit()
                        .foregroundStyle(flow.deficit > 0 ? CashFlowPalette.extraSpend : CashFlowPalette.saved)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(flow.deficit > 0 ? AppColor.budgetRedTint : AppColor.sageTint, in: Capsule())
                }

                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
        }
    }

    // MARK: - Sankey Geometry & Rendering

    private enum LabelPlacement {
        /// Right of the bar, left-aligned over the outgoing ribbon (Tier 1).
        case rightOfBar
        /// Centered horizontally over the bar, vertically positioned above or below it (Tier 2).
        case centeredAboveOrBelow
        /// Left of the bar, right-aligned over the incoming ribbon (Tiers 3 & 4).
        case leftOfBar
    }

    private struct SankeyNode: Identifiable {
        let id: String
        let column: Int
        let title: String
        let amount: Decimal
        let percentText: String?
        let color: Color
        let rect: CGRect
        let placement: LabelPlacement
        let labelCenterX: CGFloat
        let labelMaxWidth: CGFloat
        var labelY: CGFloat
        let compactInline: Bool
        let skipCollision: Bool
    }

    private struct SankeyLink {
        let startX: CGFloat
        let startTopY: CGFloat
        let startBottomY: CGFloat
        let endX: CGFloat
        let endTopY: CGFloat
        let endBottomY: CGFloat
        let color: Color
    }

    private struct TierEntry {
        let id: String
        let parentID: String?
        let title: String
        let amount: Decimal
        let color: Color
    }

    private var sankeyDiagram: some View {
        GeometryReader { geo in
            let layout = computeLayout(in: geo.size)

            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for link in layout.links {
                        var path = Path()
                        let midX = (link.startX + link.endX) / 2
                        path.move(to: CGPoint(x: link.startX, y: link.startTopY))
                        path.addCurve(
                            to: CGPoint(x: link.endX, y: link.endTopY),
                            control1: CGPoint(x: midX, y: link.startTopY),
                            control2: CGPoint(x: midX, y: link.endTopY)
                        )
                        path.addLine(to: CGPoint(x: link.endX, y: link.endBottomY))
                        path.addCurve(
                            to: CGPoint(x: link.startX, y: link.startBottomY),
                            control1: CGPoint(x: midX, y: link.endBottomY),
                            control2: CGPoint(x: midX, y: link.startBottomY)
                        )
                        path.closeSubpath()
                        context.fill(path, with: .color(link.color.opacity(0.42)))
                    }

                    for node in layout.nodes {
                        let rounded = Path(roundedRect: node.rect, cornerRadius: 3)
                        context.fill(rounded, with: .color(node.color))
                    }
                }

                ForEach(layout.nodes) { node in
                    nodeLabel(node)
                }
            }
        }
    }

    @ViewBuilder
    private func nodeLabel(_ node: SankeyNode) -> some View {
        let isCompact = style == .compact
        let isCanvas = style == .canvas
        let titleFont: Font = .system(size: isCanvas ? 12.5 : (isCompact ? 8.5 : 10), weight: .semibold)
        let amtFont: Font = .system(size: isCanvas ? 11.5 : (isCompact ? 8 : 9.5), weight: .medium)
        let pctFont: Font = .system(size: isCanvas ? 10.5 : (isCompact ? 7.5 : 8.5), weight: .regular)

        let horizontalAlign: HorizontalAlignment = {
            switch node.placement {
            case .rightOfBar: return .leading
            case .centeredAboveOrBelow: return .center
            case .leftOfBar: return .trailing
            }
        }()
        let frameAlign: Alignment = {
            switch node.placement {
            case .rightOfBar: return .leading
            case .centeredAboveOrBelow: return .center
            case .leftOfBar: return .trailing
            }
        }()

        let pill = Group {
            if node.placement == .centeredAboveOrBelow {
                // Tier 2 sits cleanly above/below its bar so both name + amount (+ %) stay crisp.
                VStack(alignment: .center, spacing: 1) {
                    Text(node.title)
                        .font(.system(size: isCanvas ? 13 : (isCompact ? 9 : 10.5), weight: .semibold))
                        .foregroundStyle(node.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(spacing: 3) {
                        Text(BudgetCalculations.compactCurrency(node.amount, code: homeCurrency))
                            .font(.system(size: isCanvas ? 12 : (isCompact ? 8.5 : 9.5), weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkPrimary)
                        if let pct = node.percentText {
                            Text("· \(pct)")
                                .font(pctFont)
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, isCanvas ? 9 : 6)
                .padding(.vertical, isCanvas ? 5 : 3)
                .background(AppColor.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(node.color.opacity(0.35), lineWidth: 0.75)
                )
            } else if node.compactInline {
                HStack(spacing: 3) {
                    Text(node.title)
                        .font(titleFont)
                        .foregroundStyle(AppColor.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.74)
                    Text(BudgetCalculations.compactCurrency(node.amount, code: homeCurrency))
                        .font(amtFont)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkSecondary)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 1.5)
                .background(AppColor.surface.opacity(0.92), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(AppColor.hairline.opacity(0.65), lineWidth: 0.5)
                )
            } else {
                VStack(alignment: horizontalAlign, spacing: 0.5) {
                    Text(node.title)
                        .font(titleFont)
                        .foregroundStyle(AppColor.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.74)
                    HStack(spacing: 2.5) {
                        Text(BudgetCalculations.compactCurrency(node.amount, code: homeCurrency))
                            .font(amtFont)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.inkSecondary)
                        if let pctText = node.percentText, !isCompact || node.rect.height >= 30 {
                            Text("· \(pctText)")
                                .font(pctFont)
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkTertiary)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, isCanvas ? 8 : 4.5)
                .padding(.vertical, isCanvas ? 4 : 2)
                .background(AppColor.surface.opacity(0.92), in: RoundedRectangle(cornerRadius: isCanvas ? 7 : 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: isCanvas ? 7 : 5, style: .continuous)
                        .stroke(AppColor.hairline.opacity(0.65), lineWidth: 0.5)
                )
            }
        }
        .frame(maxWidth: max(44, node.labelMaxWidth), alignment: frameAlign)

        pill
            .position(x: node.labelCenterX, y: node.labelY)
    }

    private func computeLayout(in size: CGSize) -> (nodes: [SankeyNode], links: [SankeyLink]) {
        let isCompact = style == .compact
        let isCanvas = style == .canvas
        let barW: CGFloat = isCanvas ? 13 : (isCompact ? 8 : 10)
        let topPad: CGFloat = isCanvas ? 58 : (isCompact ? 34 : 42)
        let bottomPad: CGFloat = isCanvas ? 58 : (isCompact ? 34 : 42)
        let usableH = max(72, size.height - topPad - bottomPad)

        var nodes: [SankeyNode] = []
        var links: [SankeyLink] = []

        func dVal(_ d: Decimal) -> Double {
            max(0, NSDecimalNumber(decimal: d).doubleValue)
        }

        func pctLabel(_ part: Decimal, of total: Decimal) -> String? {
            guard total > 0 else { return nil }
            let pct = Int((NSDecimalNumber(decimal: part / total).doubleValue * 100).rounded())
            return "\(pct)%"
        }

        func scaledHeights(amounts: [Decimal], available: CGFloat, minHeight: CGFloat) -> [CGFloat] {
            guard !amounts.isEmpty else { return [] }
            let total = max(1.0, amounts.reduce(0.0) { $0 + dVal($1) })
            var heights = amounts.map { max(minHeight, available * CGFloat(dVal($0) / total)) }
            let sum = heights.reduce(0, +)
            if sum > available {
                let factor = available / max(1, sum)
                heights = heights.map { max(4, $0 * factor) }
            }
            return heights
        }

        func placeColumn(
            entries: [TierEntry],
            column: Int,
            x: CGFloat,
            gap: CGFloat,
            minHeight: CGFloat,
            placement: LabelPlacement,
            labelMaxWidth: CGFloat,
            denominator: Decimal
        ) -> [String: CGRect] {
            guard !entries.isEmpty else { return [:] }
            let availH = max(24, usableH - gap * CGFloat(max(0, entries.count - 1)))
            let heights = scaledHeights(amounts: entries.map(\.amount), available: availH, minHeight: minHeight)
            let totalH = heights.reduce(0, +) + gap * CGFloat(max(0, entries.count - 1))
            var curY = topPad + (usableH - totalH) / 2
            var rects: [String: CGRect] = [:]
            let padFromBar: CGFloat = isCanvas ? 10 : (isCompact ? 4 : 5)
            let capOffset: CGFloat = isCanvas ? 28 : (isCompact ? 18 : 22)

            for (idx, entry) in entries.enumerated() {
                let h = heights[idx]
                let rect = CGRect(x: x, y: curY, width: barW, height: h)
                rects[entry.id] = rect

                let centerX: CGFloat
                let labelY: CGFloat
                let skipCollision: Bool
                switch placement {
                case .rightOfBar:
                    centerX = rect.maxX + padFromBar + labelMaxWidth / 2
                    labelY = rect.midY
                    skipCollision = false
                case .leftOfBar:
                    centerX = rect.minX - padFromBar - labelMaxWidth / 2
                    labelY = rect.midY
                    skipCollision = false
                case .centeredAboveOrBelow:
                    centerX = min(size.width - labelMaxWidth / 2, max(labelMaxWidth / 2, rect.midX))
                    let placeAbove = (idx == 0)
                    labelY = placeAbove
                        ? max(isCompact ? 15 : 19, rect.minY - capOffset)
                        : min(size.height - (isCompact ? 15 : 19), rect.maxY + capOffset)
                    skipCollision = true
                }

                nodes.append(SankeyNode(
                    id: entry.id,
                    column: column,
                    title: entry.title,
                    amount: entry.amount,
                    percentText: (column == 0 && flow.deficit <= 0) ? nil : pctLabel(entry.amount, of: denominator),
                    color: entry.color,
                    rect: rect,
                    placement: placement,
                    labelCenterX: centerX,
                    labelMaxWidth: labelMaxWidth,
                    labelY: labelY,
                    compactInline: isCompact && placement != .centeredAboveOrBelow && h < 23,
                    skipCollision: skipCollision
                ))
                curY += h + gap
            }
            return rects
        }

        func connectChildren(
            entries: [TierEntry],
            parentRects: [String: CGRect],
            childRects: [String: CGRect]
        ) {
            var parentCursor: [String: CGFloat] = parentRects.mapValues(\.minY)
            let parentSums: [String: Double] = Dictionary(grouping: entries.compactMap { e -> (String, Decimal)? in
                guard let pid = e.parentID else { return nil }
                return (pid, e.amount)
            }, by: \.0).mapValues { max(1, $0.reduce(0.0) { $0 + dVal($1.1) }) }

            for entry in entries {
                guard let pid = entry.parentID,
                      let pRect = parentRects[pid],
                      let cRect = childRects[entry.id] else { continue }
                let pTotal = parentSums[pid] ?? 1
                let cursor = parentCursor[pid] ?? pRect.minY
                let span = min(pRect.maxY - cursor, pRect.height * CGFloat(dVal(entry.amount) / pTotal))
                links.append(SankeyLink(
                    startX: pRect.maxX,
                    startTopY: cursor,
                    startBottomY: cursor + max(2, span),
                    endX: cRect.minX,
                    endTopY: cRect.minY,
                    endBottomY: cRect.maxY,
                    color: entry.color
                ))
                parentCursor[pid] = cursor + max(0, span)
            }
        }

        func spendHierarchy(parentID: String) -> (tier3: [TierEntry], tier4: [TierEntry]) {
            var t3: [TierEntry] = []
            var t4: [TierEntry] = []

            if flow.fixedBills > 0 {
                t3.append(TierEntry(id: "fixed", parentID: parentID, title: "Fixed", amount: flow.fixedBills, color: CashFlowPalette.fixedBills))
                if flow.fixedCategories.isEmpty {
                    t4.append(TierEntry(id: "fixed-leaf", parentID: "fixed", title: "Bills", amount: flow.fixedBills, color: CashFlowPalette.fixedColor(at: 0)))
                } else {
                    for (idx, cat) in flow.fixedCategories.enumerated() {
                        t4.append(TierEntry(id: "leaf-\(cat.id)", parentID: "fixed", title: cat.name, amount: cat.amount, color: CashFlowPalette.fixedColor(at: idx)))
                    }
                }
            }

            if flow.flexibleTotal > 0 {
                t3.append(TierEntry(id: "flexible", parentID: parentID, title: "Flexible", amount: flow.flexibleTotal, color: CashFlowPalette.flexible))
                if flow.flexibleCategories.isEmpty {
                    t4.append(TierEntry(id: "flex-leaf", parentID: "flexible", title: "Spending", amount: flow.flexibleTotal, color: CashFlowPalette.flexibleColor(at: 0)))
                } else {
                    for (idx, cat) in flow.flexibleCategories.enumerated() {
                        t4.append(TierEntry(id: "leaf-\(cat.id)", parentID: "flexible", title: cat.name, amount: cat.amount, color: CashFlowPalette.flexibleColor(at: idx)))
                    }
                }
            }

            return (t3, t4)
        }

        // Edge-to-edge horizontal span! Long labels never squish the bars.
        let edgeInset: CGFloat = isCanvas ? 12 : 2
        let fullSpan = max(120, size.width - barW - edgeInset * 2)
        let padFromBar: CGFloat = isCanvas ? 10 : (isCompact ? 4 : 5)

        if flow.hasIncome && flow.deficit == 0 {
            // 4-TIER SURPLUS HIERARCHY:
            // Tier 1: [Income]  (bar flush left, label rightOfBar inside 0→1)
            // Tier 2: [Saved, Spend]  (label centeredAboveOrBelow)
            // Tier 3: [Goals, Remaining, Fixed, Flexible]  (label leftOfBar inside 1→2)
            // Tier 4: [Goal leaves, Fixed leaves, Flexible leaves]  (bar flush right, label leftOfBar inside 2→3)
            let x0 = edgeInset
            let x1 = edgeInset + round(fullSpan * 0.32)
            let x2 = edgeInset + round(fullSpan * 0.66)
            let x3 = edgeInset + fullSpan

            let w0 = max(50, x1 - (x0 + barW) - padFromBar * 2)
            let w1 = max(72, min(116, size.width * 0.32))
            let w2 = max(52, x2 - (x1 + barW) - padFromBar * 2)
            let w3 = max(56, x3 - (x2 + barW) - padFromBar * 2)

            let pctBase = max(flow.incomeTotal, Decimal(1))

            let tier1: [TierEntry] = [
                TierEntry(id: "income", parentID: nil, title: "Income", amount: flow.incomeTotal, color: CashFlowPalette.income)
            ]
            let r1 = placeColumn(
                entries: tier1, column: 0, x: x0, gap: 0, minHeight: 24,
                placement: .rightOfBar, labelMaxWidth: w0, denominator: pctBase
            )

            var tier2: [TierEntry] = []
            if flow.surplus > 0 {
                tier2.append(TierEntry(id: "saved", parentID: "income", title: "Saved", amount: flow.surplus, color: CashFlowPalette.saved))
            }
            if flow.totalOutflows > 0 {
                tier2.append(TierEntry(id: "spend", parentID: "income", title: "Spend", amount: flow.totalOutflows, color: CashFlowPalette.spend))
            }
            guard !tier2.isEmpty else { return (nodes, links) }

            let r2 = placeColumn(
                entries: tier2, column: 1, x: x1, gap: isCompact ? 14 : 20, minHeight: isCompact ? 14 : 18,
                placement: .centeredAboveOrBelow, labelMaxWidth: w1, denominator: pctBase
            )
            connectChildren(entries: tier2, parentRects: r1, childRects: r2)

            var tier3: [TierEntry] = []
            var tier4: [TierEntry] = []

            if flow.surplus > 0 {
                let allocatedGoals = min(flow.surplus, flow.savingsAdded)
                if allocatedGoals > 0 {
                    tier3.append(TierEntry(id: "goals", parentID: "saved", title: "Goals", amount: allocatedGoals, color: CashFlowPalette.goals))
                    if flow.savingsGoals.isEmpty {
                        tier4.append(TierEntry(id: "goal-default", parentID: "goals", title: "Savings", amount: allocatedGoals, color: CashFlowPalette.goalColor(at: 0)))
                    } else {
                        for (idx, g) in flow.savingsGoals.enumerated() {
                            tier4.append(TierEntry(id: "leaf-\(g.id)", parentID: "goals", title: g.name, amount: g.amount, color: CashFlowPalette.goalColor(at: idx)))
                        }
                    }
                }
                if flow.unallocatedSurplus > 0 {
                    tier3.append(TierEntry(id: "remaining", parentID: "saved", title: "Remaining", amount: flow.unallocatedSurplus, color: CashFlowPalette.remaining))
                }
            }

            if flow.totalOutflows > 0 {
                let spendSplit = spendHierarchy(parentID: "spend")
                tier3.append(contentsOf: spendSplit.tier3)
                tier4.append(contentsOf: spendSplit.tier4)
            }

            let hasTier4 = !tier4.isEmpty
            let t3X = hasTier4 ? x2 : x3
            let t3W = hasTier4 ? w2 : max(64, x3 - (x1 + barW) - padFromBar * 2)
            let r3 = placeColumn(
                entries: tier3, column: 2, x: t3X, gap: isCompact ? 9 : 13, minHeight: isCompact ? 10 : 14,
                placement: .leftOfBar, labelMaxWidth: t3W, denominator: pctBase
            )
            connectChildren(entries: tier3, parentRects: r2, childRects: r3)

            if hasTier4 {
                let r4 = placeColumn(
                    entries: tier4, column: 3, x: x3, gap: isCompact ? 7 : 10, minHeight: isCompact ? 6 : 8,
                    placement: .leftOfBar, labelMaxWidth: w3, denominator: pctBase
                )
                connectChildren(entries: tier4, parentRects: r3, childRects: r4)
            }
        } else if flow.hasIncome && flow.deficit > 0 {
            // 4-TIER EXTRA SPEND MODE (full width):
            let totalVolume = max(flow.totalOutflows, flow.incomeTotal + flow.deficit)
            let x0 = edgeInset
            let x1 = edgeInset + round(fullSpan * 0.32)
            let x2 = edgeInset + round(fullSpan * 0.66)
            let x3 = edgeInset + fullSpan

            let w0 = max(54, x1 - (x0 + barW) - padFromBar * 2)
            let w1 = max(72, min(116, size.width * 0.32))
            let w2 = max(52, x2 - (x1 + barW) - padFromBar * 2)
            let w3 = max(56, x3 - (x2 + barW) - padFromBar * 2)

            let tier1: [TierEntry] = [
                TierEntry(id: "income", parentID: nil, title: "Income", amount: flow.incomeTotal, color: CashFlowPalette.income),
                TierEntry(id: "extra-spend", parentID: nil, title: "Extra spend", amount: flow.deficit, color: CashFlowPalette.extraSpend)
            ]
            let r1 = placeColumn(
                entries: tier1, column: 0, x: x0, gap: isCompact ? 16 : 22, minHeight: isCompact ? 14 : 18,
                placement: .rightOfBar, labelMaxWidth: w0, denominator: totalVolume
            )

            let tier2: [TierEntry] = [
                TierEntry(id: "spend", parentID: nil, title: "Spend", amount: flow.totalOutflows, color: CashFlowPalette.spend)
            ]
            let r2 = placeColumn(
                entries: tier2, column: 1, x: x1, gap: 0, minHeight: 24,
                placement: .centeredAboveOrBelow, labelMaxWidth: w1, denominator: totalVolume
            )

            if let spendRect = r2["spend"], let incRect = r1["income"], let extRect = r1["extra-spend"] {
                let incSpan = spendRect.height * CGFloat(dVal(flow.incomeTotal) / max(1, dVal(totalVolume)))
                links.append(SankeyLink(
                    startX: incRect.maxX,
                    startTopY: incRect.minY,
                    startBottomY: incRect.maxY,
                    endX: spendRect.minX,
                    endTopY: spendRect.minY,
                    endBottomY: spendRect.minY + max(2, incSpan),
                    color: CashFlowPalette.income
                ))
                links.append(SankeyLink(
                    startX: extRect.maxX,
                    startTopY: extRect.minY,
                    startBottomY: extRect.maxY,
                    endX: spendRect.minX,
                    endTopY: spendRect.minY + max(2, incSpan),
                    endBottomY: spendRect.maxY,
                    color: CashFlowPalette.extraSpend
                ))
            }

            let spendSplit = spendHierarchy(parentID: "spend")
            let r3 = placeColumn(
                entries: spendSplit.tier3, column: 2, x: x2, gap: isCompact ? 12 : 16, minHeight: isCompact ? 12 : 16,
                placement: .leftOfBar, labelMaxWidth: w2, denominator: totalVolume
            )
            connectChildren(entries: spendSplit.tier3, parentRects: r2, childRects: r3)

            let r4 = placeColumn(
                entries: spendSplit.tier4, column: 3, x: x3, gap: isCompact ? 7 : 10, minHeight: isCompact ? 6 : 8,
                placement: .leftOfBar, labelMaxWidth: w3, denominator: totalVolume
            )
            connectChildren(entries: spendSplit.tier4, parentRects: r3, childRects: r4)
        } else {
            // 3-TIER OUTFLOWS-ONLY HIERARCHY (full width):
            let x0 = edgeInset
            let x1 = edgeInset + round(fullSpan * 0.50)
            let x2 = edgeInset + fullSpan

            let w0 = max(62, x1 - (x0 + barW) - padFromBar * 2)
            let w1 = max(76, min(124, size.width * 0.36))
            let w2 = max(66, x2 - (x1 + barW) - padFromBar * 2)

            let tier1: [TierEntry] = [
                TierEntry(id: "spend", parentID: nil, title: "Spend", amount: flow.totalOutflows, color: CashFlowPalette.spend)
            ]
            let r1 = placeColumn(
                entries: tier1, column: 0, x: x0, gap: 0, minHeight: 24,
                placement: .rightOfBar, labelMaxWidth: w0, denominator: flow.totalOutflows
            )

            let spendSplit = spendHierarchy(parentID: "spend")
            let r2 = placeColumn(
                entries: spendSplit.tier3, column: 1, x: x1, gap: isCompact ? 14 : 18, minHeight: isCompact ? 12 : 16,
                placement: .centeredAboveOrBelow, labelMaxWidth: w1, denominator: flow.totalOutflows
            )
            connectChildren(entries: spendSplit.tier3, parentRects: r1, childRects: r2)

            let r3 = placeColumn(
                entries: spendSplit.tier4, column: 2, x: x2, gap: isCompact ? 8 : 11, minHeight: isCompact ? 6 : 8,
                placement: .leftOfBar, labelMaxWidth: w2, denominator: flow.totalOutflows
            )
            connectChildren(entries: spendSplit.tier4, parentRects: r2, childRects: r3)
        }

        // Vertical collision avoidance within each ribbon column.
        let edgePad: CGFloat = isCanvas ? 24 : (isCompact ? 12 : 16)
        for col in 0...3 {
            let indices = nodes.indices
                .filter { nodes[$0].column == col && !nodes[$0].skipCollision }
                .sorted { nodes[$0].labelY < nodes[$1].labelY }
            guard indices.count > 1 else { continue }
            for i in 1..<indices.count {
                let prev = nodes[indices[i - 1]]
                let cur = nodes[indices[i]]
                let step: CGFloat = isCanvas
                    ? 46
                    : (isCompact
                        ? ((prev.compactInline && cur.compactInline) ? 20 : 28)
                        : 33)
                if cur.labelY - prev.labelY < step {
                    nodes[indices[i]].labelY = prev.labelY + step
                }
            }
            if let last = indices.last, nodes[last].labelY > size.height - edgePad {
                let overflow = nodes[last].labelY - (size.height - edgePad)
                for idx in indices {
                    nodes[idx].labelY = max(edgePad, nodes[idx].labelY - overflow)
                }
            }
        }

        return (nodes, links)
    }
}

#Preview("4-Tier Surplus (Light)") {
    CashFlowSankeyCard(
        flow: .init(
            periodLabel: "December",
            hasIncome: true,
            isConfiguredIncome: true,
            incomeTotal: 5200,
            loggedIncome: 0,
            configuredIncome: 5200,
            refunds: 45,
            totalOutflows: 3180,
            fixedBills: 1650,
            fixedCategories: [
                .init(id: "rent", name: "Housing", amount: 1320, shareOfOutflows: 0.42),
                .init(id: "utils", name: "Utilities", amount: 330, shareOfOutflows: 0.10)
            ],
            flexibleTotal: 1530,
            flexibleCategories: [
                .init(id: "groceries", name: "Groceries", amount: 540, shareOfOutflows: 0.17),
                .init(id: "dining", name: "Dining", amount: 420, shareOfOutflows: 0.13),
                .init(id: "shopping", name: "Shopping", amount: 310, shareOfOutflows: 0.10),
                .init(id: "other", name: "Other", amount: 260, shareOfOutflows: 0.08)
            ],
            savingsAdded: 800,
            savingsGoals: [
                .init(id: "emerg", name: "Emergency Fund", amount: 500, shareOfOutflows: 0.25),
                .init(id: "trip", name: "Japan Trip", amount: 300, shareOfOutflows: 0.15)
            ],
            surplus: 2020,
            unallocatedSurplus: 1220,
            deficit: 0
        ),
        homeCurrency: "USD",
        style: .compact,
        showChevron: true
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Long Names (Light)") {
    CashFlowSankeyCard(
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
        homeCurrency: "USD",
        style: .expanded
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Extra Spend (Warm Dark)") {
    CashFlowSankeyCard(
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
        homeCurrency: "USD",
        style: .expanded
    )
    .padding()
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
