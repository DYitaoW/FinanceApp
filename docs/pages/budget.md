# Budget Page — Guide & Feature Ideas

> **Status:** Placeholder tab only — do not build until Phase 1 capture accuracy is solid.  
> **Tab Position:** 3rd tab (`Ledger` · `Review` · **`Budget`** · `Insights` · `Settings`)  
> **Design Tone:** Calm, warm editorial — never guilt-tripping or harsh red alarms.

---

## Core Goal
Help the user plan **how much they want to spend and save**, built directly on top of verified, single-currency transactions from the Ledger.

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
