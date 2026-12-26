# Budget Page — Guide & Feature Ideas

> **Status:** Implemented (`Models/BudgetRule.swift`, `Models/SavingsGoal.swift`, `Models/SavingsContribution.swift`, `Features/Budget/`).  
> **Tab Position:** 3rd tab (`Ledger` · `Assistant` · **`Budget`** · `Insights` · `Settings`)  
> **Design Tone:** Calm, warm editorial — muted 4-tier thresholds (`sage` → `yellow` → `orange` → `red`), never harsh alarms.

---

## Locked Hybrid Design (Combined `01` + `02` + `03`)

Reference mockups: `docs/ui-budget-final.jpg` (plus exploration boards `docs/ui-budget-concepts.jpg` and `docs/ui-budget-flows-dark.jpg`).

- **Top Hero (from Design 3 — Bills Reserve + Design 1 — Pacing Tick):**
  - Shows flexible cash left (`$532 left` in New York serif).
  - Slim segmented progress bar (`13pt`): **Spent** (4-tier status color) + **Upcoming Bills** (`sand`) + remaining track, overlaid with a delicate vertical **`Today`** pacing tick marker (hidden on past months).
  - Compact legend pills: `Spent $X` · `Bills $Y` · `Cap $Z`.
  - Status pill: estimated **`$XX/day`** left on the active month (`$X left` on past months, `Over cap` when exceeded, `Unlimited` when cap is 0).
- **Overall Layout (from Design 2 — Grid + Savings):**
  - Header top row: serif `Budget` (left) + larger `42×42pt` `+` button (right).
  - Header second row: centered, larger month switcher (**`◀  December  ▶`**, disabled forward on current month). Budget rules carry over across every month automatically; long-term Savings Goals stay constant across every month until reached.
  - **Retroactive past months:** Untracked past months (no transactions & not unlocked) render grayed out with a **`No tracking`** card and **`Start`** button. Once unlocked (persisted in `AppPreferences.unlockedMonthsKey`), a **`+ Log purchase`** pill opens `AddManualTransactionSheet` for manual entry.
  - **2×2 Category Mini-Card Grid:** name on the left, `34×34pt` icon well on the **right**, `$spent / $limit`, slim bar (`8pt`) **with the vertical `Today` pacing tick** (hidden on past months).
  - **`SAVINGS GOALS` section** right underneath: full-width slim cards (`Emergency Fund`, `Japan Trip`, etc.) with calm sage progress bars (never turn red at 100%), `Reached` pill when complete, `Auto +$X/mo` tag when monthly auto-allocate is active, and quick `+ Add` button.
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
