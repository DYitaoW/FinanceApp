<p align="center">
  <img src="docs/branding/kandy-app-icon-final.png" alt="Kandy App Icon" width="128" />
</p>

<h1 align="center">Kandy</h1>

<p align="center">
  <strong>Kandy - Private Money Tracking</strong><br />
  Privacy-first iPhone spending tracker with zero bank logins, zero developer servers, and 100% on-device processing & storage.
</p>

---

## Why Kandy

Most automatic spending trackers require handing over bank credentials (Plaid, Finicity, OAuth) and sending financial history to third-party servers. Kandy takes the opposite approach: it turns signals already arriving on your iPhone — **Apple Pay Wallet transactions** and **bank push notifications** — into a clean, deduplicated spending ledger stored entirely on-device.

## Current Features

### Capture & Intelligence Pipeline
- **App Intents + iOS Shortcuts:** `Log Spending Alert` (single required `Body` field) and `Log Wallet Transaction` (native `IntentCurrencyAmount`, optional merchant). Verified end-to-end on device with live bank notifications.
- **Deterministic Parsing & Pre-Filtering:** Exact `Decimal` currency math (US & EU formats), boilerplate stripping, OTP/promo/login/redacted-preview filtering, and write-ahead `RawCaptureEvent` storage so nothing is silently lost.
- **Deduplication & Merge Audit Trail:** Weighted scoring matches Apple Pay taps with delayed bank alerts, handles tip/hold edge cases, and supports **Undo Merge**.
- **Merchant Catalog & Word-Boundary Categorizer:** 294 curated US & international merchants with diacritic-folded, longest-pattern-first matching.
- **On-Device Apple Intelligence Fallback:** Uses `FoundationModels` (`@Generable`) only when user rules, the catalog, and keywords return `Other`. AI suggestions are cached and flagged for quick review.
- **Historical FX Conversion:** Optional anonymous daily rate tables via [Frankfurter](https://api.frankfurter.dev) (`api.frankfurter.dev/v1/{date}?from=<base>` — never sends amounts, merchants, or user IDs), permanently snapshotting each transaction's date rate.

### App Experience (5-Tab Shell)
**`Ledger` · `Assistant` · `Budget` · `Insights` · `Settings`**
- **Ledger:** Monthly spending summary, daily grouped rows, swipe-to-remove with **Recently Removed** restore, past-month **History**, and integrated **Review** inbox (shown only when items need review).
- **Budget:**
  - Month-by-month **Bills Reserve** hero card with an integrated **`‹ Month ›`** switcher, flat-seamed **Spent + Bills** capsule bar, 4-tier threshold colors (`<65%` sage · `65–79%` yellow · `80–99%` orange · `100%+` red), `Today` pacing tick, and estimated **`$X/day`** allowance.
  - **Unified `Bills & Utilities` Reserve** (zero double-counting with upcoming recurring expenses).
  - **Optional Payday Pacing:** Subtle sage tick marks along hero and category bars + `Next payday` hint (`Weekly`, `Every 2 Weeks`, `1st & 15th`, `Monthly`).
  - **Pinned Categories:** Pin favorite real categories right below the hero card via **`+` → `Pin Categories`**.
  - **Expanded Categories Submenu:** Hides the global tab bar and pairs `Sort` / `Edit` header controls and a `···` menu with a native **Liquid Glass** bottom **`Edit Cap` / `+ Add`** dock.
  - **Savings Goals:** Persistent across months with local monthly **auto-allocation**, deposit **History**, and 1-tap **`Undo`**.
  - **Recurring Bills & Manual Entry:** Compact `Add Expense` (with `−`/`+` by 5 and `+10/+25/+50/+100` quick chips), `New Category` (50-icon popup grid), `New Goal`, and `Budget Settings` sheets.
  - **Retroactive Past Months:** Untracked months dim with a **`No tracking`** card and **`Start`** button to unlock manual logging.
- **Settings:** Verified iOS 27 Shortcuts setup guide (`Alerts` & `Apple Pay`), FX currency settings, 23 mock notification presets for testing, and the 30-day **Filtered Out** log with `Not spam?` rescue.
- **Assistant & Insights:** Clean placeholders ready for upcoming phases.

## Tech Stack

| Layer | Technology |
| :--- | :--- |
| **Platform** | iPhone only, **iOS 27.0+**, Portrait |
| **Language & Concurrency** | **Swift 6** (`SWIFT_APPROACHABLE_CONCURRENCY = YES`, default `MainActor` isolation) |
| **UI & Design** | SwiftUI, Liquid Glass (`glassEffect`), **Warm Editorial Finance** (Alabaster Light `#F7F4EE` & Espresso Dark `#161715`) |
| **Persistence** | SwiftData (CloudKit-safe schema; local-first with optional private iCloud sync planned) |
| **Automation** | App Intents & Personal Automations (`Notification` + `Wallet` triggers) |
| **On-Device AI** | Apple Intelligence (`FoundationModels`) with local regex fallback |
| **App Name** | Home Screen: `Kandy` · App Store Connect: `Kandy - Private Money Tracking` |

## Project Structure & Docs

- `FinanceApp/` — Xcode source target (uses `PBXFileSystemSynchronizedRootGroup`)
  - `Models/` — SwiftData entities (`Transaction`, `RawCaptureEvent`, `Category`, `BudgetRule`, `SavingsGoal`, `SavingsContribution`, `RecurringExpense`, etc.)
  - `CaptureEngine/` — Pre-filter, parser, merchant catalog, categorizer, dedup engine, FX service, `IngestionCoordinator` actor
  - `Intents/` — `LogAlertTextIntent`, `LogWalletTransactionIntent`, `TestCaptureIntent`, `SpendingAppShortcuts`
  - `Features/` — `Ledger`, `Review`, `Budget`, `Assistant`, `Insights`, `Settings`, `TransactionDetail`, `SetupAndHealth`
  - `DesignSystem/` — `AppTheme`, reusable components (`AppToggleRow`, `CurrencyFormatting`), `PreviewFixtures`
- `Tests/Corpus/` — Anonymized JSON benchmark fixtures for extraction and deduplication accuracy
- `docs/` — Product & architecture specs:
  - [01-product-spec.md](docs/01-product-spec.md)
  - [02-architecture-and-capture.md](docs/02-architecture-and-capture.md)
  - [03-ai-pipeline-and-dedup.md](docs/03-ai-pipeline-and-dedup.md)
  - [04-data-model.md](docs/04-data-model.md)
  - [05-implementation-plan.md](docs/05-implementation-plan.md)
  - [06-design-system.md](docs/06-design-system.md)
  - [07-testing-plan.md](docs/07-testing-plan.md)
  - Page guides: [budget.md](docs/pages/budget.md), [insights.md](docs/pages/insights.md), [settings.md](docs/pages/settings.md)
  - Branding assets: `docs/branding/`

## Shortcuts Setup (iOS 27)

1. **Alerts (primary):** Shortcuts → `Edit` (top right) → `Automation` → `Notification` → select bank apps (and optionally Mail/Messages/Gmail/Outlook) → add **`Log Spending Alert`** → set `Body` to **Select Variable → Notification** → turn off **Show When Run**.
2. **Apple Pay:** Shortcuts → `Edit` (top right) → `Automation` → `Wallet` → add **`Log Wallet Transaction`** → tap `0` → **Select Variable → Transaction** → turn off **Show When Run**.

## Remaining Manual Steps in Xcode

1. **Signing & Capabilities:** Replace the placeholder Bundle ID (`devplaceholder...`) with your real reverse-DNS identifier (e.g., `com.<you>.kandy`).
2. **Capabilities (when ready):** Add **App Groups** (matching `AppEnvironment.appGroupPlaceholder` or your real group ID), optional **iCloud → CloudKit**, and **Background Modes → Background processing**.
3. **Unit Test Target:** Add a `FinanceAppTests` target (**File → New → Target → Unit Testing Bundle**) to run automated tests against `Tests/Corpus/`.
4. **App Store Connect:** Set the App Store listing name to **`Kandy - Private Money Tracking`** (30 characters).
