import PhotosUI
import SwiftData
import SwiftUI
import UIKit

/// Full-height on-device AI Assistant chat view (hides the global tab bar while open).
/// Uses on-demand SwiftData fetches instead of live `@Query` arrays so pushing the view
/// and opening the keyboard feel instantaneous.
struct AssistantView: View {
    var isPushed: Bool = true
    var initialThreadID: UUID? = nil

    @Environment(\.modelContext) private var modelContext

    @AppStorage(AppPreferences.defaultCurrencyKey) private var homeCurrency: String = Locale.current.currency?.identifier ?? "USD"
    @AppStorage(AppPreferences.aiFeaturesEnabledKey) private var aiFeaturesEnabled: Bool = true

    @AppStorage("kandy.assistant.lastGreetingQuip") private var lastGreetingQuip: String = ""

    @State private var engine = AssistantEngine()
    @State private var activeThreadID: UUID?
    @State private var messages: [AssistantChatMessage] = []
    @State private var threadSummary: String?
    @State private var inputText: String = ""
    @State private var isThinking: Bool = false
    @State private var showingHistory: Bool = false
    @State private var showingMemory: Bool = false
    @State private var activeDestination: AssistantDestination?
    @State private var showCamera: Bool = false
    @State private var showPhotoPicker: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var greetingQuip: AssistantPersonality.GreetingQuip = .init(
        text: "No bones about it—your budget's right here.",
        isCelebration: false
    )
    @State private var mascotMood: KandyBotView.Mood = .idle
    @State private var moodResetTask: Task<Void, Never>?
    @State private var memoryTask: Task<Void, Never>?
    @State private var thinkingPhraseIndex: Int = 0
    @State private var thinkingRotationTask: Task<Void, Never>?
    @State private var memoryToast: String?
    @FocusState private var isInputFocused: Bool

    private var currentThinkingPhrase: String {
        let phrases = AssistantPersonality.thinkingPhrases
        return phrases[thinkingPhraseIndex % phrases.count]
    }

    private enum AssistantDestination: Identifiable, Hashable {
        case transaction(UUID)
        case merchant(String)

        var id: String {
            switch self {
            case .transaction(let id): "tx-\(id.uuidString)"
            case .merchant(let name): "m-\(name)"
            }
        }
    }

    private var canRunAI: Bool {
        aiFeaturesEnabled && AIModelRuntime.isAvailable
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if messages.isEmpty {
                            assistantIntroTitle
                        }

                        greetingBubble

                        if let memoryToast {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption2)
                                    .foregroundStyle(AppColor.sage)
                                Text(memoryToast)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(AppColor.inkPrimary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AppColor.sageTint, in: Capsule())
                        }

