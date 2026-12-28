# Kandy — Brainstorming Guide & Feature Roadmap

> **Purpose:** Living idea & architecture guide for improving existing tabs, building **Insights**, designing a 100% **on-device AI assistant**, and exploring high-value new use cases — all while preserving Kandy's core promise: **zero bank logins, zero developer servers, 100% on-device storage & processing**.

---

## 1. Improvements to Existing Pages

### `Transactions` (`LedgerView`, `MonthLedgerView`, `LedgerHistoryView`, `TransactionDetailView`)
- **Search & Filter Chips:** Instant local search by merchant/note + compact filter pills (`All`, `Manual`, `Auto`, `Reviewed`, `Refunds`, `FX`, `Category`).
- **Quick Category Tap:** Tapping a row's category icon well opens a compact category picker without pushing the full detail screen.
- **Multi-Select Bulk Actions:** Long-press to categorize, mark reviewed, exclude from budget, or remove multiple transactions at once.
- **Net Cashflow Toggle on Hero Card:** Optional tiny pill switching hero total between `Spent` (purchases − refunds) and `Net` (when tracking income too).
- **Split a Transaction:** Divide one big receipt (e.g., `$120` Costco run) across multiple categories (`$85` Groceries, `$35` Household).
- **Inline Edit & Notes + Tags:** Add lightweight custom tags (`#japan2026`, `#work`, `#reimbursable`) for trips or expense reports.
- **Better Refund Matching:** Pair refunds visually with their original purchase (e.g., *"Refund for Target · Dec 18"*).
- **Swipe Actions:** Keep swipe-left **`Remove`**, add swipe-right **`Category`** or **`Approve`** (for orange needs-review rows).

### `Review` (`ReviewInboxView`, `ReviewItemCard`)
- **Edit Before Approving:** Inline merchant/category/amount tweak directly inside the Review card (especially helpful for `Needs Review` alerts with `$0` or garbled merchant names).
- **Confidence Breakdown Pill:** Small tap-to-expand chip showing **Rule score vs. AI score** (e.g., `Rule 90% · AI 62% — amount may be balance`) so users trust why it was flagged.
- **Batch Approve:** `"Approve high-confidence"` button when 3+ clean AI-category items are waiting.
- **Undo Toast:** 4-second undo bar after tapping `Ignore`, `Keep Both`, or `Ignore Duplicate`.
- **Smart Auto-Learn Prompt:** After approving a merchant rename or category fix twice, quietly offer *"Always save as rule?"*

