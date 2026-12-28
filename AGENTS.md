# AGENTS.md — Kandy

Instructions for coding agents working in this repository. Keep this file concise and up to date as features land.

---

## 1. App Overview

- **App Name:** **Kandy** (Home Screen: `INFOPLIST_KEY_CFBundleDisplayName = Kandy`; App Store Connect listing name: **`Kandy - Private Money Tracking`** — 30 chars exact; internal Xcode folder/target remains `FinanceApp` for continuity).
- **Platform:** iPhone only, **iOS 27.0+** minimum, Portrait only.
- **Language & Stack:** **Swift 6** (`SWIFT_APPROACHABLE_CONCURRENCY = YES`, default `MainActor` isolation), SwiftUI, SwiftData, App Intents, on-device Apple Intelligence (`FoundationModels`).
- **Core Promise:** Privacy-first automatic spending tracker — **zero bank logins, zero OAuth, zero developer servers, 100% on-device processing & storage**.
- **Visual Direction (Locked):** **Warm Editorial Finance (Direction B)** — Alabaster Light (`#F7F4EE`) & Espresso Warm Dark (`#161715`), Sage (`#4F6F5E` / `#84AA93`), Terracotta (`#C06C52` / `#D9886C`), New York Serif totals + SF Pro tabular rows + SF Mono raw alert insets. Use tokens in `FinanceApp/DesignSystem/Theme/AppTheme.swift`.

### Locked Architecture Decisions
- **Capture channels:** Shortcuts **`Notification`** trigger (primary — covers bank apps, Wallet, and optionally Mail/Messages/Gmail/Outlook) + Wallet `Transaction` trigger. Standalone `Email` / `Message` triggers dropped after device testing confirmed iOS requires a sender filter.
- **Fallback parser:** **Local regex fallback** when Apple Intelligence is off or unsupported (never call cloud LLMs).
- **Sync:** Local-first SwiftData store with **optional private iCloud (CloudKit) sync**.
- **FinanceKit:** **Explicitly excluded** — do not add FinanceKit.
- **Phase 1 priority:** **Capture, extraction, merchant cleanup, and deduplication accuracy first**, before dashboards, budgets, or charts.

---

## 2. Repository & Docs Map

The Xcode project uses `PBXFileSystemSynchronizedRootGroup`, so files added under `FinanceApp/` are picked up automatically by Xcode.

- `FinanceApp/App/` — app metadata (`AppEnvironment.swift`) and routing.
- `FinanceApp/DesignSystem/Theme/AppTheme.swift` — Light & Warm Dark color/font/layout tokens (neutral `App*` naming).
- `FinanceApp/Models/` — SwiftData `@Model` entities.
- `FinanceApp/CaptureEngine/` — `PreFilter`, `ExtractionService`, `MerchantNormalizer`, `DeduplicationEngine`, `ConfidenceRouter`, `IngestionCoordinator`, `PendingQueueProcessor`.
- `FinanceApp/Intents/` — `LogWalletTransactionIntent`, `LogAlertTextIntent`, `TestCaptureIntent`.
- `FinanceApp/Features/` — `Ledger/`, `Review/`, `Budget/`, `Insights/`, `Settings/`, `TransactionDetail/`, `SetupAndHealth/` (reusable capture source/setup components).
- `Tests/Corpus/` — anonymized JSON benchmark fixtures for accuracy testing.
- `docs/` — **source of truth** specs, page guides (`docs/pages/`), & visual references:
  - `01-product-spec.md` — product scope, roadmap, accuracy targets
  - `02-architecture-and-capture.md` — architecture diagram, capture channels, App Intents
  - `03-ai-pipeline-and-dedup.md` — pre-filter, `@Generable` schema, regex fallback, merchant cleanup, dedup scoring
  - `04-data-model.md` — SwiftData ER diagram & lifecycle state machine
  - `05-implementation-plan.md` — phased milestones & risks
  - `06-design-system.md` — Direction B tokens, typography & component specs
  - `07-testing-plan.md` — corpus format, automated test suites, physical-device checklist
  - `*.jpg` — UI mockup boards & color schema reference

