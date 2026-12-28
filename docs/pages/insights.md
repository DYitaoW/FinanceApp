# Insights Page — Guide & Feature Ideas

> **Status:** Core Insights v1 implemented (`Features/Insights/`). On-device AI Q&A assistant & deals still planned.  
> **Tab Position:** 2nd tab (`Home` · **`Insights`** · `Transactions` · `Settings`)  
> **Design Tone:** Serene, scannable, insightful — zero noisy feeds or spam.

## Implemented (v1)
- **`InsightsTimeframePicker.swift`:** Shared `Weekly · Monthly · Quarterly · Yearly` segmented toggle placed inside the scrollable content below the hero card on **Insights** (and below the period switcher on **`MonthlyPaceDetailView`** and **`CategorySpendDetailView`**). Persists last choice via `AppPreferences.insightsTimeframeKey` (defaults to **`Monthly`**).
- **`InsightsHeroCard.swift`:** Shared `InlineMonthSwitcher` (`‹  Period  ›`), total spent, daily average, purchase count, period-over-period delta pill, and the **Quick Insight / Recap** line moved from Home.
- **`CumulativeSpendChartCard.swift`:** Swift Charts area/line chart tracking cumulative monthly spend against the chosen pace reference (`Budget Pace`, `Previous Month`, `Average Monthly`, or `No Reference`). Tapping opens **`MonthlyPaceDetailView.swift`**.
- **`DailySpendChartCard.swift`:** Scrubbable Swift Charts `BarMark` graph (fixed-width rounded bars with daily average line, today in `AppColor.todaySpend`) living inside **`MonthlyPaceDetailView.swift`**.
- **`MonthlyPaceDetailView.swift`:** Drill-in with month switcher, top-right pace reference settings sheet, full cumulative + daily spend charts, and `PREVIOUS MONTHS` list via `MonthlyHistoryBuilder`.
- **`CategoryPieChartCard.swift`:** Titled **`Spending by category`** with top spend subtitle and `X% of budget spent so far` pill; supports `.compact` (`148×148pt` side-by-side overview donut on Insights) and `.expanded` (full-width donut with `0.72` inner hole, exact polar `SpatialTapGesture` hit-testing, persistent overall budget bar, and full **Category Breakdown** guide underneath inside `CategorySpendDetailView.swift`).
- **`CategorySpendDetailView.swift`:** Drill-in showing the month switcher and full-width expanded donut chart + Category Breakdown guide.
- **`CategoryBreakdownCard.swift`:** Ranked horizontal category bars comparing share and monthly budget limits with 4-tier threshold colors.
- **`TopMerchantsCard.swift`:** Top 5 merchants with `Spend` / `Visits` toggle and average ticket size. Tapping any merchant opens **`MerchantInsightView.swift`**.
- **`MerchantInsightView.swift`:** Drill-in with total spend hero (`200pt`), visits, average ticket, 6-month trend bars (`Swift Charts`), quick category rule editor (`MerchantAlias`), and matching purchases list.
- **`InsightsRecurringCard.swift`:** Combines manual active `RecurringExpense` items with auto-detected repeating merchants (flagging price hikes `↑ $X`) and links to `RecurringExpensesView`.
- **`InsightsCalculations.swift`:** Pure exact-`Decimal` math and recurring detection helpers.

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