                        if messages.isEmpty {
                            suggestionsSection
                        } else {
                            ForEach(messages) { message in
                                let isLatest = (message.id == messages.last?.id && message.role == .assistant && !isThinking)
                                AssistantMessageBubble(
                                    message: message,
                                    isLatestAssistant: isLatest,
                                    onSaveDraft: { draft in saveDraftExpense(draft, inMessageID: message.id) },
                                    onSaveRule: { rule in saveDraftMerchantRule(rule, inMessageID: message.id) },
                                    onSaveContribution: { contrib in saveDraftContribution(contrib, inMessageID: message.id) },
                                    onSaveBudgetUpdate: { update in saveDraftBudgetUpdate(update, inMessageID: message.id) },
                                    onDismissDraft: { draftID in dismissAnyDraft(draftID, inMessageID: message.id) },
                                    onOpenTransaction: { txID in activeDestination = .transaction(txID) },
                                    onOpenMerchant: { name in activeDestination = .merchant(name) },
                                    onTapFollowUp: { prompt in send(prompt) }
                                )
                                .id(message.id)
                            }

                            if isThinking {
                                HStack(alignment: .top, spacing: 0) {
                                    HStack(spacing: 8) {
                                        ProgressView()
                                            .controlSize(.small)
                                        Text(currentThinkingPhrase)
                                            .font(.caption)
                                            .foregroundStyle(AppColor.inkSecondary)
                                            .id(thinkingPhraseIndex)
                                            .transition(.opacity)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                                    )
                                    .animation(.easeInOut(duration: 0.25), value: thinkingPhraseIndex)
                                    Spacer(minLength: 48)
                                }
                                .id("thinking")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AppMetrics.screenMargin)
                    .padding(.top, 14)
                    .padding(.bottom, 18)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) { _, _ in
                    scrollToBottom(proxy: proxy)
                }
                .onChange(of: isThinking) { _, thinking in
                    if thinking {
                        startThinkingRotation()
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("thinking", anchor: .bottom) }
                    } else {
                        stopThinkingRotation()
                    }
                }
            }

            Divider().overlay(AppColor.hairline)

            inputBar
        }
        .background(AppColor.canvas)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                KandyBotView(mood: mascotMood, size: 38) {
                    // One-shot moods (`.quip`) return cleanly to the current resting expression.
                    if !isThinking {
                        mascotMood = (isInputFocused || !inputText.isEmpty) ? .listening : restingMood()
                    }
                }
                .onTapGesture {
                    guard !isThinking else { return }
                    if messages.isEmpty {
                        refreshGreetingQuip()
                    } else {
                        moodResetTask?.cancel()
                        mascotMood = .quip
                    }
                }
            }

            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("New Chat", systemImage: "square.and.pencil") {
                        startNewChat()
                    }
                    .disabled(messages.isEmpty || isThinking)

                    Button("Chat History", systemImage: "clock.arrow.circlepath") {
                        isInputFocused = false
                        showingHistory = true
                    }

                    Button("Kandy Memory", systemImage: "brain.head.profile") {
                        isInputFocused = false
                        showingMemory = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                }
                .accessibilityLabel("Assistant options")
            }
        }
        .navigationDestination(isPresented: $showingHistory) {
            HistoryView(mode: .assistant) { selectedID in
                loadThread(id: selectedID)
            }
        }
        .navigationDestination(item: $activeDestination) { destination in
            switch destination {
            case .transaction(let id):
                let desc = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == id })
                if let tx = try? modelContext.fetch(desc).first {
                    TransactionDetailView(transaction: tx)
                } else {
                    Text("Transaction not found")
                        .font(.subheadline)
                        .foregroundStyle(AppColor.inkSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(AppColor.canvas)
                }
            case .merchant(let name):
                MerchantInsightView(merchantName: name, symbolName: "storefront")
            }
        }
        .onAppear {
            if let initialThreadID, activeThreadID == nil {
                loadThread(id: initialThreadID)
            }
            refreshGreetingQuip()
        }
        .onChange(of: isInputFocused) { _, focused in
            updateTypingMood(isTyping: focused || !inputText.isEmpty)
        }
        .onChange(of: inputText) { _, newValue in
            updateTypingMood(isTyping: isInputFocused || !newValue.isEmpty)
        }
        .onDisappear {
            stopThinkingRotation()
            moodResetTask?.cancel()
            memoryTask?.cancel()
            memoryTask = nil
            engine.releaseSession()
        }
        .sheet(isPresented: $showingMemory) {
            AssistantMemorySheet()
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            selectedPhotoItem = nil
            Task { await handleSelectedScreenshot(newItem) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            DocumentCameraView(
                onScan: { images in
                    showCamera = false
                    guard !images.isEmpty else { return }
                    Task { await scanImagesIntoChat(images, sourceLabel: "Scanned receipt") }
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Intro Title + Greeting Bubble

    /// Shown above the greeting until the user sends their first question.
    private var assistantIntroTitle: some View {
        VStack(spacing: 2) {
            Text("Ask Kandy")
                .font(.appDisplay(24))
                .foregroundStyle(AppColor.inkPrimary)

            Text(canRunAI ? "Private on-device spending helper" : "Apple Intelligence is currently unavailable")
                .font(.caption)
                .foregroundStyle(AppColor.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 2)
    }

    /// Incoming chat-style greeting speech bubble from Kandy at the top of the conversation.
    private var greetingBubble: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(greetingQuip.text)
                .font(.subheadline)
                .foregroundStyle(AppColor.inkPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                )
            Spacer(minLength: 32)
        }
        .padding(.top, 2)
    }

    private var suggestionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SUGGESTIONS")
                .font(.appSectionHeader)
                .tracking(0.8)
                .foregroundStyle(AppColor.inkTertiary)
                .padding(.horizontal, 2)

            ForEach(AssistantEngine.suggestedPrompts, id: \.self) { prompt in
                Button {
                    send(prompt)
                } label: {
                    HStack {
                        Text(prompt)
                            .font(.subheadline)
                            .foregroundStyle(AppColor.inkPrimary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColor.inkTertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isThinking || !canRunAI)
            }
        }
    }

    // MARK: - Lightweight Input Bar (instant keyboard response)

    private var inputBar: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Menu {
                    if DocumentCameraView.isSupported {
                        Button("Scan Paper Receipt", systemImage: "camera.viewfinder") {
                            isInputFocused = false
                            showCamera = true
                        }
                    }
                    Button("Choose Screenshot or Photo", systemImage: "photo.on.rectangle.angled") {
                        isInputFocused = false
                        showPhotoPicker = true
                    }
                } label: {
                    Image(systemName: "camera.viewfinder")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppColor.inkPrimary)
                        .frame(width: 38, height: 38)
                        .background(AppColor.surface, in: Circle())
                        .overlay(Circle().stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth))
                }
                .disabled(isThinking)
                .accessibilityLabel("Scan receipt or screenshot")

                TextField(canRunAI ? "Ask Kandy anything…" : "AI unavailable", text: $inputText, axis: .vertical)
                    .font(.body)
                    .lineLimit(1...4)
                    .focused($isInputFocused)
                    .disabled(!canRunAI)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                    )
                    .submitLabel(.send)
                    .onSubmit {
                        send(inputText)
                    }

                Button {
                    send(inputText)
                } label: {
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
    }

    private var canSend: Bool {
        canRunAI && !isThinking && !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - On-Demand SwiftData Loading

    private func buildLiveSnapshot() -> AssistantDataSnapshot {
        let txDesc = FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        let transactions = (try? modelContext.fetch(txDesc)) ?? []
        let budgetRules = (try? modelContext.fetch(FetchDescriptor<BudgetRule>())) ?? []
        let goals = (try? modelContext.fetch(FetchDescriptor<SavingsGoal>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        let recurring = (try? modelContext.fetch(FetchDescriptor<RecurringExpense>(sortBy: [SortDescriptor(\.nextDueDate)]))) ?? []
        let categories = (try? modelContext.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        let trips = (try? modelContext.fetch(FetchDescriptor<Trip>(sortBy: [SortDescriptor(\.startDate, order: .reverse)]))) ?? []
        let reviewDesc = FetchDescriptor<ReviewItem>(predicate: #Predicate { $0.statusRaw == "open" })
        let reviewCount = ReviewItem.visibleOpenItems(from: (try? modelContext.fetch(reviewDesc)) ?? []).count

        return AssistantDataSnapshot.build(
            transactions: transactions,
            budgetRules: budgetRules,
            savingsGoals: goals,
            recurringExpenses: recurring,
            categories: categories,
            homeCurrency: homeCurrency,
            trips: trips,
            openReviewCount: reviewCount
        )
    }

    private func loadThread(id: UUID) {
        memoryTask?.cancel()
        memoryTask = nil
        let desc = FetchDescriptor<AssistantThread>(predicate: #Predicate { $0.id == id })
        guard let existing = try? modelContext.fetch(desc).first else { return }
        activeThreadID = existing.id
        messages = existing.messages
        threadSummary = existing.compactSummary
    }

    // MARK: - Actions

    private func send(_ rawText: String) {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, canRunAI, !isThinking else { return }

        memoryTask?.cancel()
        memoryTask = nil
        inputText = ""
        isInputFocused = false

        let priorHistory = messages
        let priorSummary = threadSummary
        messages.append(AssistantChatMessage(role: .user, text: trimmed))
        persistThread()

        var savedMemoryThisTurn = false
        if let remembered = AssistantMemoryStore.extractNote(from: trimmed) {
            AssistantMemoryStore.add(remembered)
            savedMemoryThisTurn = true
            showMemoryToast("Noted in memory")
        }

        let snapshot = buildLiveSnapshot()

        isThinking = true
        Task { @MainActor in
            let result = await engine.respond(
                to: trimmed,
                history: priorHistory,
                existingSummary: priorSummary,
                snapshot: snapshot
            )
            threadSummary = result.updatedSummary
            messages.append(AssistantChatMessage(
                role: .assistant,
                text: result.reply,
                cards: result.cards,
                followUps: result.followUps
            ))
            isThinking = false
            let followUpMood = moodAfterReply(result: result, savedMemory: savedMemoryThisTurn)
            playTalkingThen(followUpMood)
            persistThread()
            scheduleBackgroundMemoryKeeper()
        }
    }

    private func moodAfterReply(result: AssistantTurnResult, savedMemory: Bool) -> KandyBotView.Mood {
        let hasAlertCard = result.cards.contains {
            if case .unusualCharges = $0 { return true }
            if case .budgetStatus(let b) = $0, b.limit > 0 && b.spent > b.limit { return true }
            return false
        }
        if hasAlertCard { return .concerned }
        let lower = result.reply.lowercased()
        if lower.contains("didn't catch") || lower.contains("couldn't understand") || lower.contains("not sure what") || lower.contains("couldn't find") {
            return .confused
        }
        if savedMemory { return .happy }
        if lower.contains("over budget") { return .concerned }
        if lower.contains("goal reached") || lower.contains("under budget") || lower.contains("on track") {
            return .happy
        }
        return restingMood()
    }

    /// Runs a silent, ephemeral Memory Keeper session *after* the reply is already visible,
    /// distilling recent turns into durable factual bullets for future turns with zero user wait.
    private func scheduleBackgroundMemoryKeeper() {
        memoryTask?.cancel()
        guard canRunAI,
              messages.count >= AssistantMemoryKeeper.minimumMessages,
              let targetThreadID = activeThreadID else {
            return
        }
        let snapshotMessages = messages
        let existing = threadSummary
        memoryTask = Task { @MainActor in
            // Brief yield so UI animations and scroll-to-bottom finish smoothly first.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, activeThreadID == targetThreadID else { return }

            guard let distilled = await AssistantMemoryKeeper.distill(
                existingSummary: existing,
                messages: snapshotMessages
            ) else { return }

            guard !Task.isCancelled, activeThreadID == targetThreadID else { return }
            threadSummary = distilled
            persistThread()
        }
    }

    private func refreshGreetingQuip() {
        let snapshot = buildLiveSnapshot()
        let next = AssistantPersonality.nextGreeting(snapshot: snapshot, lastText: lastGreetingQuip.isEmpty ? nil : lastGreetingQuip)
        greetingQuip = next
        lastGreetingQuip = next.text
        if !canRunAI {
            mascotMood = .sleepy
        } else if next.isCelebration {
            pulseMascotMood(.happy, duration: 3.0)
        } else if snapshot.openReviewCount > 0 {
            pulseMascotMood(.concerned, duration: 3.0)
        } else {
            moodResetTask?.cancel()
            mascotMood = .quip
        }
    }

    private func restingMood() -> KandyBotView.Mood {
        if !canRunAI { return .sleepy }
        let hour = Calendar.current.component(.hour, from: Date())
        return (hour >= 22 || hour < 5) ? .sleepy : .idle
    }

    private func updateTypingMood(isTyping: Bool) {
        guard !isThinking, canRunAI else { return }
        if isTyping {
            moodResetTask?.cancel()
            mascotMood = .listening
        } else if mascotMood == .listening {
            mascotMood = restingMood()
        }
    }

    private func playTalkingThen(_ nextMood: KandyBotView.Mood) {
        moodResetTask?.cancel()
        mascotMood = .talking
        moodResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, !isThinking else { return }
            if nextMood == restingMood() {
                mascotMood = restingMood()
            } else {
                pulseMascotMood(nextMood, duration: 2.8)
            }
        }
    }

    private func startThinkingRotation() {
        thinkingRotationTask?.cancel()
        moodResetTask?.cancel()
        thinkingPhraseIndex = Int.random(in: 0..<AssistantPersonality.thinkingPhrases.count)
        mascotMood = .thinking
        thinkingRotationTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1800))
                guard !Task.isCancelled else { return }
                thinkingPhraseIndex = (thinkingPhraseIndex + 1) % AssistantPersonality.thinkingPhrases.count
            }
        }
    }

    private func stopThinkingRotation() {
        thinkingRotationTask?.cancel()
        thinkingRotationTask = nil
    }

    private func pulseMascotMood(_ mood: KandyBotView.Mood, duration: Double = 2.4) {
        moodResetTask?.cancel()
        mascotMood = mood
        moodResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled, !isThinking else { return }
            mascotMood = (isInputFocused || !inputText.isEmpty) ? .listening : restingMood()
        }
    }

    private func showMemoryToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) {
            memoryToast = text
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(.easeInOut(duration: 0.25)) {
                if memoryToast == text { memoryToast = nil }
            }
        }
    }

    private func handleSelectedScreenshot(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                messages.append(AssistantChatMessage(role: .assistant, text: "I couldn't load that image."))
                return
            }
            await scanImagesIntoChat([image], sourceLabel: "Scanned screenshot")
        } catch {
            messages.append(AssistantChatMessage(role: .assistant, text: "I couldn't read that image."))
        }
    }

    private func scanImagesIntoChat(_ images: [UIImage], sourceLabel: String) async {
        messages.append(AssistantChatMessage(role: .user, text: sourceLabel))
        persistThread()
        isThinking = true

        do {
            let text = try await ReceiptScannerEngine.recognizeText(from: images)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                isThinking = false
                pulseMascotMood(.confused, duration: 2.8)
                messages.append(AssistantChatMessage(role: .assistant, text: "No readable text found. Try a clearer photo or screenshot."))
                persistThread()
                return
            }

            let categories = (try? modelContext.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
            let aliases = (try? modelContext.fetch(FetchDescriptor<MerchantAlias>(sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)]))) ?? []
            let habits = aliases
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

            let amount = parsed.amount ?? .zero
            if amount > 0 {
                let draft = AssistantResultCard.DraftExpenseCardData(
                    id: UUID(),
                    merchant: parsed.merchant,
                    amount: amount,
                    currencyCode: parsed.currencyCode,
                    directionRaw: parsed.direction.rawValue,
                    categoryName: parsed.categoryName,
                    occurredAt: parsed.occurredAt,
                    note: sourceLabel,
                    isSaved: false,
                    isDismissed: false
                )
                let amtText = BudgetCalculations.compactCurrency(amount, code: parsed.currencyCode)
                messages.append(AssistantChatMessage(
                    role: .assistant,
                    text: "I read \(parsed.merchant) for \(amtText). Tap Save to add it to Transactions.",
                    cards: [.draftExpense(draft)]
                ))
                isThinking = false
                playTalkingThen(.happy)
                persistThread()
                return
            } else {
                messages.append(AssistantChatMessage(
                    role: .assistant,
                    text: "I read text from the image but couldn't spot a clear total. Try saying the amount directly (e.g., \"Spent $14.50 at \(parsed.merchant)\")."
                ))
                isThinking = false
                pulseMascotMood(.confused, duration: 2.8)
                persistThread()
                return
            }
        } catch {
            messages.append(AssistantChatMessage(role: .assistant, text: "Scanning failed: \(error.localizedDescription)"))
            isThinking = false
            pulseMascotMood(.confused, duration: 2.8)
            persistThread()
            return
        }
    }

    private func startNewChat() {
        memoryTask?.cancel()
        memoryTask = nil
        engine.releaseSession()
        activeThreadID = nil
        messages = []
        threadSummary = nil
        inputText = ""
    }

    private func persistThread() {
        guard !messages.isEmpty else { return }
        if let id = activeThreadID {
            let desc = FetchDescriptor<AssistantThread>(predicate: #Predicate { $0.id == id })
            if let existing = try? modelContext.fetch(desc).first {
                existing.messages = messages
                existing.compactSummary = threadSummary
                try? modelContext.save()
                return
            }
        }
        let titleSource = messages.first(where: { $0.role == .user })?.text ?? "Chat"
        let title = String(titleSource.prefix(40))
        let newThread = AssistantThread(title: title, messages: messages, compactSummary: threadSummary)
        activeThreadID = newThread.id
        modelContext.insert(newThread)
        try? modelContext.save()
    }

    private func saveDraftExpense(_ draft: AssistantResultCard.DraftExpenseCardData, inMessageID messageID: UUID) {
        let categories = (try? modelContext.fetch(FetchDescriptor<Category>())) ?? []
        let direction = TransactionDirection(rawValue: draft.directionRaw) ?? .purchase
        let matchedCategory = categories.first { $0.name.lowercased() == draft.categoryName.lowercased() }
            ?? categories.first { $0.name == "Other" }

        let tx = Transaction(
            amount: draft.amount,
            currencyCode: draft.currencyCode,
            direction: direction,
            occurredAt: draft.occurredAt,
            rawMerchant: draft.merchant,
            cleanMerchant: draft.merchant,
            verificationState: .userConfirmed,
            confidenceScore: 1.0,
            note: draft.note,
            hasVerifiedDate: true,
            category: matchedCategory
        )
        modelContext.insert(tx)
        mutateCard(draft.id, inMessageID: messageID) { card in
            if case .draftExpense(var d) = card {
                d.isSaved = true
                card = .draftExpense(d)
            }
        }
        try? modelContext.save()
        pulseMascotMood(.happy, duration: 2.2)
        WidgetSnapshotStore.buildAndSave(container: modelContext.container)
    }

    private func saveDraftMerchantRule(_ rule: AssistantResultCard.DraftMerchantRuleCardData, inMessageID messageID: UUID) {
        let categories = (try? modelContext.fetch(FetchDescriptor<Category>())) ?? []
        let aliases = (try? modelContext.fetch(FetchDescriptor<MerchantAlias>())) ?? []
        let cat = categories.first { $0.name.lowercased() == rule.categoryName.lowercased() }
            ?? categories.first { $0.name == "Other" }
        if let existing = aliases.first(where: { $0.normalizedPattern == rule.merchantPattern }) {
            existing.displayName = rule.displayName
            existing.defaultCategory = cat
            existing.createdByUser = true
            existing.isAISuggested = false
            existing.lastUsedAt = Date()
        } else {
            let alias = MerchantAlias(
                normalizedPattern: rule.merchantPattern,
                displayName: rule.displayName,
                defaultCategory: cat,
                createdByUser: true,
                isAISuggested: false
            )
            modelContext.insert(alias)
        }
        mutateCard(rule.id, inMessageID: messageID) { card in
            if case .draftMerchantRule(var d) = card {
                d.isSaved = true
                card = .draftMerchantRule(d)
            }
        }
        try? modelContext.save()
    }

    private func saveDraftContribution(_ contrib: AssistantResultCard.DraftSavingsContributionCardData, inMessageID messageID: UUID) {
        let targetID = contrib.goalID
        let desc = FetchDescriptor<SavingsGoal>(predicate: #Predicate { $0.id == targetID })
        guard let goal = try? modelContext.fetch(desc).first else { return }
        goal.currentAmount += contrib.amount
        goal.updatedAt = Date()
        let entry = SavingsContribution(amount: contrib.amount, note: "Added via Assistant", isAutoAllocation: false, goal: goal)
        modelContext.insert(entry)
        mutateCard(contrib.id, inMessageID: messageID) { card in
            if case .draftSavingsContribution(var d) = card {
                d.isSaved = true
                card = .draftSavingsContribution(d)
            }
        }
        try? modelContext.save()
        pulseMascotMood(.happy, duration: 2.4)
        WidgetSnapshotStore.buildAndSave(container: modelContext.container)
    }

    private func saveDraftBudgetUpdate(_ update: AssistantResultCard.DraftBudgetUpdateCardData, inMessageID messageID: UUID) {
        let rules = (try? modelContext.fetch(FetchDescriptor<BudgetRule>())) ?? []
        let categories = (try? modelContext.fetch(FetchDescriptor<Category>())) ?? []

        if update.categoryName == "Overall" {
            if let overall = rules.first(where: \.isOverallCap) {
                overall.monthlyLimit = update.newLimit
                overall.updatedAt = Date()
            } else {
                modelContext.insert(BudgetRule(monthlyLimit: update.newLimit, isOverallCap: true))
            }
            if update.newLimit > 0 {
                BudgetCalculations.reconcileOtherBudget(overallCap: update.newLimit, rules: rules)
            }
        } else if let cat = categories.first(where: { $0.name.lowercased() == update.categoryName.lowercased() }) {
            if let rule = rules.first(where: { !$0.isOverallCap && $0.category?.id == cat.id }) {
                rule.monthlyLimit = update.newLimit
                rule.updatedAt = Date()
            } else {
                modelContext.insert(BudgetRule(monthlyLimit: update.newLimit, category: cat))
            }
            if let overall = rules.first(where: \.isOverallCap), overall.monthlyLimit > 0 {
                BudgetCalculations.reconcileOtherBudget(overallCap: overall.monthlyLimit, rules: rules)
            }
        }
        mutateCard(update.id, inMessageID: messageID) { card in
            if case .draftBudgetUpdate(var d) = card {
                d.isSaved = true
                card = .draftBudgetUpdate(d)
            }
        }
        try? modelContext.save()
        WidgetSnapshotStore.buildAndSave(container: modelContext.container)
    }

    private func dismissAnyDraft(_ draftID: UUID, inMessageID messageID: UUID) {
        mutateCard(draftID, inMessageID: messageID) { card in
            switch card {
            case .draftExpense(var d): d.isDismissed = true; card = .draftExpense(d)
            case .draftMerchantRule(var d): d.isDismissed = true; card = .draftMerchantRule(d)
            case .draftSavingsContribution(var d): d.isDismissed = true; card = .draftSavingsContribution(d)
            case .draftBudgetUpdate(var d): d.isDismissed = true; card = .draftBudgetUpdate(d)
            default: break
            }
        }
        try? modelContext.save()
    }

    private func mutateCard(_ cardID: UUID, inMessageID messageID: UUID, transform: (inout AssistantResultCard) -> Void) {
        guard let msgIndex = messages.firstIndex(where: { $0.id == messageID }),
              let cardIndex = messages[msgIndex].cards.firstIndex(where: { $0.id == cardID }) else {
            return
        }
        transform(&messages[msgIndex].cards[cardIndex])
        persistThread()
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        guard let lastID = messages.last?.id else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo(lastID, anchor: .bottom)
        }
    }
}

#Preview("Light") {
    NavigationStack {
        AssistantView()
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    NavigationStack {
        AssistantView()
            .modelContainer(PreviewFixtures.populatedContainer())
    }
    .preferredColorScheme(.dark)
}
