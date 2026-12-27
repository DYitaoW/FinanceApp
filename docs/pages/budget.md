# Budget Page — Guide & Feature Ideas

> **Status:** Implemented (`Models/BudgetRule.swift`, `Models/SavingsGoal.swift`, `Models/SavingsContribution.swift`, `Features/Budget/`).  
> **Tab Position:** 3rd tab (`Transactions` · `Assistant` · **`Budget`** · `Insights` · `Settings`)  
> **Design Tone:** Calm, warm editorial — muted 4-tier thresholds (`sage` → `yellow` → `orange` → `red`), never harsh alarms.

---

## Locked Hybrid Design (Combined `01` + `02` + `03`)

Reference mockups: `docs/ui-budget-final.jpg` (plus exploration boards `docs/ui-budget-concepts.jpg` and `docs/ui-budget-flows-dark.jpg`).

- **Top Hero (from Design 3 — Bills Reserve + Design 1 — Pacing Tick):**
  - Shows flexible cash left (`$532 left` in New York serif). When **Payday pacing** is enabled on the current month, the large serif headline and `$XX/day` pill spotlight the **active payday period remaining**, with a quiet **`Monthly: $X of $Y`** subtext directly underneath.
  - Connected segmented progress bar (`13pt`): **Spent** (4-tier status color, rounded left / flat right seam) flush with **Upcoming Bills** (`sand`, flat left / rounded right end), clipped into a single capsule over the remaining track, with a vertical **`Today`** pacing tick marker (hidden on past periods).
  - **Unified Bills Reserve:** Powered directly by the **`Bills & Utilities`** category budget limit (`max(billsBudget - billsSpent, upcomingRecurringBills)`) instead of a separate manual reserve field — never double-counts bills already paid.
  - Compact legend pills: `Spent $X` · `Bills $Y` · `Budget $Z`.
  - Status pill: estimated **`$XX/day`** left on the active period (`$X left` on past periods, `Over budget` when exceeded, `Unlimited` when cap is 0).
- **Overall Layout (from Design 2 — Grid + Savings):**
  - Header row: serif `Budget` (left) + `42×42pt` `+` menu button (right: `Add Expense`, `New Category`, **`Pin Categories`**, `New Goal`).
  - Integrated hero switcher: inline **`‹  December  ›`** sits inside the top-left of `BudgetHeroCard` (opposite the `$X/day` pill), keeping the top of the screen calm and matching `Ledger`. Forward arrow disables on the current month; budgets always run strictly **month-by-month**.
  - **Pinned Categories (`PinCategoriesSheet.swift`):** Real categories from the Categories view can be pinned to appear in a quick 2×2 grid right below the hero card on the main Budget screen (while still remaining inside `CategoryBudgetsView`).
  - **Payday Pacing (`BudgetSettingsSheet.swift`):** Optional paycheck pacing guide (`Weekly`, `Every 2 Weeks`, `1st & 15th`, `Monthly`) plus an optional **`Payday budget`** (`Auto` prorates from the monthly cap, or enter a custom per-paycheck amount) stored in `AppPreferences`. Budgets stay calendar-monthly; paydays falling inside the month render as subtle vertical **sage tick markers** along the hero & category progress bars, the hero headline shows the active payday period remaining with `Monthly: $X of $Y` subtext underneath, and a quiet `Next payday <date>` caption appears on the active month hero card.
  - **Categories:** `Subscriptions` category removed (streaming/news remapped to `Entertainment`; cloud/software remapped to `Bills & Utilities`; `Amazon Prime` to `Shopping`). Existing installs migrate automatically inside `seedDefaultCategoriesIfNeeded()`.
  - **Retroactive past months:** Untracked past months (no transactions & not unlocked) render grayed out with a **`No tracking`** card and **`Start`** button. Once unlocked (persisted in `AppPreferences.unlockedMonthsKey`), a **`+ Log expense`** pill opens the unified Add sheet in **Expense** mode for manual entry.
  - **Header & Modals:** Top-right **`+`** menu opens single-purpose compact sheets with no top mode tabs:
    - **`AddExpenseSheet.swift`:** Centered serif amount input, grouped `Name` / `Category` dropdown picker / `Date` (defaults to today) / `Recurring` (`AppToggleRow`) / `Repeats` card, minimal sheet height (`.height(448)` / `.height(500)`).
    - **`NewCategorySheet.swift`:** Compact custom category builder (no preview card) with `Name`, dropdown SF Symbol `Icon` picker (20 icons), `Unlimited` toggle, and optional `Monthly limit`.
    - **`AddGoalSheet.swift`:** Compact `New Goal` sheet (`Name` + `Target`).
    - **`BudgetSettingsSheet.swift`:** Compact unified settings sheet (no preview card) with direct editable **`OVERALL CAP`** (`−` / `+`), **`PACING`** (`Budget by payday`, `Frequency`, `Payday`, and optional **`Payday budget`** with `Auto` prorating), a linked **`Bills & Utilities Reserve`** row, and a linked **`Month-End Surplus`** row.
    - **`SurplusSplitSheet.swift`:** Configures automatic end-of-month transfer of leftover overall budget surplus into one or multiple unreached savings goals by percentage split (`Split evenly` shortcut, exact `Decimal` math, caps at remaining target, runs once per completed month via `IngestionCoordinator.applyMonthEndSurplusIfNeeded`).
  - **`RECURRING` section (`RecurringExpenseRow.swift`):** Shown below `SAVINGS GOALS` whenever recurring bills exist, with Pause/Resume and Delete actions.
  - **Category Budgets Submenu (`CategoryBudgetsView.swift`):** Tapping the main **`BudgetHeroCard`** pushes `CategoryBudgetsView` (**hides the global tab bar** until returning). Combines **Concept C** (top-right `···` menu with `Edit overall cap`, `Edit bills estimate`, `Payday settings`; `Sort` + `Edit` controls on the `CATEGORIES` header; subtle pencil glyphs on cards) and **Concept A** (floating bottom thumb dock with **`Edit Cap`** and sage **`+ Add`**). The main Budget tab keeps only the hero card (`Categories ›` hint), **`SAVINGS GOALS`**, and **`RECURRING`**.
  - **`SAVINGS GOALS` section** right underneath: full-width slim cards (`Emergency Fund`, `Japan Trip`, etc.) with calm sage progress bars (never turn red at 100%), `Reached` pill when complete, `Auto +$X/mo` tag when monthly auto-allocate is active, `Surplus X%` tag when month-end surplus split is enabled, a quiet **`Surplus`** pill button in the section header, and quick `+ Add` button.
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
