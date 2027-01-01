import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// Editable Split Purchase card shown inside `TransactionDetailView`.
/// Lets the user divide a single purchase total across 2+ categories using exact `Decimal` math,
/// with optional one-tap prefill from a linked or newly scanned receipt.
struct TransactionSplitCard: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true

    let transaction: Transaction
    let categories: [Category]

    private struct DraftSplit: Identifiable {
        let id: UUID
        var categoryID: UUID?
        var amountText: String
    }

    @State private var isEditingSplit: Bool = false
    @State private var draftSplits: [DraftSplit] = []
    @State private var statusMessage: String?
    @State private var isPrefilling: Bool = false
    @State private var showPhotoPicker: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showCamera: Bool = false
    @FocusState private var focusedRowID: UUID?

    private var currencySymbol: String {
        BudgetCalculations.currencySymbol(for: transaction.currencyCode)
    }

    private var linkedOCRText: String? {
        let raw = transaction.sourceEvents?
            .sorted { $0.receivedAt < $1.receivedAt }
            .first?
            .combinedDisplayText
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, raw.contains("\n") else { return nil }
        return raw
    }

    private var totalAllocated: Decimal {
        draftSplits.reduce(Decimal.zero) { partial, row in
            partial + max(.zero, DecimalParser.parseExactDecimal(row.amountText) ?? .zero)
        }
    }

    private var remainingAmount: Decimal {
        transaction.amount - totalAllocated
    }

    private var isBalanced: Bool {
        draftSplits.count >= 2
            && abs(remainingAmount) < Decimal(string: "0.005")!
            && draftSplits.allSatisfy { (DecimalParser.parseExactDecimal($0.amountText) ?? .zero) > 0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SPLIT PURCHASE")
                    .font(.appSectionHeader)
                    .tracking(0.8)
                    .foregroundStyle(AppColor.inkTertiary)

                Spacer()

                if transaction.isSplit && !isEditingSplit {
                    Text("\(transaction.splits.count) categories")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.todaySpend)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppColor.todaySpend.opacity(0.12), in: Capsule())
                }

                if focusedRowID != nil {
                    Button("Done") {
                        focusedRowID = nil
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColor.sage)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(AppColor.sageTint, in: Capsule())
                    .buttonStyle(.plain)
                }
            }

            if isEditingSplit {
                editorBody
            } else if transaction.isSplit {
                savedSummaryBody
            } else {
                collapsedPromptBody
            }

            if let statusMessage {
                Text(statusMessage)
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
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            selectedPhotoItem = nil
            Task { await prefillFromPhoto(newItem) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            DocumentCameraView(
                onScan: { images in
                    showCamera = false
                    guard !images.isEmpty else { return }
                    Task { await prefillFromImages(images) }
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
    }

    private var collapsedPromptBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Divide this \(formatCurrency(transaction.amount, code: transaction.currencyCode)) total across multiple categories.")
                .font(.caption)
                .foregroundStyle(AppColor.inkSecondary)

            HStack(spacing: 8) {
                Button {
                    startEditing()
                } label: {
                    Label("Split purchase", systemImage: "square.split.2x1")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 40)
                        .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                }
                .buttonStyle(.plain)

                prefillMenu(compact: true)
            }
        }
    }

    private var savedSummaryBody: some View {
        VStack(spacing: 0) {
            ForEach(Array(transaction.splits.enumerated()), id: \.element.id) { idx, split in
                if idx > 0 {
                    Divider().overlay(AppColor.hairline)
                }
                HStack(spacing: 10) {
                    Text(split.categoryName)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                    Spacer()
                    Text(formatCurrency(split.amount, code: transaction.currencyCode))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .padding(.vertical, 9)
            }

            Divider().overlay(AppColor.hairline).padding(.bottom, 8)

            HStack(spacing: 8) {
                Button {
                    startEditing()
                } label: {
                    Text("Edit split")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 38)
                        .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    removeSplit()
                } label: {
                    Text("Unsplit")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppColor.budgetRed)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(AppColor.budgetRedTint, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var editorBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach($draftSplits) { $row in
                HStack(spacing: 8) {
                    Picker("Category", selection: $row.categoryID) {
                        ForEach(categories) { cat in
                            Text(cat.name).tag(Optional(cat.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(AppColor.inkPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 3) {
                        Text(currencySymbol)
                            .font(.caption)
                            .foregroundStyle(AppColor.inkTertiary)
                        TextField("0.00", text: $row.amountText)
                            .keyboardType(.decimalPad)
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(AppColor.inkPrimary)
                            .focused($focusedRowID, equals: row.id)
                            .frame(width: 72)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Button {
                        if draftSplits.count > 2 {
                            draftSplits.removeAll { $0.id == row.id }
                        }
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(.footnote)
                            .foregroundStyle(draftSplits.count > 2 ? AppColor.inkTertiary : AppColor.hairline)
                    }
                    .buttonStyle(.plain)
                    .disabled(draftSplits.count <= 2)
                }
            }

            HStack(spacing: 8) {
                Button {
                    let otherCat = categories.first { cat in
                        !draftSplits.contains { $0.categoryID == cat.id }
                    } ?? categories.first
                    let defaultRem = remainingAmount > 0 ? NSDecimalNumber(decimal: remainingAmount).stringValue : ""
                    draftSplits.append(DraftSplit(id: UUID(), categoryID: otherCat?.id, amountText: defaultRem))
                } label: {
                    Label("Add row", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColor.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppColor.inset, in: Capsule())
                }
                .buttonStyle(.plain)

                if !isBalanced && remainingAmount > 0 && !draftSplits.isEmpty {
                    Button {
                        autoBalanceRemainder()
                    } label: {
                        Text("Fill remainder")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColor.sage)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(AppColor.sageTint, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                prefillMenu(compact: false)
            }

            // Live balance readout
            HStack {
                if isBalanced {
                    Label("Balanced · \(formatCurrency(transaction.amount, code: transaction.currencyCode))", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColor.sage)
                } else if remainingAmount > 0 {
                    Text("\(formatCurrency(remainingAmount, code: transaction.currencyCode)) left to assign")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.budgetOrange)
                } else {
                    Text("\(formatCurrency(-remainingAmount, code: transaction.currencyCode)) over total")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.budgetRed)
                }
                Spacer()
                if isPrefilling {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.top, 2)

            HStack(spacing: 8) {
                Button {
                    saveSplit()
                } label: {
                    Text("Save Split")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 42)
                        .background(isBalanced ? AppColor.sage : AppColor.inkTertiary.opacity(0.45), in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!isBalanced)

                Button {
                    isEditingSplit = false
                    focusedRowID = nil
                } label: {
                    Text("Cancel")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppColor.inkSecondary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 42)
                        .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func prefillMenu(compact: Bool) -> some View {
        Menu {
            if let ocr = linkedOCRText {
                Button("Use linked receipt text", systemImage: "doc.text") {
                    Task { await applyPrefill(fromRawText: ocr) }
                }
            }
            if DocumentCameraView.isSupported {
                Button("Scan receipt", systemImage: "camera.viewfinder") {
                    focusedRowID = nil
                    showCamera = true
                }
            }
            Button("Choose receipt photo", systemImage: "photo.on.rectangle.angled") {
                focusedRowID = nil
                showPhotoPicker = true
            }
        } label: {
            if compact {
                Label("Prefill", systemImage: "doc.text.viewfinder")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(AppColor.inkPrimary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: AppMetrics.insetRadius, style: .continuous))
            } else {
                Image(systemName: "doc.text.viewfinder")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColor.inkSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(AppColor.inset, in: Capsule())
            }
        }
        .disabled(isPrefilling)
        .accessibilityLabel("Prefill split from receipt")
    }

    // MARK: - Actions

    private func startEditing() {
        statusMessage = nil
        if transaction.isSplit {
            draftSplits = transaction.splits.map { split in
                DraftSplit(
                    id: split.id,
                    categoryID: split.categoryID ?? categories.first { $0.name == split.categoryName }?.id,
                    amountText: NSDecimalNumber(decimal: split.amount).stringValue
                )
            }
        } else {
            var halfRaw = transaction.amount / Decimal(2)
            var half = Decimal()
            NSDecimalRound(&half, &halfRaw, 2, .plain)
            let remainder = max(.zero, transaction.amount - half)
            let firstCat = transaction.category?.id ?? categories.first?.id
            let secondCat = categories.first { $0.id != firstCat }?.id ?? firstCat
            draftSplits = [
                DraftSplit(id: UUID(), categoryID: firstCat, amountText: NSDecimalNumber(decimal: half).stringValue),
                DraftSplit(id: UUID(), categoryID: secondCat, amountText: NSDecimalNumber(decimal: remainder).stringValue)
            ]
        }
        isEditingSplit = true
    }

    private func autoBalanceRemainder() {
        guard !draftSplits.isEmpty, remainingAmount > 0 else { return }
        let lastIdx = draftSplits.count - 1
        let current = max(.zero, DecimalParser.parseExactDecimal(draftSplits[lastIdx].amountText) ?? .zero)
        let updated = current + remainingAmount
        draftSplits[lastIdx].amountText = NSDecimalNumber(decimal: updated).stringValue
    }

    private func saveSplit() {
        guard isBalanced else { return }
        let resolved: [TransactionSplit] = draftSplits.compactMap { row in
            guard let amt = DecimalParser.parseExactDecimal(row.amountText), amt > 0 else { return nil }
            let cat = categories.first { $0.id == row.categoryID }
            return TransactionSplit(
                id: row.id,
                categoryID: cat?.id,
                categoryName: cat?.name ?? "Other",
                amount: amt
            )
        }
        guard resolved.count >= 2 else { return }
        transaction.splits = resolved
        try? modelContext.save()
        focusedRowID = nil
        isEditingSplit = false
        statusMessage = "Split saved across \(resolved.count) categories."
    }

    private func removeSplit() {
        transaction.splits = []
        try? modelContext.save()
        isEditingSplit = false
        statusMessage = "Returned to single category."
    }

    private func prefillFromPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                statusMessage = "Could not load that image."
                return
            }
            await prefillFromImages([image])
        } catch {
            statusMessage = "Could not read selected image."
        }
    }

    private func prefillFromImages(_ images: [UIImage]) async {
        isPrefilling = true
        statusMessage = nil
        do {
            let text = try await ReceiptScannerEngine.recognizeText(from: images)
            isPrefilling = false
            await applyPrefill(fromRawText: text)
        } catch {
            isPrefilling = false
            statusMessage = "Receipt scan failed."
        }
    }

    private func applyPrefill(fromRawText text: String) async {
        isPrefilling = true
        let catPairs = categories.map { ($0.id, $0.name) }
        let suggested = await ReceiptScannerEngine.suggestSplits(
            rawText: text,
            totalAmount: transaction.amount,
            availableCategories: catPairs,
            defaultCategoryName: transaction.category?.name ?? "Other",
            useAI: aiFeaturesEnabled
        )
        isPrefilling = false

        if suggested.count >= 2 {
            draftSplits = suggested.map {
                DraftSplit(
                    id: $0.id,
                    categoryID: $0.categoryID,
                    amountText: NSDecimalNumber(decimal: $0.amount).stringValue
                )
            }
            isEditingSplit = true
            statusMessage = "Prefilled \(suggested.count) categories — review and tap Save Split."
        } else {
            if !isEditingSplit { startEditing() }
            statusMessage = "Couldn't detect multiple line-item categories. Adjust splits manually."
        }
    }
}

#Preview("Light") {
    let container = PreviewFixtures.populatedContainer()
    let tx = try? container.mainContext.fetch(FetchDescriptor<Transaction>()).first
    let cats = (try? container.mainContext.fetch(FetchDescriptor<Category>())) ?? []
    return Group {
        if let tx {
            TransactionSplitCard(transaction: tx, categories: cats)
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
    let tx = try? container.mainContext.fetch(FetchDescriptor<Transaction>()).first
    let cats = (try? container.mainContext.fetch(FetchDescriptor<Category>())) ?? []
    return Group {
        if let tx {
            TransactionSplitCard(transaction: tx, categories: cats)
                .padding()
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColor.canvas)
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
