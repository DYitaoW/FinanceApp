# Budget Page — Guide & Feature Ideas

> **Status:** Implemented (`Models/BudgetRule.swift`, `Models/SavingsGoal.swift`, `Models/SavingsContribution.swift`, `Features/Budget/`).  
> **Tab Position:** 1st / default tab (**`Home`** · `Insights` · `Transactions` · `Settings`)  
> **Design Tone:** Calm, warm editorial — muted 4-tier thresholds (`sage` → `yellow` → `orange` → `red`), never harsh alarms.

---

## Locked Hybrid Design (Combined `01` + `02` + `03`)

Reference mockups: `docs/ui-budget-final.jpg` (plus exploration boards `docs/ui-budget-concepts.jpg` and `docs/ui-budget-flows-dark.jpg`).

- **Top Hero (from Design 3 — Bills Reserve + Design 1 — Pacing Tick):**
  - Shows flexible cash left (`$532 left` in New York serif) with **`Today: $X`** in calm slate blue (`AppColor.todaySpend`) directly underneath. When **Payday pacing** is enabled on the current month, the large serif headline and `$XX/day` pill spotlight the **active payday period remaining**, with quiet **`Monthly: $X of $Y`** subtext right underneath. No pacing captions (`No history yet`, etc.) ever appear on the hero card.
  - Connected 3-segment progress bar (`13pt`): **Prior days spent** (4-tier status color) flush with **Today's spend** (`AppColor.todaySpend` blue) flush with **Upcoming Bills & Recurring** (`sand`), clipped into a single capsule over the remaining track, with a vertical pacing tick marker (hidden on past periods or when off).
  - Conditional orange warning banner (`NeedsReviewBanner`) sits directly below the hero card (`● X need review   Review`) when `openReviews.count > 0`, routing directly to `ReviewInboxView` (matching `Transactions`).
  - **Unified Bills & Recurring Estimate:** Combines the **`Bills & Utilities`** estimate (`max(billsBudget - billsSpent, upcomingBillsRecurring)`) with **all remaining occurrences** of active recurring payments in other categories inside the month (`BudgetCalculations.upcomingRecurringSplit`), feeding both the hero bar's Estimate segment and pacing modes like `Bills First` without double-counting.
  - Compact sub-line under headline: **`Today: $X`** (left, slate blue) and **`$spent / $budget`** (right, muted tabular ink). Bottom legend dots and the inline `›` chevron above `$spent / $budget` are removed for a cleaner hero card (tapping the card still drills into Categories).
  - Status pill: estimated **`$XX/day`** left on the active period (`$X left` on past periods, `Over budget` when exceeded, `Unlimited` when cap is 0).
