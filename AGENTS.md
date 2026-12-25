# AGENTS.md — FinanceApp (Name TBD)

Instructions for coding agents working in this repository. Keep this file concise and up to date as features land.

---

## 1. App Overview

- **Working Folder / Target:** `FinanceApp` (**do not commit to a final app name, domain, or branding yet**; "Tally" in early mockups is only a placeholder).
- **Platform:** iPhone only, **iOS 27.0+** minimum, Portrait only.
- **Language & Stack:** **Swift 6** (`SWIFT_APPROACHABLE_CONCURRENCY = YES`, default `MainActor` isolation), SwiftUI, SwiftData, App Intents, on-device Apple Intelligence (`FoundationModels`).
- **Core Promise:** Privacy-first automatic spending tracker — **zero bank logins, zero OAuth, zero developer servers, 100% on-device processing & storage**.
- **Visual Direction (Locked):** **Warm Editorial Finance (Direction B)** — Alabaster Light (`#F7F4EE`) & Espresso Warm Dark (`#161715`), Sage (`#4F6F5E` / `#84AA93`), Terracotta (`#C06C52` / `#D9886C`), New York Serif totals + SF Pro tabular rows + SF Mono raw alert insets. Use tokens in `FinanceApp/DesignSystem/Theme/AppTheme.swift`.

### Locked Architecture Decisions
- **Capture channels:** Shortcuts Wallet `Transaction` trigger + `Notification` trigger (primary) + `Email` / `Message` triggers (optional fallbacks).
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
- `FinanceApp/Features/` — `Ledger/`, `Review/`, `TransactionDetail/`, `SetupAndHealth/`, `Insights/`.
- `Tests/Corpus/` — anonymized JSON benchmark fixtures for accuracy testing.
- `docs/` — **source of truth** specs & visual references:
  - `01-product-spec.md` — product scope, roadmap, accuracy targets
  - `02-architecture-and-capture.md` — architecture diagram, capture channels, App Intents
  - `03-ai-pipeline-and-dedup.md` — pre-filter, `@Generable` schema, regex fallback, merchant cleanup, dedup scoring
  - `04-data-model.md` — SwiftData ER diagram & lifecycle state machine
  - `05-implementation-plan.md` — phased milestones & risks
  - `06-design-system.md` — Direction B tokens, typography & component specs
  - `07-testing-plan.md` — corpus format, automated test suites, physical-device checklist
  - `*.jpg` — UI mockup boards & color schema reference

---

## 3. Coding Guardrails

- **Exact currency math:** Always store and calculate money with **`Decimal`**, never raw binary `Double`. Convert LLM `Double?` outputs against verbatim raw text tokens (supporting US `1,234.56` and EU `1.234,56` formats).
- **CloudKit-safe SwiftData models:** Never use `@Attribute(.unique)`. Make properties optional or provide defaults, and declare explicit inverse relationships. Enforce `idempotencyKey` uniqueness in code.
- **No silent data loss:** Persist `RawCaptureEvent` first (write-ahead) before LLM parsing. Never silently discard uncertain financial events — route them to **Needs Review** or the 30-day **Filtered Out** log.
- **Concurrency:** Serialize ingestion & deduplication through the `IngestionCoordinator` Swift `actor` to prevent race conditions during rapid-fire alert bursts.
- **Neutral naming:** Use `App*` / generic identifiers until a final app name is chosen.
- **Privacy:** Zero external network calls, zero analytics SDKs, zero remote AI endpoints. Always use `SystemLanguageModel.default` on-device.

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
- [x] Clean placeholder `ContentView` styled with `AppTheme.swift`; `xcodebuild` Simulator build succeeded.
- [x] Starter folder skeleton created (`App`, `Intents`, `CaptureEngine`, `Models`, `Features/*`, `DesignSystem/Theme`, `Tests/Corpus`).

### Pending Manual Setup (User in Xcode)
- [ ] Replace placeholder Bundle ID in Signing & Capabilities (when ready).
- [ ] Add **App Groups**, optional **iCloud → CloudKit**, and **Background Modes → Background processing** capabilities.
- [ ] Add a `FinanceAppTests` Unit Testing Bundle target.

### Next Up (Phase 1 — Accuracy Engine First)
- [ ] Milestone 1.1: Build anonymized JSON benchmark corpus in `Tests/Corpus/` (`single_alerts`, `wallet_payloads`, `negatives`, `dedup_pairs`).
- [ ] Milestone 1.2: Implement CloudKit-safe SwiftData models + seeded categories.
- [ ] Milestone 1.3: Implement `PreFilter`, `BoilerplateStripper`, `DecimalParser`, `ExtractionService` (Foundation Models + regex fallback), `MerchantNormalizer`, `DeduplicationEngine`, `ConfidenceRouter`, `IngestionCoordinator`, and `PendingQueueProcessor`.
- [ ] Milestone 1.4: Implement `LogWalletTransactionIntent`, `LogAlertTextIntent`, and `TestCaptureIntent`.
