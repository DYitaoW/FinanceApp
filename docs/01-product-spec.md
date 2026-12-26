# 01 — Product Specification (Name TBD)

> **Status:** Draft v0.2 — Pre-Xcode Ready  
> **App Name:** **TBD** *(placeholder "Tally" appears in early UI mockups only — do not commit bundle ID or branding until decided)*  
> **Platform:** iPhone only, **iOS 27+** *(simplifies capture pipeline: Wallet `Transaction` + `Notification` + `Email` + `Message` all natively available)*  
> **Core Promise:** Accurate, automatic spending tracking with **zero bank logins**, **no cloud account**, and **100% on-device AI processing & storage**.

---

## 1. Problem & Positioning

Most automated spending trackers force users to hand over bank credentials via aggregators (Plaid, Finicity, etc.) and send sensitive financial history to third-party servers. Conversely, privacy-first manual trackers fail because users forget to log purchases.

**Tally** sits in the middle: it captures purchases automatically from signals already arriving on the user's iPhone (Apple Pay taps, bank push notifications, SMS alerts, and email receipts), uses **Apple Intelligence's on-device Foundation Models** to extract and clean structured transactions, and keeps everything locally on the device.

### Phase 1 Thesis: Accuracy First
Budgets, charts, and recurring detection are only useful if the underlying ledger is trustworthy. **Phase 1 focuses relentlessly on capture reliability, extraction accuracy, merchant cleanup, and deduplication**—before expanding into dashboards and forecasting.

---

## 2. Target Platform

| Capability | iOS 27+ |
| :--- | :--- |
| **Bank & Wallet Push Alerts (`Notification` trigger)** | **Supported (Primary — also covers Mail/Messages/Gmail/Outlook)** |
| **Apple Pay tap-to-pay (`Transaction` / `Wallet` trigger)** | Supported |
| **Standalone SMS / Email Triggers** | Dropped (iOS requires fixed sender filters) |
| **On-Device AI Parsing (`FoundationModels`)** | Supported on eligible devices |
| **FinanceKit (Apple Card / Cash / Savings)** | Not included (use Wallet + alerts) |

> **Hardware note:** Apple Intelligence requires an eligible iPhone with Apple Intelligence enabled. When unavailable or disabled, the app uses the locked local regex fallback described in `03-ai-pipeline-and-dedup.md` (Section 7).

---

## 3. Product Scope & Roadmap

### Phase 1 — Accurate Purchase Capture & Ledger (Current Focus)
- **Automated Capture Engine:**
  - Single reusable App Intents entry point(s) wired to Shortcuts automations.
  - Support for Wallet (`Transaction`), Notification (iOS 27+), Message (SMS), and Email inputs.
  - Raw event preservation (`RawCaptureEvent`) so every parsed transaction is auditable and re-parseable.
- **On-Device Parsing & Cleanup:**
  - Fast deterministic pre-filter to reject OTP codes, marketing promos, login alerts, and payment-due reminders.
  - Structured extraction via Apple Intelligence (`@Generable`): amount, currency, direction (debit/credit/refund/transfer), raw & cleaned merchant, card hint, timestamp, and category suggestion.
  - Confidence scoring to route uncertain entries to a **Needs Review** queue instead of polluting the ledger.
- **Deduplication Engine:**
  - Automatic detection & merging when multiple signals describe the same purchase (e.g., Apple Pay tap + bank push alert; pending alert → posted alert; SMS + email).
- **Merchant Cleanup & Alias Memory:**
  - Clean processor prefixes (`SQ *`, `TST*`, `PAYPAL *`, store numbers, city codes).
  - Remember user corrections locally (`MerchantAlias`) so fixing a merchant or category once fixes all future captures.
- **Guided Setup & Capture Health:**
  - Interactive visual onboarding with deep links (`shortcuts://create-automation`) to configure Shortcuts in under a minute per trigger.
  - Live Capture Health dashboard showing active sources, last capture timestamp, ignored events, and a test-capture tool.
- **Minimal Ledger UI:**
  - Home spending feed (with source & verification badges), Needs Review inbox (confirm / fix / merge duplicates), Transaction Detail (showing linked raw source events for trust & debugging), and Search/Filter.

### Phase 2 — Categories, Budgeting & Core Insights
- Customizable category taxonomy and category-to-merchant rules.
- Monthly total and per-category budgets with subtle progress indicators and overspend nudges.
- Weekly/monthly spending charts, category breakdowns, and period-over-period comparisons.

### Phase 3 — Recurring Payments & Trends
- Automatic recurring bill & subscription detection (cadence, expected next charge, price-change alerts).
- Long-term spending trends, merchant-level history, and anomaly flags (unusually large charges).