- **Overall Layout (from Design 2 — Grid + Savings):**
  - Header row: serif `Budget` (left) + circular `42×42pt` **`clock.arrow.circlepath`** Budget History button (`BudgetHistoryView`, grouped by year across previous years), **`slider.horizontal.3`** Budget Settings button, and `+` menu button (right: `Add Expense`, `New Category`, **`Pin Categories`**, `New Goal`).
  - Integrated hero switcher: inline **`‹  December  ›`** sits inside the top-left of `BudgetHeroCard` (opposite the `$X/day` pill), keeping the top of the screen calm and matching `Ledger`. Forward arrow disables on the current month; budgets always run strictly **month-by-month**.
  - **Pinned Categories (`PinCategoriesSheet.swift`):** Real categories from the Categories view can be pinned to appear in a quick 2×2 grid right below the hero card on the main Budget screen (while still remaining inside `CategoryBudgetsView`).
  - **Pacing Modes (`BudgetSettingsSheet.swift`):** Toggle pacing marker on/off and pick what it represents (`PacingMode`):
    - **`Linear Daily`** — even daily spend across the month (`Today`).
    - **`Payday`** — active paycheck cycle budgeting & hero countdown (`Weekly`, `Every 2 Weeks`, `1st & 15th`, `Monthly` + optional **`Payday budget`**, `Auto` or custom amount), with subtle sage payday ticks & `Next payday <date>` caption.
    - **`Historical Avg`** — average share of spending by this day across up to 6 prior tracked months (`Avg` + `Avg by day X: $Y`).
    - **`Last Month`** — compares cumulative spending by this day last month against your current budget (`Last mo` + `Last month: $Y by day X`).
    - **`Bills First`** — front-loads fixed bills reserve on day 1 and paces flexible money linearly (`Target`).
    - **`Weekend Weighted`** — weights Fri–Sun at `1.4×` Mon–Thu (`Today`).
  - **Categories:** `Subscriptions` category removed (streaming/news remapped to `Entertainment`; cloud/software remapped to `Bills & Utilities`; `Amazon Prime` to `Shopping`). Existing installs migrate automatically inside `seedDefaultCategoriesIfNeeded()`.
  - **Retroactive past months:** Untracked past months (no transactions & not unlocked) render grayed out with a **`No tracking`** card and **`Start`** button. Once unlocked (persisted in `AppPreferences.unlockedMonthsKey`), a **`+ Log expense`** pill opens the unified Add sheet in **Expense** mode for manual entry.
  - **Header & Modals:** Top-right **`+`** menu opens single-purpose compact sheets with no top mode tabs (`Add Expense`, `New Category`, `Pin Categories`, `New Goal`, **`New Trip`**).
  - **Trip Mode (`Trip.swift`, `AddTripSheet.swift`, `TripCard.swift`, `TripDetailView.swift`):** Creates a date-range tracking group automatically aggregating every charge between `startDate` and `endDate` (with optional trip budget, icon, category breakdown, transactions list, and optional toggle to isolate trip spend from regular monthly budget pacing).
    - **`AddExpenseSheet.swift`:** Centered serif amount input, grouped `Name` / `Category` dropdown picker / `Date` (defaults to today) / `Recurring` (`AppToggleRow`) / `Repeats` card, minimal sheet height (`.height(448)` / `.height(500)`).
    - **`NewCategorySheet.swift`:** Compact custom category builder (no preview card) with `Name`, dropdown SF Symbol `Icon` picker (20 icons), `Unlimited` toggle, and optional `Monthly limit`.
    - **`AddGoalSheet.swift`:** Compact `New Goal` sheet (`Name` + `Target`).
    - **`BudgetSettingsSheet.swift`:** Compact scrollable settings sheet (no preview card) with direct editable **`OVERALL CAP`** (`−` / `+`), **`PACING`** (`Pacing marker` toggle + `Mode` picker covering `Linear Daily`, `Payday`, `Historical Avg`, `Last Month`, `Bills First`, `Weekend Weighted`, plus payday fields when `Payday` is selected), a linked **`Bills & Utilities Estimate`** row, and a linked **`Month-End Surplus`** row.
    - **`SurplusSplitSheet.swift`:** Configures optional **`Monthly surplus goal`** (with live progress bar against current month surplus) and automatic end-of-month transfer of leftover overall budget surplus into one or multiple unreached savings goals by percentage split (`Split evenly` shortcut, exact `Decimal` math, caps at remaining target, runs once per completed month via `IngestionCoordinator.applyMonthEndSurplusIfNeeded`).
  - **`RECURRING` section (`RecurringExpenseRow.swift`):** Shown below `SAVINGS GOALS` whenever recurring bills exist, with Pause/Resume and Delete actions.
  - **Category Budgets Submenu (`CategoryBudgetsView.swift`):** Tapping the main **`BudgetHeroCard`** pushes `CategoryBudgetsView` (**hides the global tab bar** until returning). Combines **Concept C** (top-right `···` menu with `Edit overall cap`, `Edit bills estimate`, `Payday settings`; `Sort` + `Edit` controls on the `CATEGORIES` header; subtle pencil glyphs on cards) and **Concept A** (floating bottom thumb dock with **`Edit Cap`** and sage **`+ Add`**). The main Budget tab keeps only the hero card (`Categories ›` hint), **`SAVINGS GOALS`**, and **`RECURRING`**.
  - **Monday–Sunday calendar strip (`WeeklySpendStripView.swift`):** Under `THIS WEEK` on the current month, shows swipeable `M–S` mini bars (swipe right or use `‹` / `›` to browse previous weeks, plus a `This week` reset pill; today in `AppColor.todaySpend` blue, past spend days in `AppColor.sage`). Pressing a day expands a compact summary (total spent, purchase count, top merchant, or `No-spend day`), and tapping the expanded summary switches to **Transactions** scrolled to that day.
  - **Quick Insight moved to `Insights`:** The former `weeklyWinRow` has been removed from Home and now lives inside `InsightsHeroCard`.
  - **Small-caps section titles:** Matching `Transactions`' day headers (`.font(.appSectionHeader).tracking(0.8).foregroundStyle(AppColor.inkTertiary)`), **`THIS WEEK`** sits above the Mon–Sun strip, **`PINNED`** sits above the pinned categories grid (only when categories are pinned), and **`SAVINGS & RECURRING`** sits above the Coming Up card and shortcut pair.
  - **Coming Up card (`ComingUpCard.swift`):** Appears at the top of the `SAVINGS & RECURRING` area on Home (and at the top of `RecurringExpensesView` when items are due within 14 days), listing the next upcoming recurring bills/payments with countdown labels plus remaining `Bills & Utilities` estimate.
  - **Compact `Savings` & `Recurring` shortcut buttons:** Side-by-side summary buttons opening dedicated detail pages: **`SavingsGoalsView.swift`** (total saved, `Surplus` split, monthly surplus goal readout, all goals with expandable history, `+ New Goal`) and **`RecurringExpensesView.swift`** (estimated monthly total, active/paused lists, `+ Add`).
