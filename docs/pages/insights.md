# Insights Page — Guide & Feature Ideas

> **Status:** Placeholder tab only — do not build until Phase 1 capture accuracy is solid.  
> **Tab Position:** 4th tab (`Ledger` · `Review` · `Budget` · **`Insights`** · `Settings`)  
> **Design Tone:** Serene, scannable, insightful — zero noisy feeds or spam.

---

## Core Goal
Turn clean captured transactions into **understanding, patterns, Q&A, and money-saving opportunities** — while keeping financial data **on-device**.

## Planned Feature Ideas

### 1. Charts & Spending Trends (Swift Charts)
- **Period Switcher:** `1M | 3M | 6M | 1Y`
- **Spending Over Time:** Minimal sage bar/area chart with hairline baseline (weekly/monthly totals).
- **Category Breakdown:** Clean ranked bars (and optional donut/pie) showing top categories & % of total.
- **Merchant History:** Tap any merchant (e.g., *Blue Bottle Coffee*) → visits, monthly average, mini trend bar chart.
- **Key Calm Metrics:** Daily average, vs. last month (`↓ 8%`), `% auto-verified`.

### 2. On-Device AI Assistant (Apple Intelligence)
- **Local Q&A via `FoundationModels`:**
  - Ask plain-English questions over your local ledger (*"How much did I spend on coffee last month?"*, *"What went up compared to October?"*, *"Where can I cut $150/mo?"*).
  - **100% private:** compute aggregates locally via SwiftData/Swift tools, then summarize with `SystemLanguageModel.default` — zero transaction data sent to any cloud AI.
- **Periodic Calm Recaps:** Weekly/monthly 2-line takeaway cards.
- **Graceful Fallback:** Hide or swap to simple pre-built query chips when Apple Intelligence is off/unsupported.

### 3. Recurring Payments & Anomaly Flags
- Detect repeating merchants & cadences (`Netflix`, `Spotify`, `Internet`).
- Highlight subtle **price increases** (`↑ $5`) or unusually large one-off charges.

### 4. Sales, Discounts & Deals *(Careful Privacy Guardrail)*
- **Ideas worth exploring:**
  - **Card-category perk reminders:** Static/local reference table matching a user's linked card name (e.g., *"Use Sapphire for Dining"*), zero network tracking.
  - **Merchant offers / discounts:** *If* external deals are ever added, keep them strictly opt-in and **never** upload a user's merchant/purchase history to an ad/deal network.
  - **User-spotted / receipt-based savings:** Track loyalty savings or coupon discounts spotted on imported receipts.

## Design & Data Notes
- Keep copy ultra-concise; let charts and short numbers do the work.
- Group sub-views cleanly behind a lightweight segmented picker or navigation cards (`TrendsChartCard.swift`, `AssistantSheetView.swift`, `RecurringListCard.swift`, `DealsCard.swift`), each in its own file with `#Preview`.