### Phase 4 — Document & Receipt Import
- Share Sheet & in-app import for **receipt photos** (on-device Vision OCR + Foundation Models extraction).
- **CSV / PDF bank statement import** with bulk extraction and automatic reconciliation against already-captured transactions (catching anything missed by alerts).

---

## 4. Core User Journeys

1. **First-Run Setup (Under 2 Minutes):**
   - Privacy promise screen ("No logins. No cloud. Everything stays on your iPhone.").
   - Trigger picker: recommends **Apple Pay (`Transaction`)** + **Notifications** (with optional **Email / SMS** fallbacks).
   - Step-by-step visual guide + `shortcuts://create-automation` deep link.
   - Live confirmation badge ("Waiting for test or first capture…") so the user leaves setup confident it works.
2. **Everyday Passive Capture:**
   - User taps Apple Pay or swipes a physical card → Shortcuts fires silently (`Run Immediately`, `Notify When Run` off) → App Intent parses & dedupes on-device → high-confidence purchase appears silently in the ledger; low-confidence or possible duplicate lands in **Needs Review**.
3. **30-Second Review Habit:**
   - User opens **Needs Review** (only when items exist) → sees the raw text side-by-side with the AI's structured extraction → taps **Confirm**, **Edit** (which saves a merchant/category alias for next time), or **Merge / Keep Both** for duplicate candidates.
4. **Trust & Audit:**
   - Tapping any transaction shows **exactly why** it exists: source badge(s) (`Wallet`, `Bank Alert`, `SMS`, `Email`), raw original text, parsed confidence, and any merged duplicate events.

---

## 5. Non-Functional Requirements & Privacy Guardrails

- **Zero External Network Calls:** The app requests no bank credentials and ships with zero analytics SDKs or remote LLM endpoints.
- **No App Account:** Opens straight into onboarding / ledger with no sign-up gate.
- **Data Ownership & Privacy UX:** Include **CSV / JSON data export** in Phase 1/2, optional **Face ID app lock** (`LAContext`), and **app-switcher privacy blur** hiding totals.
- **App Store Review Readiness:** Provide a `"Load Demo Data"` / `"Simulate Alert"` tool (scoped behind a settings/review flow) so reviewers without real bank alerts can test parsing, dedup, and review queues.
- **Single-Currency Conversion (Frankfurter):** Store each transaction in its original currency (`Decimal`) **and** permanently snapshot its converted value in the user's home currency using **Frankfurter** (`api.frankfurter.dev`) for the **transaction date** (falling back to today's `latest` rate only if the date is unverified or unavailable). Fetch only anonymous public `?from=<base>` rate tables cached locally; users can disable via the `Auto-convert` toggle.
- **Auditability:** Never silently discard a potentially real financial event—uncertain captures go to **Needs Review** or an inspectable **Filtered Out** log (for 14–30 days) so users can catch false negatives.
- **Latency & Battery:** Background App Intent execution must finish fast (<1–2s for pre-filtered rejects, lightweight LLM call only for likely financial alerts).
- **Accessibility:** Dynamic Type, VoiceOver labels on badges/charts, high-contrast status indicators (never color alone).

---

## 6. Phase 1 Accuracy Metrics (Internal Benchmarks)

Before moving to Phase 2 features, the capture pipeline should hit these benchmarks on a curated test corpus of bank notifications, SMS, emails, and Wallet payloads:

| Metric | Target |
| :--- | :--- |
| **Amount & Currency Extraction** | ≥ 99% exact match |
| **Direction (Purchase vs. Refund vs. Payment)** | ≥ 97% accuracy |
| **Non-Transaction Rejection (OTP / Promo / Login)** | ≥ 98% precision (≤ 2% false positives in ledger) |
| **False Negative Rate (Missed real purchases)** | ≤ 1% |
| **Duplicate Merge Precision** | ≥ 98% (never erroneously merge two distinct real purchases) |
| **Merchant Cleanup Satisfaction** | ≥ 90% clean human-readable names before user alias overrides |

---

## 7. Locked Architecture Decisions

- **Fallback Parser (Locked):** **Local regex fallback** when Apple Intelligence is off or unsupported (100% on-device; uncertain matches route to **Needs Review**).
- **Cloud Sync (Locked):** Local-first SwiftData storage with **optional private iCloud (CloudKit) sync** (no app login, no developer servers).
- **FinanceKit (Locked — Excluded):** Do **not** integrate FinanceKit; rely on Shortcuts `Transaction` + `Notification` (iOS 27+) + `Email` / `Message` (iOS 26+) triggers for a single unified capture pipeline.
- **App Name:** **TBD** *(do not commit branding/domain/final App Store name yet; "Tally" is only a temporary mockup placeholder).*
- **Visual Direction (Locked):** **Direction B — Warm Editorial Finance** (see `06-design-system.md` for Light & Warm Dark tokens, typography, and component specs).