---

## 3. Coding & UI Guardrails

- **Simple, scalable, readable code:** Prefer small, straightforward types and plain Swift over clever abstractions. Optimize for clarity so any developer can jump in and understand a file in under a minute.
- **One feature / page / tab / component per file:** Every new feature, screen/page, tab, or reusable card/row component belongs in its own focused file inside the appropriate folder (e.g., `Features/<Feature>/`, `DesignSystem/Components/`). Do not bundle multiple screens or large helper structs into one file.
- **Minimal UI wording:** Keep interface copy short, direct, and scannable. Avoid extra sentences, paragraphs, or verbose helper descriptions when a clear label, badge, or button already communicates the meaning.
- **Always include `#Preview`:** Every SwiftUI view/page/component file must include working `#Preview` blocks (Light and/or Warm Dark using `PreviewFixtures` in `#if DEBUG`) so any page can be inspected immediately in Xcode Canvas.
- **Exact currency math:** Always store and calculate money with **`Decimal`**, never raw binary `Double`. Convert LLM `Double?` outputs against verbatim raw text tokens (supporting US `1,234.56` and EU `1.234,56` formats).
- **CloudKit-safe SwiftData models:** Never use `@Attribute(.unique)`. Make properties optional or provide defaults, and declare explicit inverse relationships. Enforce `idempotencyKey` uniqueness in code.
- **No silent data loss:** Persist `RawCaptureEvent` first (write-ahead) before LLM parsing. Since automations are already scoped to Wallet or user-selected apps, **every non-empty incoming notification reaches at least Needs Review** (pre-filter flags like `no_financial_signal`, `otp_code`, `promo`, `redactedPreview`, and `nonTransaction` route to Review with their reason instead of being silently dropped).
- **Concurrency:** Serialize ingestion & deduplication through the `IngestionCoordinator` Swift `actor` to prevent race conditions during rapid-fire alert bursts.
- **Neutral naming:** Use `App*` / generic identifiers until a final app name is chosen.
- **Privacy:** Zero external financial/user data leaves the device, zero analytics SDKs, zero remote AI endpoints. The only optional outbound request is fetching anonymous public daily FX rate tables from **Frankfurter** (`api.frankfurter.dev/v1/{date}?from=<base>` with no transaction amounts or user IDs), gated by the `Auto-convert` toggle. Always use `SystemLanguageModel.default` on-device.

---

## 4. Testing Policy (Important)

- **Do NOT run heavy manual testing in Xcode or the Simulator.** Leave interactive UI walkthroughs, live Simulator exploration, physical-device Shortcuts triggers, Apple Pay taps, bank push alerts, lock-screen preview checks, Focus Mode tests, and dogfooding **to the user**.
- Keep agent-side verification lightweight: quick syntax/build verification (`xcodebuild build`) and automated unit tests when relevant. *(Note: macOS sandboxes may block `swift-plugin-server` for `#Preview` macros; run unsandboxed only if needed for a clean compile check.)*
- After implementing a feature, always include a **short, concrete manual test checklist** telling the user what to test in Xcode / on their iPhone.

---

## 5. Living Documentation & Maintenance Workflow

1. **Before coding a feature:** Read the relevant `docs/01`–`07` file(s) so implementation matches agreed specs, schemas, and visual tokens.
2. **While building:** Update the corresponding `docs/*.md` file whenever you change architecture, model fields, pipeline thresholds, fallback behavior, or UI components. Keep docs and code aligned — never leave stale specs behind.
3. **When finishing a feature/milestone:** Update the **Current Status** section below in `AGENTS.md` (move items to Done, note any new files/decisions, and list the immediate next step).

---

## 6. Current Status

