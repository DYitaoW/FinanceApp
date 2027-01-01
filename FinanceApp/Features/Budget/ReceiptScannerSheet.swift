import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// 100% on-device receipt & payment screenshot scanner sheet.
/// Supports VisionKit document camera scanning and Photo Library screenshots,
/// runs local Vision OCR (+ optional `FoundationModels` cleanup verified verbatim),
/// flags potential duplicates, and requires user confirmation before saving.
struct ReceiptScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let homeCurrency: String

    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true

    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \MerchantAlias.lastUsedAt, order: .reverse) private var merchantAliases: [MerchantAlias]
    @Query(sort: \Transaction.occurredAt, order: .reverse) private var existingTransactions: [Transaction]

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showCamera: Bool = false
    @State private var previewImage: UIImage?
    @State private var isScanning: Bool = false
    @State private var scanError: String?

    @State private var hasParsedResult: Bool = false
    @State private var merchant: String = ""
    @State private var amountText: String = ""
    @State private var currencyCode: String = ""
    @State private var direction: TransactionDirection = .purchase
    @State private var occurredAt: Date = Date()
    @State private var selectedCategoryID: UUID?
    @State private var note: String = ""
    @State private var rawOCRText: String = ""
    @State private var showRawText: Bool = false
    @State private var prefilledSplits: [TransactionSplit] = []
    @State private var isSuggestingSplits: Bool = false
    @State private var splitStatusText: String?

    private var parsedAmount: Decimal? {
        DecimalParser.parseExactDecimal(amountText)
    }

    private var potentialDuplicate: Transaction? {
        guard let amount = parsedAmount, amount > 0 else { return nil }
        let cal = Calendar.current
        return existingTransactions.first { tx in
            guard tx.verificationState != .mergedArchive && tx.verificationState != .discarded else { return false }
            let dayDiff = abs(cal.dateComponents([.day], from: cal.startOfDay(for: tx.occurredAt), to: cal.startOfDay(for: occurredAt)).day ?? 99)
            guard dayDiff <= 1 else { return false }
            let txAmt = tx.amountInCurrency(currencyCode) ?? tx.amount
            return txAmt == amount && tx.direction == direction
        }
    }

    private var canSave: Bool {
        guard let amount = parsedAmount, amount > 0 else { return false }
        return !merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if isScanning {
                        scanningStateCard
                    } else if hasParsedResult {
                        reviewForm
                    } else {
                        sourcePickerCard
                    }

                    if let scanError {
                        Text(scanError)
                            .font(.caption)
                            .foregroundStyle(AppColor.budgetRed)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppColor.budgetRedTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .padding(AppMetrics.screenMargin)
            }
            .background(AppColor.canvas)
            .navigationTitle("Scan Receipt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if hasParsedResult && !isScanning {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { saveTransaction() }
                            .fontWeight(.semibold)
                            .disabled(!canSave)
                    }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { await loadPhotoAndScan(newItem) }
            }
            .fullScreenCover(isPresented: $showCamera) {
                DocumentCameraView(
                    onScan: { images in
                        showCamera = false
                        guard !images.isEmpty else { return }
                        Task { await scanImages(images) }
                    },
                    onCancel: { showCamera = false }
                )
                .ignoresSafeArea()
            }
            .onAppear {
                if currencyCode.isEmpty {
                    currencyCode = homeCurrency.uppercased()
                }
            }
        }
    }

    // MARK: - Source Picker

    private var sourcePickerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Receipt or Screenshot")
                    .font(.appMerchant)
                    .foregroundStyle(AppColor.inkPrimary)
                Text("Processed 100% on device with Vision OCR.")
                    .font(.caption)
                    .foregroundStyle(AppColor.inkSecondary)
            }

            if DocumentCameraView.isSupported {
                Button {
                    scanError = nil
                    showCamera = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "camera.viewfinder")
                            .font(.title3)
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(AppColor.sage, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Scan Paper Receipt")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppColor.inkPrimary)
                            Text("Auto-crop with camera")
                                .font(.caption2)
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                    .padding(12)
                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                HStack(spacing: 12) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.title3)
                        .foregroundStyle(AppColor.sage)
                        .frame(width: 40, height: 40)
                        .background(AppColor.sageTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Choose Screenshot or Photo")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppColor.inkPrimary)
                        Text("Bank app, order, or receipt photo")
                            .font(.caption2)
                            .foregroundStyle(AppColor.inkSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColor.inkTertiary)
                }
                .padding(12)
                .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(AppMetrics.cardPadding)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    // MARK: - Scanning Indicator

    private var scanningStateCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.regular)
            Text("Reading receipt on device…")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppColor.inkPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
        )
    }

    // MARK: - Editable Review Form

    private var reviewForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let previewImage {
                HStack(spacing: 12) {
                    Image(uiImage: previewImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 58, height: 74)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: 1)
                        )

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Review Details")
                            .font(.appMerchant)
                            .foregroundStyle(AppColor.inkPrimary)
                        Button("Scan another") {
                            resetScan()
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppColor.sage)
                    }
                    Spacer()
                }
            }

            if let dup = potentialDuplicate {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(AppColor.budgetOrange)
                    Text("Possible duplicate: \(dup.cleanMerchant) · \(BudgetCalculations.compactCurrency(dup.amountInCurrency(currencyCode) ?? dup.amount, code: currencyCode)) on \(dup.occurredAt.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColor.budgetOrangeTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            VStack(spacing: 0) {
                formRow("Merchant") {
                    TextField("Store name", text: $merchant)
                        .multilineTextAlignment(.trailing)
                        .font(.subheadline)
                        .foregroundStyle(AppColor.inkPrimary)
                }

                Divider().overlay(AppColor.hairline)

                formRow("Amount (\(currencyCode))") {
                    TextField("0.00", text: $amountText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.inkPrimary)
                }

                Divider().overlay(AppColor.hairline)

                formRow("Type") {
                    Picker("Type", selection: $direction) {
                        Text("Purchase").tag(TransactionDirection.purchase)
                        Text("Refund").tag(TransactionDirection.refund)
                    }
                    .pickerStyle(.menu)
                    .tint(AppColor.sage)
                }

                Divider().overlay(AppColor.hairline)

                formRow("Category") {
                    Picker("Category", selection: $selectedCategoryID) {
                        ForEach(categories) { category in
                            Text(category.name).tag(Optional(category.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(AppColor.sage)
                }

                Divider().overlay(AppColor.hairline)

                formRow("Date") {
                    DatePicker("Date", selection: $occurredAt, displayedComponents: .date)
                        .labelsHidden()
                }

                Divider().overlay(AppColor.hairline)

                formRow("Note") {
                    TextField("Optional", text: $note)
                        .multilineTextAlignment(.trailing)
                        .font(.subheadline)
                        .foregroundStyle(AppColor.inkPrimary)
                }
            }
            .padding(.horizontal, 14)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )

            // Optional split prefill from scanned receipt line items
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("SPLIT BY LINE ITEMS")
                        .font(.appSectionHeader)
                        .tracking(0.8)
                        .foregroundStyle(AppColor.inkTertiary)
                    Spacer()
                    if isSuggestingSplits {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            Task { await suggestSplitsFromOCR() }
                        } label: {
                            Label(prefilledSplits.isEmpty ? "Prefill split" : "Refresh", systemImage: "square.split.2x1")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColor.sage)
                        }
                        .buttonStyle(.plain)
                        .disabled((parsedAmount ?? .zero) <= 0 || rawOCRText.isEmpty)
                    }
                }

                if !prefilledSplits.isEmpty {
                    ForEach(prefilledSplits) { split in
                        HStack {
                            Text(split.categoryName)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppColor.inkPrimary)
                            Spacer()
                            Text(formatCurrency(split.amount, code: currencyCode))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppColor.inkSecondary)
                        }
                    }

                    Button("Clear split") {
                        prefilledSplits = []
                        splitStatusText = nil
                    }
                    .font(.caption2)
                    .foregroundStyle(AppColor.inkTertiary)
                    .buttonStyle(.plain)
                } else if let splitStatusText {
                    Text(splitStatusText)
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkSecondary)
                } else {
                    Text("Optional: detect category subtotals from items on this receipt.")
                        .font(.caption2)
                        .foregroundStyle(AppColor.inkTertiary)
                }
            }
            .padding(12)
            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )

            DisclosureGroup("Raw OCR text", isExpanded: $showRawText) {
                Text(rawOCRText)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(AppColor.inkSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(AppColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.top, 6)
            }
            .font(.caption.weight(.medium))
            .tint(AppColor.inkSecondary)
            .padding(.horizontal, 4)

            Button {
                saveTransaction()
            } label: {
                Text("Save Transaction")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: AppMetrics.buttonMinHeight)
                    .background(canSave ? AppColor.sage : AppColor.inkTertiary.opacity(0.45), in: RoundedRectangle(cornerRadius: AppMetrics.buttonRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
        }
    }

    private func formRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(AppColor.inkSecondary)
            Spacer(minLength: 12)
            content()
        }
        .padding(.vertical, 12)
    }

    // MARK: - Actions

    private func loadPhotoAndScan(_ item: PhotosPickerItem) async {
        scanError = nil
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                scanError = "Could not load that image."
                return
            }
            await scanImages([image])
        } catch {
            scanError = "Could not read selected image."
        }
    }

    private func scanImages(_ images: [UIImage]) async {
        previewImage = images.first
        isScanning = true
        scanError = nil

        do {
            let text = try await ReceiptScannerEngine.recognizeText(from: images)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                isScanning = false
                scanError = "No readable text found. Try a clearer photo or screenshot."
                return
            }

            let habits = merchantAliases
                .filter(\.createdByUser)
                .prefix(10)
                .compactMap { alias -> String? in
                    guard let cat = alias.defaultCategory?.name, !alias.displayName.isEmpty else { return nil }
                    return "\(alias.displayName) → \(cat)"
                }

            let parsed = await ReceiptScannerEngine.parse(
                rawText: text,
                homeCurrency: homeCurrency,
                useAI: aiFeaturesEnabled,
                availableCategories: categories.map(\.name),
                knownExamples: habits
            )

            rawOCRText = parsed.rawText
            merchant = parsed.merchant
            currencyCode = parsed.currencyCode
            direction = parsed.direction
            occurredAt = parsed.occurredAt
            if let amt = parsed.amount {
                amountText = NSDecimalNumber(decimal: amt).stringValue
            } else {
                amountText = ""
            }
            selectedCategoryID = categories.first { $0.name.lowercased() == parsed.categoryName.lowercased() }?.id
                ?? categories.first { $0.name == "Other" }?.id
                ?? categories.first?.id

            isScanning = false
            hasParsedResult = true
        } catch {
            isScanning = false
            scanError = "Scanning failed: \(error.localizedDescription)"
        }
    }

    private func resetScan() {
        previewImage = nil
        selectedPhotoItem = nil
        hasParsedResult = false
        scanError = nil
        rawOCRText = ""
        showRawText = false
        prefilledSplits = []
        splitStatusText = nil
        merchant = ""
        amountText = ""
        note = ""
    }

    private func saveTransaction() {
        guard let amount = parsedAmount, amount > 0 else { return }
        let cleanMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalMerchant = cleanMerchant.isEmpty ? "Scanned Receipt" : cleanMerchant
        let category = categories.first { $0.id == selectedCategoryID }
            ?? categories.first { $0.name == "Other" }
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        let tx = Transaction(
            amount: amount,
            currencyCode: currencyCode.uppercased(),
            direction: direction,
            occurredAt: occurredAt,
            rawMerchant: finalMerchant,
            cleanMerchant: finalMerchant,
            verificationState: .userConfirmed,
            confidenceScore: 1.0,
            note: cleanNote.isEmpty ? "Scanned receipt" : cleanNote,
            splits: prefilledSplits.count >= 2 ? prefilledSplits : [],
            hasVerifiedDate: true,
            category: category
        )
        modelContext.insert(tx)
        try? modelContext.save()
        dismiss()
    }

    private func suggestSplitsFromOCR() async {
        guard let total = parsedAmount, total > 0 else { return }
        isSuggestingSplits = true
        splitStatusText = nil
        let catPairs = categories.map { ($0.id, $0.name) }
        let defaultCatName = categories.first { $0.id == selectedCategoryID }?.name ?? "Other"
        let suggested = await ReceiptScannerEngine.suggestSplits(
            rawText: rawOCRText,
            totalAmount: total,
            availableCategories: catPairs,
            defaultCategoryName: defaultCatName,
            useAI: aiFeaturesEnabled
        )
        isSuggestingSplits = false
        if suggested.count >= 2 {
            prefilledSplits = suggested
        } else {
            prefilledSplits = []
            splitStatusText = "Only one category detected. You can split manually after saving."
        }
    }
}

#Preview("Light") {
    ReceiptScannerSheet(homeCurrency: "USD")
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    ReceiptScannerSheet(homeCurrency: "USD")
        .modelContainer(PreviewFixtures.populatedContainer())
        .preferredColorScheme(.dark)
}
