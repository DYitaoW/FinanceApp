# 02 — System Architecture & Capture Channels

> **Platform:** iPhone, SwiftUI, SwiftData, App Intents, Foundation Models (**`iOS 27+` minimum**)

---

## 1. High-Level Architecture

Everything executes locally inside the app process (and its lightweight App Intents execution path). There is **no custom backend server**.

```mermaid
flowchart TD
    subgraph Sources["External Signals (User-Configured Once in Shortcuts)"]
        W["Apple Pay Tap<br/>(Shortcuts Transaction Trigger)"]
        N["Bank / Wallet Push Alert<br/>(Shortcuts Notification Trigger, iOS 27+)"]
        M["Bank SMS Alert<br/>(Shortcuts Message Trigger, iOS 26+)"]
        E["Bank Email Alert<br/>(Shortcuts Email Trigger, iOS 26+)"]
    end

    subgraph Intents["App Intents Layer (Single Entry Points)"]
        I1["LogWalletTransactionIntent"]
        I2["LogAlertTextIntent"]
    end

    subgraph Core["On-Device Capture Engine"]
        RAW["RawCaptureStore<br/>(Persist raw payload immediately)"]
        PF["Deterministic Pre-Filter<br/>(Fast keyword/regex gate)"]
        AI["Extraction Engine<br/>(Foundation Models @Generable + Regex Fallback)"]
        NORM["Merchant Normalizer<br/>(Prefix stripping + MerchantAlias lookup)"]
        DEDUP["Deduplication Engine<br/>(Score & auto-merge or flag)"]
        CONF["Confidence Router"]
    end

    subgraph Store["Local Persistence (SwiftData)"]
        DB[("Transactions, RawEvents,<br/>Accounts, Aliases, Categories")]
        CK["Optional Private CloudKit Sync<br/>(User's iCloud Only)"]
    end

    subgraph UI["SwiftUI App"]
        FEED["Ledger / Home"]
        REV["Needs Review Inbox"]
        HEALTH["Capture Health & Setup"]
    end

    W --> I1
    N --> I2
    M --> I2
    E --> I2
    I1 --> RAW
    I2 --> RAW

    RAW --> PF
    PF -- "Rejected (OTP/Promo)" --> DB
    PF -- "Structured (Wallet)" --> NORM
    PF -- "Candidate Text" --> AI --> NORM
    NORM --> DEDUP --> CONF
    CONF --> DB
    DB <-.-> CK
    DB --> FEED
    DB --> REV
    DB --> HEALTH
```

---

## 2. Capture Channels & Contracts

### 2.1 Apple Pay (`Transaction` Trigger) — iOS 26+
- **Input fields:** Amount (structured numeric/currency), Merchant name (raw string from payment network), Card / Pass name, Timestamp.
- **Pros:** Structured, instantaneous, zero LLM extraction needed for amount/date, covers all Wallet cards in **one** automation.
- **Cons:** Only captures Apple Pay tap-to-pay made on that device (misses physical swipes, manual online entry, ACH, recurring bills).
- **Pipeline shortcut:** Skips pre-filter and LLM amount extraction; runs through **Merchant Normalizer** + **Category Suggestion** + **Deduplication Engine**.

### 2.2 Push Alerts (`Notification` Trigger) — iOS 27+
- **Input fields:** Source App name/bundle ID, Title, Subtitle, Body (plain text), Date.
- **Pros:** **One** automation covers multiple selected bank apps (plus Apple Wallet itself, which captures physical swipes & online charges for issuers like Amex).
- **Cons:** Requires iOS 27+; banks vary in wording and sometimes omit card last-4 or currency; can include noisy non-transaction alerts (security alerts, promos, statements due).

### 2.3 SMS Alerts (`Message` Trigger) — iOS 26+
- **Input fields:** Sender, Message Body, Date.
- **Pros:** Works on iOS 26+ and older; SMS alerts are often concise and structured.
- **Cons:** Depends on whether the bank offers SMS alerts; Shortcuts sender filtering is typically one trigger per bank sender (or one catch-all trigger with fast in-app filtering).

### 2.4 Email Alerts (`Email` Trigger) — iOS 26+
- **Input fields:** Sender, Subject, Body text, Date.
- **Pros:** Often contains the richest receipt details (merchant, subtotal, tax, tip, card last-4, order number), works on iOS 26+, and **works even if push notifications are completely turned off**.
- **Cons:** Must arrive in **Apple Mail** (third-party clients like Gmail/Outlook don't expose Shortcuts' `Email` trigger, though users can add Gmail/Outlook to the iOS 27+ `Notification` trigger or auto-forward receipts to iCloud Mail). Fetch-only accounts may deliver on a delay instead of instantaneously. HTML/footer bloat requires stripping boilerplate before feeding text to the on-device LLM.

*(Note: **FinanceKit** is intentionally excluded to avoid entitlement dependencies and keep all capture channels unified under Shortcuts + optional future statement/receipt import.)*

---

## 3. App Intents Design

Keep Shortcuts wiring ultra-minimal so users never build complex logic blocks:

1. **`LogWalletTransactionIntent`**
   - Parameters: `amount: IntentCurrencyAmount` (Apple's native monetary type carrying exact `Decimal` + `currencyCode`), `merchant: String`, `cardName: String?`, `transactionDate: Date?`.
   - Exposed via `parameterSummary` and `SpendingAppShortcuts` (`AppShortcutsProvider`) for Wallet `Transaction` automations.
2. **`LogAlertTextIntent`**
   - Parameters: `body: String` (only required field — minimizes setup to 1 variable tap), `sourceType: AlertSourceAppEnum` (default `.notification`), `sourceAppOrSender: String?`, `titleText: String?`, `receivedAt: Date?`.
   - Reusable across Notification, Message, and Email automations.
3. **`TestCaptureIntent`**
   - Registered in `SpendingAppShortcuts` so users can confirm Shortcuts → App capture works end-to-end without waiting for a real purchase.
4. **Apple Shortcuts Automation Constraint (Verified on Device):**
   - iOS **does not** provide any API or URL scheme to programmatically create, pre-fill, or silently enable a **Personal Automation**, and Shortcuts' AI "Describe a Shortcut" builder directs third-party App Intents back to the manual editor.
   - **Verified on-device iOS 27 setup flow:**
     - **Notification:** `Edit (top right) → Automation → Notification → pick bank apps → search Log Spending Alert → Body → Select Variable → Notification → turn off Show When Run`.
     - **Wallet:** `Edit (top right) → Automation → Wallet → search Log Wallet Transaction → 0 → Select Variable → Transaction → turn off Show When Run`.
   - **Email/SMS triggers dropped (verified on device):** Both `Email` and `Message` triggers strictly require a sender filter in iOS 27, which fails with rotating bank short codes and alert addresses. Users who want email/SMS alerts can instead select Mail/Gmail/Outlook/Messages inside the single `Notification` trigger (or use Phase 4 CSV/PDF import).

### Execution & Reliability Design
- **Write-ahead persistence:** Inside the Intent's `perform()`, **immediately save** the `RawCaptureEvent` to SwiftData with `status = .pending` before doing heavier work. That way, even if iOS terminates a background execution or the device is locked/memory-pressured, the event is never lost.
- **Serialized ingestion (`IngestionCoordinator` actor):** Rapid-fire notification bursts (e.g., busy Gmail inbox delivering 10 emails in 5 seconds) must process **serially** through a dedicated Swift `actor` to prevent SwiftData write races and duplicate inserts during deduplication.
- **Redacted preview detection:** If a bank app has *"Show Previews: When Unlocked"* or Face ID App Lock enabled and sends redacted placeholder text (e.g., `"You have a new notification"`), flag it distinctly in `CaptureHealth` with a gentle user tip rather than silently ignoring it as OTP/promo spam.
- **Deferral under pressure:** If `SystemLanguageModel.default` is temporarily busy or unavailable during a background trigger, leave the event in `.pending` and process it automatically the next time the app comes to the foreground (or via `BGProcessingTask`).
- **Fast path for Wallet:** Structured Wallet taps bypass LLM inference for amount/date and only run lightweight alias lookup + dedup inline.
- **Idempotency key:** Hash `(sourceType, sender, normalizedBody, minuteBucket)` so if Shortcuts accidentally double-fires an identical payload, it's dropped before creating duplicate rows.

---

## 4. Runtime Capability Check

```swift
// Conceptual capability check (Notification trigger is guaranteed on iOS 27+)
struct CaptureCapabilities {
    static var supportsOnDeviceFoundationModel: Bool {
        // Check SystemLanguageModel.default.availability
    }
}
```

- Every user on **iOS 27+** gets the full Wallet `Transaction` + `Notification` + `Email` + `Message` trigger lineup—no OS version branching needed.
- Deep link buttons open `shortcuts://create-automation` (with fallback to `shortcuts://automations` or plain instructions if a URL scheme fails to open).

---

## 5. Module / Folder Structure (Suggested Xcode Project Layout)

```text
Tally/
├── App/
│   ├── TallyApp.swift
│   └── AppRouter.swift
├── Intents/
│   ├── LogWalletTransactionIntent.swift
│   ├── LogAlertTextIntent.swift
│   └── CaptureIntentError.swift
├── CaptureEngine/
│   ├── PreFilter.swift
│   ├── ExtractionService.swift          # Foundation Models + local regex fallback
│   ├── IngestionCoordinator.swift       # Serial actor preventing dedup race conditions
│   ├── MerchantNormalizer.swift
│   ├── DeduplicationEngine.swift
│   ├── ConfidenceRouter.swift
│   └── PendingQueueProcessor.swift
├── Models/
│   ├── Transaction.swift
│   ├── RawCaptureEvent.swift
│   ├── CardAccount.swift
│   ├── MerchantAlias.swift
│   ├── Category.swift
│   └── ReviewItem.swift
├── Features/
│   ├── Ledger/
│   ├── Review/
│   ├── TransactionDetail/
│   ├── SetupAndHealth/
│   └── Insights/                        # Phase 2+
├── DesignSystem/
│   └── Theme/                           # Selected visual direction tokens
└── Tests/
    ├── Corpus/                          # Labeled anonymized notifications/SMS/emails
    ├── PreFilterTests.swift
    ├── ExtractionBenchmarkTests.swift
    └── DeduplicationTests.swift
```

---

## 6. Capture Health & Diagnostics (Built for Trust)

Because passive automation can silently break (e.g., user updates a bank app's notification settings or turns off an automation), Tally includes a first-class **Capture Health** screen:
- Shows each configured channel (`Wallet`, `Notifications`, `SMS`, `Email`) with **last seen timestamp** and **count of captures in last 30 days**.
- Shows **"Filtered Out" log** (OTP codes, promos, login alerts) so users can inspect and tap **"Actually, this is a purchase"** to rescue any false negative and tune future behavior.
- Provides a **"Re-process pending"** button and an **"Export diagnostic sample"** (anonymized, user-initiated share sheet) if they ever want to debug a weird bank wording format.