### `Budget` (`BudgetView`, `CategoryBudgetsView`, `BudgetSettingsSheet`, `SurplusSplitSheet`)
- **Goal Contributions in Transactions View / Optional Link:** Show a quiet summary line under `SAVINGS GOALS` (`Total saved: $X · +$Y this month`).
- **Surplus Target Preview:** In `SurplusSplitSheet`, show projected completion date for each goal (*"Reaches target ~4 mo sooner"*).
- **Rollover Unused Budget:** Option to carry unspent category dollars into next month (e.g., Dining unused `$40` adds to next month's Dining limit).
- **Per-Category Pacing Mode:** Allow `Bills & Utilities` to hide pacing ticks while `Groceries` / `Dining` use `Weekend Weighted` or `Linear`.
- **Category Reordering (Drag & Drop):** Reorder pinned categories and cards while in **`Edit`** mode.
- **Savings Goal Icons & Target Date Editing:** Let users pick an icon (via existing `IconPickerSheet`) and adjust target amount/date inside `SavingsGoalDetailSheet`.
- **Recurring Bill Reminders:** Optional local `UNUserNotificationCenter` alert 2 days before a recurring bill posts (with *Did it change?* quick edit).
- **Custom Budget Notes / Check-In:** Monthly calm reflection card at the end of a month (*"Under budget by $182 · Moved to Emergency Fund"*).

### `Settings` (`SettingsView` + Planned Sub-Pages)
- **Sub-Page Organization:** Split the growing vertical scroll into clean navigation rows:
  1. `Capture Sources & Setup` (`ShortcutsSetupCard`, `CaptureHealth`, `FilteredOutLog`)
  2. `Accounts & Rules` (`LinkedCardsView`, `MerchantRulesView`, `CategoriesManagerView`)
  3. `Currency & Preferences` (`CurrencySettingsCard`, Appearance: System/Light/Warm Dark, App Icon variant picker)
  4. `Privacy & Data` (**Face ID / Passcode App Lock**, switcher blur, optional iCloud Sync, **CSV/JSON Export**, CSV/PDF Statement Import, Delete All Data)
  5. `Diagnostics` (move `AIDiagnosticCard`, `MockNotificationCard`, and `TestCaptureSimulatorCard` behind a debug/testing sub-page before App Store launch)
- **Merchant Rules Manager:** View/edit/delete saved `MerchantAlias` entries and distinguish **User rules** vs. **AI-cached rules**.
- **Linked Cards Manager:** Merge Wallet card names (`Sapphire`) with bank last-4 (`••4821`) and optionally track monthly spend per card (great for credit card rewards thresholds!).
- **Data Health Indicator:** One calm row showing backup status, database size, and last FX rate sync.

---

## 2. `Insights` Page — Complete Feature Blueprint

> **Design Tone:** Warm editorial, serene, visual-first — no cluttered walls of charts or noisy feeds.

### Recommended Layout
Top header: serif **`Insights`** + period switcher pill (**`1M` · `3M` · `6M` · `1Y`**) + subtle **`Ask`** button (opens the on-device AI Assistant sheet when Apple Intelligence is available).

1. **Calm Summary Hero Card**
   - Total spent for selected period, daily average, and comparison delta vs. prior period (`↓ 8%` sage / `↑ 12%` muted orange).
   - 1–2 line **AI Recap** (or deterministic template when AI is off): *"Dining is down $64 vs. November. Coffee stayed steady at $4.80/day."*
2. **Spending Trend Chart (`Swift Charts`)**
   - Clean sage bar or smooth area chart (daily for `1M`, weekly for `3M`, monthly for `6M`/`1Y`) with optional dashed budget/average reference line.
   - Touch-scrubbable tooltip showing exact date & total.
3. **Category Breakdown Card**
   - Ranked horizontal bars (consistent with `PacingBarView` aesthetic) + toggle to slim donut view.
   - Tap any category → pushes a focused **Category Insights** sheet showing top merchants, month-over-month trend, and recent transactions.
4. **Top Merchants & Frequency Card**
   - Ranked by total spent *or* visit count (`Costco · $412 · 3 visits`, `Blue Bottle · $54 · 8 visits`).
   - Tap any merchant → mini trend chart, average ticket size, first/last seen, total YTD spend, and quick rule editor.
5. **Subscriptions & Recurring Radar**
   - Automatically detects repeating merchants (even if not manually added to `RecurringExpense`) by matching ~monthly/annual cadence and similar amounts.
   - Surfaces **price hikes** (`Spotify ↑ $1.00`), **upcoming renewals**, and total monthly committed spend.
6. **Anomalies & Quiet Wins**
   - Unusual single purchase vs. category median (*"Unusually high for Dining: $148"*).
   - Duplicate/refund catch rate & quiet positive streaks (*"4 days under daily pace"*).
7. **Suggested File Breakdown**
   - `Features/Insights/InsightsView.swift`
   - `Features/Insights/InsightsSummaryCard.swift`
   - `Features/Insights/SpendingTrendChartCard.swift`
   - `Features/Insights/CategoryBreakdownCard.swift`
   - `Features/Insights/TopMerchantsCard.swift`
   - `Features/Insights/MerchantInsightSheet.swift`
   - `Features/Insights/RecurringRadarCard.swift`
   - `Features/Insights/InsightsAssistantSheet.swift`
   - `Features/Insights/InsightsCalculations.swift`

---

## 3. On-Device AI Analysis & Chatbot Architecture

### Option Comparison: What Models Should Kandy Use?

| Approach | Privacy | App Size | Battery / Speed | Best Use Case |
| --- | --- | --- | --- | --- |
| **Apple `FoundationModels` + Swift Tool Calling** *(Recommended Primary)* | 100% on-device | **0 MB** | Best (OS-managed Neural Engine) | Natural-language Q&A, recaps, categorization fallback, confidence double-check |
| **Small CoreML / CreateML Models** *(Best Specialized Add-On)* | 100% on-device | **1–15 MB** | Ultra-fast (<5 ms), tiny power draw | Merchant-name cleanup, direction classifier, recurring cadence scoring, anomaly detection (tabular/text) |
| **Bundled / Downloaded Local SLM** *(e.g. MLX Qwen/Llama/Gemma 1–3B)* | 100% on-device | **600 MB–2.5 GB** | Heavy RAM/battery, slow cold start | **Not ideal** as default — only consider as an optional pro download if devices lack Apple Intelligence |

> **Verdict:** **Deterministic Swift math + Apple `FoundationModels` Tool Calling** is the clear winner for Kandy. Never ask an LLM to sum raw transactions directly (LLMs hallucinate arithmetic!). Instead, give `FoundationModels` **typed Swift tools** that query SwiftData with exact `Decimal` math, and let the LLM only interpret the question and write calm, concise prose!

### Concrete Swift Tools to Expose to `FoundationModels`
Using `@Generable` + `Tool` protocol:
1. `getSpendingSummary(startDate, endDate, categoryName?)` → exact total, count, refund total, daily avg.
2. `comparePeriods(periodA, periodB, categoryName?)` → exact delta `$` and `%`.
3. `topMerchants(startDate, endDate, categoryName?, limit)` → ranked merchant totals & visit counts.
4. `getBudgetStatus(monthKey)` → cap, spent, bills estimate, remaining, pacing status.
5. `getSavingsGoals()` → goal names, progress, auto-allocate, surplus split.
6. `listRecurringCharges()` → detected + manual recurring bills & recent price changes.
7. `searchTransactions(query, minAmount?, maxAmount?, limit)` → matching transactions for follow-ups.

### High-Value On-Device AI Features (Beyond Chat)
- **Conversational Q&A Chat (`InsightsAssistantSheet`):**
  - Tap suggested prompt chips (*"Where did I spend more this month?"*, *"How much on coffee YTD?"*, *"Can I reach Japan Trip 2 months early?"*) or type freely.
  - Inline mini result cards rendered right under the assistant's 1–2 sentence reply (e.g., total `$142.50 · 18 visits` + top 3 merchants).
- **What-If Budget Simulator:**
  - *"If I cut Dining by $120/mo, when do I hit my Emergency Fund?"* — tool computes exact projection, AI explains clearly.
- **Weekly / Monthly Calm Digest:**
  - One short 2-line card generated once per week/month and cached in `UserDefaults` so it costs almost zero battery.
- **Natural-Language Search & Entry:**
  - *"Spent 18.50 at Joe's Pizza on Friday"* → parses into a pre-filled `AddExpenseSheet`!
- **Smarter Merchant Anomaly Explanation:**
  - When a bill jumps from `$15.99` to `$17.99`, explain it succinctly (*"Up $2.00 vs. prior 4 months"*).
- **Graceful Fallback When AI Is Off / Unsupported:**
  - Same quick-question chips execute the exact same Swift tools directly and display clean structured answer cards — zero dead buttons!

### Small Custom Models Worth Considering Later (CreateML / CoreML)
- **Text Classifier (`CreateML`):** Lightweight merchant → category classifier trained on anonymized MCC/merchant catalogs (~1–2 MB) for instant offline categorization **before** calling `FoundationModels` (saving latency & battery).
- **Tabular Anomaly Scorer:** Flag outliers per category/merchant locally using simple robust statistics (median + IQR / MAD) first — rarely even needs ML!

---

## 4. New Features & Use Cases to Consider

### High-Impact Everyday Extensions
- **Receipt & Screenshot Scanner (`Vision` + OCR):** Share-sheet or camera button to scan paper receipts, email PDFs, or bank app screenshots directly into `CapturePayload` → pre-fills merchant, date, tax, total, and optional line-item splits.
- **Trip / Travel Mode:** Create a named trip (e.g., *Japan · May 2027*) with optional target budget; auto-tag foreign-currency transactions (or dates within the trip window), show dual-currency totals using existing Frankfurter FX snapshots, and exclude trip spend from normal monthly pacing if desired.
- **Home Screen & Lock Screen Widgets (`WidgetKit`):**
  - Small: **`$X/day left`** + calm pacing bar.
  - Medium: Monthly hero bar + top 2 pinned categories.
  - Lock Screen circular/rectangular: Today's remaining allowance or next bill countdown.
- **App Intents / Siri Voice Queries:**
  - *"Hey Siri, how much can I spend today in Kandy?"*
  - *"Hey Siri, log $12 coffee in Kandy."*
- **Interactive Monthly Check-In / "Month in Review" (`Kandy Wrapped`):**
  - Calm editorial recap story at month-end & year-end: biggest win, top category, favorite coffee shop, total saved, surplus rolled into goals.

### Power-User & Niche Use Cases
- **Warranty & Return Window Tracker:** Tag big purchases (`Apple`, `Best Buy`, `Nike`) with a 14/30/90-day return window or 1-year warranty reminder — uses local notifications.
- **Credit Card Rewards Helper (100% Local):** Static reference rules per card (*"Use Card A for Dining · 3×"*, *"Annual fee due in Nov"*); tracks progress toward sign-up bonus spend thresholds without any bank login.
- **Shared Expense / Split Tagging:** Mark a purchase as *Split 50/50 with Alex* so only **your share** counts against your budget and a calm `"Owed to you: $142"` card tracks settling up.
- **No-Spend Day Streaks & Calm Habits:** Subtle calendar dots showing zero-discretionary-spend days — encouraging without guilt/gamification noise.
- **Cash Envelope / Gift Card Balances:** Simple manual mini-wallets (`Starbucks Card`, `Cash`, `Transit Card`) that deduct locally as you spend.
- **CSV / PDF Statement Importer & Full Export:** Import monthly statements to backfill old months or verify nothing was missed; export clean CSV/JSON backups anytime so users always own their data.
- **Price-Drop / Duplicate Subscription Detector:** Surface overlapping services (e.g., two music or cloud plans) and annual-renewal heads-up reminders 7 days before charging.

---

## 5. Suggested Build Order

| Phase | Focus | Why Now |
| --- | --- | --- |
| **1. Polish Core** | Search/filter on `Transactions`, Review inline edit + confidence breakdown, Settings sub-pages + Face ID App Lock, CSV/JSON export | Solidifies daily trust & makes App Store readiness easy |
| **2. Insights v1** | Hero summary, `Swift Charts` trend, Category breakdown, Top Merchants, Subscriptions/Recurring Radar | Immediate payoff from clean transaction data (zero AI needed yet) |
| **3. On-Device AI v1** | Swift tools + `FoundationModels` Q&A sheet, weekly calm recap, natural-language manual entry | Differentiating flagship iOS 27 feature with 0 MB extra app size |
| **4. Ecosystem** | Widgets, Siri/Shortcuts read queries, Share-Sheet screenshot/receipt OCR, Trip Mode | Makes Kandy feel deeply native & effortless every day |
| **5. Nice-to-Have** | Split/reimbursable tracking, card bonus trackers, return/warranty reminders, Annual Wrapped | Expands retention & power-user appeal |
