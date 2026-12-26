# 05 — Implementation Plan & Build Phases

> **Guiding Principle:** Prove **capture, extraction, and deduplication accuracy** against a real test corpus *first*—before polishing dashboards, charts, or extras.

---

## Phase 0 — Decisions & Design Lock *(Current Step)*
- [x] Pick visual direction (**B: Warm Editorial Finance**).
- [x] Confirm architecture decisions (**local regex fallback** + **optional private iCloud/CloudKit sync** + **no FinanceKit**).
- [ ] Confirm final app name (**TBD** — use a neutral placeholder Xcode target/bundle ID until decided).
- [x] Create Xcode project (`iPhone`, **`iOS 27.0` minimum deployment target**, `Swift 6`, `SwiftUI`, `SwiftData`, `App Intents`, `FoundationModels`).
- [ ] Set neutral Bundle ID + add App Group & optional CloudKit capability in Xcode Signing & Capabilities, and add a `FinanceAppTests` unit test target.

---

## Phase 1 — Core Capture & Accuracy Engine *(Foundation First)*

### Milestone 1.1: Benchmark Corpus & Test Harness *(Before UI!)*
- Build an anonymized JSON test corpus (`Tests/Corpus/`) with **100–150 realistic samples** covering:
  - Apple Pay `Transaction` payloads (retail, coffee, transit, foreign currency).
  - Push notifications from major issuers (Chase, Amex, Capital One, Citi, BofA, Wells Fargo, Apple Wallet alerts).
  - SMS & Email alerts (including messy HTML footers, multi-line receipts).
  - Tricky **negatives**: 2FA/OTP codes, sign-in alerts, credit card payment reminders, balance summaries, cashback promos, declined charges.
  - **Duplicate pairs**: Wallet tap + Chase push 15s later; Pending $50.00 restaurant pre-auth + Posted $60.00 with tip 2 days later; two genuine back-to-back $4.50 taps on the same card.
- Write unit/benchmark tests measuring: amount exactness, direction accuracy, non-transaction rejection precision, false negative rate, and dedup merge precision.

### Milestone 1.2: Data Models & Write-Ahead Persistence
- Implement `Transaction`, `RawCaptureEvent`, `CardAccount`, `MerchantAlias`, `Category`, `ReviewItem` in SwiftData (CloudKit-safe schema rules).
- Seed default categories and common processor-prefix cleanup rules.

### Milestone 1.3: Capture Pipeline
- `PreFilter.swift` *(Implemented)* — fast regex/keyword gate, tuned for high recall, plus redacted preview detection.
- `BoilerplateStripper.swift` & `DecimalParser.swift` *(Implemented)* — HTML/footer stripping & exact US/EU `Decimal` extraction.
- `ExtractionService.swift` — `TransactionExtracting` protocol + `RegexExtractor` *(Implemented)*; `FoundationModels` `LanguageModelSession` + `@Generable` layer deferred until deterministic collection/storage is verified.
- `IngestionCoordinator.swift` *(Implemented)* — `@ModelActor` serial Swift `actor` guarding SwiftData writes, idempotency, write-ahead save, and dedup.
- `MerchantNormalizer.swift` *(Implemented)* — prefix/noise stripping, smart casing, acronym preservation, token similarity.
- `DeduplicationEngine.swift` *(Implemented)* — weighted scoring 0–100 + restaurant tip delta & gas/hotel hold special cases.
- `PendingQueueProcessor` — foreground/launch reprocessing & 30-day filtered-out pruning wired inside `IngestionCoordinator` + `MyApp.swift`. *(Background `BGProcessingTask` registration pending.)*

### Milestone 1.4: App Intents & OS Tiering
- `LogWalletTransactionIntent` (Wallet `Transaction` trigger).
- `LogAlertTextIntent` (Notification, SMS, and Email triggers).
- `TestCaptureIntent` for onboarding verification.
- Verify real-device behavior on **iOS 27** (background execution limits, locked-screen behavior, `Run Immediately` latency).

**Exit Criteria for Phase 1:** Hit **≥ 99%** amount/currency accuracy, **≥ 97%** direction accuracy, **≥ 98%** duplicate merge precision, **≤ 1%** missed real purchases across the test corpus (see `07-testing-plan.md`) *plus* 1–2 weeks of real-world dogfooding on personal cards.