- **4-Tier Spending Bar Thresholds:**
  - `< 65%` — **Sage** (`AppColor.sage`)
  - `65–79%` — **Yellow** (`AppColor.budgetYellow`)
  - `80–99%` — **Orange** (`AppColor.budgetOrange`)
  - `100%+` — **Red** (`AppColor.budgetRed`)
- **Savings Goal Detail Sheet (`SavingsGoalDetailSheet.swift`):**
  - Tap any Savings Goal card to configure local **monthly auto-allocation** (amount + day `1–28`, runs automatically once/month on launch/foreground via `IngestionCoordinator.applyDueAutoAllocationsIfNeeded`, caps at remaining target, stops when reached).
  - **`HISTORY` list** of every manual deposit and auto-allocation (`SavingsContribution`) with **1-tap `Undo`** (subtracts back out and resets current month's auto-allocation guard if undoing an auto entry).
  - Subtle `Delete Goal` action.
- **Defaults:** Every spending category and the overall monthly cap auto-seed with an **Unlimited** cap (`monthlyLimit == 0`, displayed as `/ ∞` or `Unlimited`). Future onboarding lets users quickly customize limits right away.
- **Edit Limit Sheet:**
  - Tap any category mini-card → bottom sheet with `Unlimited` toggle, `− $limit +` stepper, `Rollover unused` toggle, selected month's transactions, and `Save`.

## Planned Feature Ideas

### v1 (Core Budgeting — Phase 2/3)
- **Monthly Overall Budget:**
  - Single serif hero card (`$1,284 of $2,000` · `$716 left · 6 days`).
  - Slim sage progress bar (shifts softly to terracotta when over).
  - Calm daily pacing indicator (`~$119/day left`).
- **Category Spending Caps:**
  - Clean hairline-separated rows per category (`Groceries`, `Dining`, `Coffee & Drinks`, `Transit`).
  - Soft inline status tag when over (`$12 over`).
  - Optional rollover toggle (unused budget carries into next month).
- **Recurring Bills Reserve (Later):**
  - Show committed upcoming bills/subscriptions vs. flexible spending money ("safe to spend").

### v2 (Savings & Goals)
- **Savings Goals:**
  - Custom goals (e.g., *Emergency Fund*, *Japan Trip*, *New Laptop*) with target amount, optional target date, and progress bar.
  - Manual deposits/allocations (since no bank login connects directly to savings balances).
  - Calm monthly savings target (`Save $500/mo`) calculated as Income − Spending or manually tracked.
- **Paycheck / Cycle Option:**
  - Calendar month default; optional custom start day (e.g., 1st vs. 15th).

## Design & Data Notes
- Reuse `AppColor.sage` / `AppColor.terracotta` tokens from `AppTheme.swift`.
- Planned SwiftData models: `BudgetRule` (`category`, `monthlyLimit`, `periodType`, `rolloverEnabled`) and `SavingsGoal` (`name`, `targetAmount`, `currentAmount`, `targetDate`).
- Keep UI split into small focused files (`BudgetSummaryCard.swift`, `CategoryBudgetRow.swift`, `SavingsGoalCard.swift`, etc.) with `#Preview` on every file.
