import SwiftData
import SwiftUI

/// Reusable card for viewing, toggling preset, and adding custom cross-category tags
/// on a `Transaction`. Also persists user-created tags in `UserDefaults` so they appear
/// as one-tap suggestions on future transactions.
struct TransactionTagsCard: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.customTagsKey) private var savedCustomTagsRaw: String = ""

    let transaction: Transaction

    @State private var draftTag: String = ""
    @FocusState private var isDraftFocused: Bool

    private var savedCustomTags: [String] {
        savedCustomTagsRaw
            .split(separator: ",")
            .map { Transaction.normalizeTag(String($0)) }
            .filter { !$0.isEmpty }
    }

    private var allAvailableTags: [String] {
        var seen: Set<String> = []
        var merged: [String] = []
        for item in transaction.tags + savedCustomTags + Transaction.presetTags {
            let norm = Transaction.normalizeTag(item)
            guard !norm.isEmpty else { continue }
            let key = norm.lowercased()
            if seen.insert(key).inserted {
                merged.append(norm)
            }
        }
        return merged
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TAGS")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                Spacer()

                if !transaction.tags.isEmpty {
                    Text("\(transaction.tags.count) selected")
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkSecondary)
                }
            }

            // Custom tag input row
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("#")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)

                    TextField("Add custom tag", text: $draftTag)
                        .font(.footnote)
                        .foregroundStyle(AppColor.inkPrimary)
                        .focused($isDraftFocused)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(addCustomTag)
                }
                .padding(.horizontal, 11)
                .frame(height: 36)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                .onTapGesture { isDraftFocused = true }

                Button(action: addCustomTag) {
                    Image(systemName: "plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(
                            Transaction.normalizeTag(draftTag).isEmpty ? AppColor.inkTertiary.opacity(0.4) : AppColor.sage,
                            in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .disabled(Transaction.normalizeTag(draftTag).isEmpty)
                .accessibilityLabel("Add custom tag")
            }

            // Chip grid of active, custom, and preset tags
            TagWrapGrid(spacing: 7) {
                ForEach(allAvailableTags, id: \.self) { tag in
                    let isActive = transaction.hasTag(tag)
                    Button {
                        toggleTag(tag)
                    } label: {
                        HStack(spacing: 4) {
                            Text("#\(tag)")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            if isActive {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .bold))
                            }
                        }
                        .foregroundStyle(isActive ? AppColor.sage : AppColor.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(isActive ? AppColor.sageTint : AppColor.inset, in: Capsule())
                        .overlay(
                            Capsule()
                                .stroke(isActive ? AppColor.sage.opacity(0.45) : Color.clear, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(.plain)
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

    private func toggleTag(_ tag: String) {
        var current = transaction.tags
        let targetKey = Transaction.normalizeTag(tag).lowercased()
        if let idx = current.firstIndex(where: { $0.lowercased() == targetKey }) {
            current.remove(at: idx)
        } else {
            current.append(tag)
        }
        transaction.tags = current
        try? modelContext.save()
    }

    private func addCustomTag() {
        let norm = Transaction.normalizeTag(draftTag)
        guard !norm.isEmpty else { return }

        if !transaction.hasTag(norm) {
            var current = transaction.tags
            current.append(norm)
            transaction.tags = current
            try? modelContext.save()
        }

        // Persist for reuse across future transactions if not already a preset.
        let isPreset = Transaction.presetTags.contains { $0.lowercased() == norm.lowercased() }
        if !isPreset {
            var customs = savedCustomTags
            if !customs.contains(where: { $0.lowercased() == norm.lowercased() }) {
                customs.append(norm)
                savedCustomTagsRaw = Transaction.serializeTags(customs)
            }
        }

        draftTag = ""
        isDraftFocused = false
    }
}

/// Simple wrapping horizontal layout for pill chips (zero third-party deps).
private struct TagWrapGrid: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

#Preview("Light") {
    let container = PreviewFixtures.populatedContainer()
    let tx = (try? container.mainContext.fetch(FetchDescriptor<Transaction>()).first)
    return Group {
        if let tx {
            TransactionTagsCard(transaction: tx)
                .padding()
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .modelContainer(container)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    let container = PreviewFixtures.populatedContainer()
    let tx = (try? container.mainContext.fetch(FetchDescriptor<Transaction>()).first)
    return Group {
        if let tx {
            TransactionTagsCard(transaction: tx)
                .padding()
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