---

## Phase 2 — Accuracy-Focused App UI & Guided Onboarding

- **Design System:** Implement tokens for the chosen visual direction (colors, typography, glass/card surfaces, badges, Dynamic Type).
- **Onboarding & Trigger Setup:**
  - Guided setup cards (**Wallet `Transaction`** + **`Notification`** primary, optional **Email / SMS** fallbacks).
  - Animated/looping tap walkthroughs + `shortcuts://create-automation` deep links.
  - Live "Waiting for test or first capture…" handshake.
- **Ledger (Home):** Monthly spending total, daily grouped list, source badges (`Wallet`, `Alert`, `SMS`, `Email`, `Merged`), verification states, search/filter.
- **Needs Review Inbox:** Side-by-side raw alert text + structured card (`Confirm`, `Edit` with alias save, `Not a purchase`), plus **Possible Duplicate** comparison (`Merge` / `Keep Both`).
- **Transaction Detail:** Full audit trail showing every linked `RawCaptureEvent`, edit form, card linker, and undo for merged items.
- **Capture Health & Filtered Out Log:** Source statuses, last capture timestamp, rescue button for false negatives, and pending-queue retry.

**Exit Criteria for Phase 2:** Onboarding takes < 2 minutes for a first-time tester; Needs Review feels quick (< 5 seconds per item); daily passive tracking runs reliably for 30 days with zero lost captures.

---

## Phase 3 — Budgeting, Categories & Insights *(Built on Clean Data)*
- Editable categories, custom colors/icons, and rule manager (`MerchantAlias` editor).
- Monthly overall budget & per-category spending caps (`BudgetRule`).
- Charts (Swift Charts): monthly spending bar/line trends, category donut/breakdown, week-over-week pacing.
- Card/account breakdown view (merging Wallet pass names with card last-4s).

---

## Phase 4 — Recurring Payments & Advanced Imports
- **Recurring Detection:** Identify repeated merchant + cadence (weekly/monthly/annual) → upcoming bills calendar + price-hike alerts.
- **Receipt Photo Scanning:** Camera / Share Sheet → Vision OCR → same `ExtractionService` pipeline + reconciliation against existing captures.
- **CSV / PDF Statement Import:** Bulk import via Share Sheet/Files to backfill missed physical swipes and cross-check ledger accuracy.
- **Home Screen / Lock Screen Widgets:** Remaining monthly budget, recent captures, Needs Review count badge.

---

## Key Risks & Mitigations

| Risk | Impact | Mitigation |
| :--- | :--- | :--- |
| **Background App Intent killed by iOS under memory pressure** | Lost purchase | Write-ahead save of `RawCaptureEvent` first; finish LLM extraction in foreground or `BGProcessingTask` if interrupted |
| **On-device LLM hallucinates or grabs account balance instead of purchase amount** | Wrong totals | Cross-check extracted amount verbatim against raw text regex; route mismatches to Needs Review |
| **Shortcuts double-fires or Wallet + Bank alert overlap** | Double-counted spending | Idempotency key on raw events + weighted deduplication engine + conservative auto-merge threshold |
| **Two genuine identical purchases back-to-back** (e.g., two $5 coffees) | Missing purchase | Penalize same-source identical alerts ≤ 2 min apart; different known card last-4s strongly block merge |
| **User updates bank app / silences alerts and capture quietly stops** | Silent gap in ledger | Capture Health dashboard shows last-seen timestamp per source + optional gentle nudge if a source goes unusually quiet |
| **Onboarding drop-off during Shortcuts setup** | Users never activate | Single App Intent action, `shortcuts://create-automation` deep link, looping visual guide, and start with 1-minute Wallet setup first |
| **Users on older hardware or Apple Intelligence turned off** | Core parser unavailable | Locked **local regex fallback** handles common bank formats on-device; uncertain matches route to Needs Review |
| **Rapid-fire notification burst (e.g., busy Gmail)** | Race condition / duplicate rows | Serialize ingestion & deduplication through `IngestionCoordinator` actor |
| **Redacted previews / Face ID–locked bank app** | Alert text stripped while locked | Detect generic placeholder strings and surface a setup warning in Capture Health |