### Done
- [x] Product spec, architecture, AI/dedup pipeline, SwiftData data model, implementation plan, design system, and testing plan (`docs/01`–`07`).
- [x] Visual Direction B (Warm Editorial Finance) locked with Light & Warm Dark reference boards and `AppTheme.swift`.
- [x] Xcode project configured for **iOS 27.0+**, **iPhone only**, **Portrait**, **Swift 6**, placeholder `CFBundleDisplayName = FinanceApp`, `ITSAppUsesNonExemptEncryption = NO`, and `NSFaceIDUsageDescription`.
- [x] **Core SwiftData Models (`Models/`):** CloudKit-safe `Transaction`, `RawCaptureEvent`, `CardAccount`, `MerchantAlias`, `Category` (with default seeds), `ReviewItem`, and `DomainEnums`.
- [x] **Deterministic Capture, Cleanup, Dedup & Storage Engine (`CaptureEngine/` + `App/PersistenceController.swift`):** `CaptureTypes` (`TransactionExtracting` protocol), `BoilerplateStripper`, `DecimalParser` (exact US/EU `Decimal`), `PreFilter` (OTP/promo/login/redacted previews), `RegexExtractor` (`regex-v1.0` + Wallet fast path), `MerchantNormalizer`, `DeduplicationEngine` (weighted scoring + tip/hold edge cases), and `IngestionCoordinator` (`@ModelActor` serial actor with idempotency, write-ahead save, review resolution, merge/undo, alias saving, rescue, and 30-day pruning).
- [x] **App Intents (`Intents/`):** `LogWalletTransactionIntent` (`IntentCurrencyAmount`, 2 required fields: `Amount` & `Merchant`), `LogAlertTextIntent` (**1 required field:** `Body`; `Source`, `App`, `Title`, `Date` optional), `TestCaptureIntent`, and `SpendingAppShortcuts` (`AppShortcutsProvider`).
- [x] **Real-Device Milestone:** Live **Wells Fargo push notification** captured, parsed, and logged end-to-end on iPhone via iOS 27 `Notification` Automation → `Log Spending Alert`!
- [x] **Simplified Triggers & Guide (`ShortcutsSetupCard.swift`, `SettingsView.swift`, `LogWalletTransactionIntent.swift`):** Dropped standalone Email/SMS triggers (iOS requires sender filter); narrowed setup to **`Alerts`** + **`Apple Pay`** with verified iOS 27 steps, and made Wallet `merchant` optional (`Log \(amount)`).
- [x] **Expanded Mock Notification Presets (`MockAlertPreset.swift` + `MockNotificationCard.swift`):** 23 grouped presets (`Purchase`, `AI Test`, `Currency`, `Type`, `Ignore`) covering major banks, `Steam`, `Costco Gas` vs `Costco`, `Uber Eats`, unknown local stores, `EUR`/`GBP`/`JPY`/`CAD`, refunds, pending, declined, card payments, transfers, OTP, promo, and hidden previews, plus a **`Random`** shuffle button.
- [x] **Budget Page Hybrid Design & Upgrades (`Models/BudgetRule.swift`, `Models/SavingsGoal.swift`, `Models/SavingsContribution.swift`, `Models/RecurringExpense.swift`, `Features/Budget/`):** Built uncluttered hybrid: main `BudgetView` shows the **Bills Reserve segmented hero** (flat Spent↔Bills seam inside a single rounded capsule; unified **`Bills & Utilities`** reserve with zero double-counting; tapping pushes `CategoryBudgetsView` submenu which hides the global tab bar, pairs Concept C's `···` menu + `Sort`/`Edit` header controls with a **`62pt` native Liquid Glass bottom dock** aligned with Apple's tab bar), **`SAVINGS GOALS`** cards, and **`RECURRING`** bills section, plus compact single-purpose sheets (`AddExpenseSheet`, `NewCategorySheet`, `IconPickerSheet`, `AddGoalSheet`, `BudgetSettingsSheet`, `SurplusSplitSheet`, `EditCategoryBudgetSheet`, `AddContributionSheet`, `SavingsGoalDetailSheet`, `RecurringExpenseRow`) and reusable full-row `AppToggleRow`. Month-end leftover overall budget surplus can auto-transfer into one or multiple unreached `SavingsGoal`s by percentage split (`SavingsGoal.surplusSharePercent`, `IngestionCoordinator.applyMonthEndSurplusIfNeeded`). Hero legend uses `Budget` (instead of `Cap`). Budgets stay strictly **month-by-month** (`◀ Month ▶`). A top-right `slider.horizontal.3` button opens `BudgetSettingsSheet`, where a **`Pacing marker`** toggle and **`PacingMode`** picker switch between **`Linear Daily`**, **`Payday`** (`Weekly` / `Every 2 Weeks` / `1st & 15th` / `Monthly` + optional **`Payday budget`** with hero countdown & `Monthly: $X of $Y` subtext), **`Historical Avg`**, **`Last Month`**, **`Bills First`**, and **`Weekend Weighted`**. Grayed-out untracked past months support retroactive **`Start`** unlock. Removed **`Subscriptions`** category (remapped merchants with automatic migration). Fixed `AsyncRenderer` Swift 6 crash by marking `AppColor` / `Color.dynamic` / `UIColor.init(hex:)` `nonisolated`.
- [x] **Transactions Search & Filter Menu, Review Editing & Merchant Auto-Learn:** Replaced chip strip with compact `TransactionFilterBar` (search bar + **`Filter`** capsule menu matching Categories' `Sort` button) and `Today: $X` spent readout on `LedgerView` / `MonthLedgerView`. Added shared **`MonthlyHistoryBuilder`** (`CaptureEngine/MonthlyHistoryBuilder.swift`) so `LedgerHistoryView`, `BudgetHistoryView`, and future Insights all compute identical year-grouped totals and counts from the single SwiftData `Transaction` table (zero duplicated storage). `ReviewItemCard` now allows editing **name, amount, type, and category** before approving, shows **`XX% Confidence`** without mentioning AI, and auto-learns a `MerchantAlias` rule after **2 manual approvals** (or on edit). `BudgetRule.showPacingTick` lets users hide/show pacing ticks per category inside `EditCategoryBudgetSheet`.
- [x] **Settings Redesign, Face ID Lock, Merchant Rules & Local Backup/Restore:** Rebuilt `SettingsView` into clean grouped Warm Editorial cards with **`PRIVACY` Face ID / Passcode App Lock** (`AppLockManager` + `AppLockOverlayView` + switcher blur in `MyApp.swift`) and focused submenus: `CaptureSetupView` (live counts + Shortcuts guide), `MerchantRulesView` (search, add, remove rules), `DataBackupView` + `DataBackupService` (local JSON backup/restore + CSV transaction export via `.fileExporter`/`.fileImporter`, **no iCloud yet**), and `DeveloperToolsView` (mock alerts, test capture, filtered log, AI diagnostics). Added optional **`Monthly surplus goal`** in `SurplusSplitSheet` / `BudgetSettingsSheet` / `SavingsGoalsView`.
- [x] **Curated Merchant Catalog & Word-Boundary Categorizer (`MerchantCatalog.json` + `MerchantCategorizer.swift`):** Fixed false substring bug (`"tea"` matching `"Steam"` / `"Steakhouse"`) with diacritic-folded word-boundary matching, longest-pattern-first priority (`uber eats` > `uber`, `costco gas` > `costco`), and 294 major US & international merchant aliases mapping raw descriptors to canonical names + categories. User `MerchantAlias` rules still take highest priority.
- [x] **Layer 4 On-Device AI Categorizer (`FoundationModelCategorizer.swift`) & Confidence Double-Check (`FoundationModelConfidenceChecker.swift`):** Uses Apple Intelligence (`FoundationModels` + `@Generable`) to categorize merchants **only** when user aliases, `MerchantCatalog`, and keyword rules all return `"Other"` (caches as `MerchantAlias(isAISuggested: true)`, flags with orange `sparkles` icon & Review item). Also runs an optional on-device extraction confidence double-check on non-Wallet alerts, comparing the rule score vs. AI score and keeping the **lower** of the two (`finalConfidence < 0.80` routes to Review). *(Temporary `AIDiagnosticCard.swift` + `AIDiagnosticLog` added in Settings for verifying live AI runs — remove once confirmed.)*
- [x] **Minimal Phase 1 Inspection UI (`Features/`):** Direction B 3-tab harness — `LedgerView` (exact monthly aggregation by currency + daily grouping), `TransactionDetailView` (merged audit trail, alias rule saving, Undo Merge), `ReviewInboxView` (Approve / Not a Purchase / Merge Into One / Keep Both), and `SourcesHealthView` (source status, Shortcuts deep link, local Test Capture Simulator, 30-day Filtered Out log with `Not spam?` rescue).
- [x] **Starter Test Corpus (`Tests/Corpus/`):** `single_alerts.json`, `wallet_payloads.json`, `negatives.json`, `dedup_pairs.json`.
- [x] **Modular UI & Preview Cleanup:** Split views into single-purpose files (`CurrencyFormatting`, `PreviewFixtures`, `LedgerRowView`, `ReviewItemCard`, `SourceStatusRow`, `TestCaptureSimulatorCard`, `FilteredOutLogView`), tightened UI copy across all screens, and added Light/Warm Dark `#Preview` blocks to every SwiftUI file.
- [x] **4-Tab Shell, Standardized Headers & Budget Reconciliation:** Shared `TabHeaderView` + `42×42pt` `TabHeaderIcon` (`DesignSystem/Components/TabHeaderView.swift`) enforces identical header font, size, height, alignment, and button sizes across **`Home` · `Insights` · `Transactions` · `Settings`** (including circular History button on `Transactions`). `BudgetCalculations.reconcileOtherBudget` allocates leftover unallocated budget to **`Other`** automatically and flags overages in `BudgetSettingsSheet`, `EditCategoryBudgetSheet`, and `CategoryBudgetsView` with a 1-tap **`Set Budget to $X`** fix.
- [x] **Frankfurter Historical FX Conversion:** Added `ExchangeRateService` (daily/historical rate tables from `api.frankfurter.dev`, cached locally, zero transaction data sent), permanent snapshot fields on `Transaction` (`hasVerifiedDate`, `convertedAmount`, `convertedCurrencyCode`, `exchangeRateUsed`, `exchangeRateDate`, `usedCurrentDayRateFallback`), automatic fallback to `latest` when date is unverified/unavailable, `CurrencySettingsCard` (`Home currency` + `Auto-convert` toggle), single-currency totals in `LedgerView`, and original/rate display in `LedgerRowView` & `TransactionDetailView`.
- [x] Verified clean `xcodebuild` Simulator build (**Swift 6 / iOS 27.0 / zero errors**).

### Pending Manual Setup (User in Xcode)
- [ ] Replace placeholder Bundle ID in Signing & Capabilities (when ready).
- [ ] Add **App Groups**, optional **iCloud → CloudKit**, and **Background Modes → Background processing** capabilities.
- [ ] Add a `FinanceAppTests` Unit Testing Bundle target to run unit tests against `Tests/Corpus/`.

### Next Up
- [ ] User manual testing of capture simulator, dedup/merge, undo merge, alias rules, and live Shortcuts triggers on physical iPhone.
- [ ] Expand `Tests/Corpus/` toward 120–150 real anonymized bank alerts & wire automated `FinanceAppTests` suite once target exists.
- [ ] Register `BGProcessingTask` for background pending-queue retries & add CSV/JSON data export.
- [ ] Layer Apple Intelligence `FoundationModels` extractor (`TransactionExtracting` conformance) once deterministic capture/aggregation is rock-solid.
- [ ] Later phases: Charts/Trends, Budgets, Recurring Payments, Receipt/PDF Import.
