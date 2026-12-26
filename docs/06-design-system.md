# 06 — Design System: Warm Editorial Finance (Direction B)

> **Status:** Active Direction — Iteration 2  
> **App Name:** Tally *(working title)*  
> **Character:** Calm, grounded, high-craft stationery meets modern iOS—trustworthy with money without sterile banking blue or loud fintech neon.

---

## 1. Visual Principles

1. **Calm Over Urgent:** Reviewing money shouldn't trigger anxiety. Use soft terracotta (never harsh traffic-light red) only for items that genuinely need attention (`Needs Review`, `Possible Duplicate`).
2. **Evidence & Auditability First:** Every number has a quiet paper trail—subtle source tags (`Wallet`, `Alert`, `SMS`, `Email`, `Merged`) and monospace raw alert insets communicate transparency without cluttering the ledger.
3. **Flat Editorial Hierarchy:** Prefer subtle surface shifts and **1px warm hairline borders** over heavy drop shadows or glowing gradients.
4. **Numerals as Typography:** Large dollar totals use a classic **serif display** typeface (`New York`) for character and poise, while transaction list amounts use **tabular sans-serif** (`monospacedDigit()`) so columns align cleanly down the page.
5. **Short, Direct UI Copy:** Never add explanatory paragraphs when a crisp label, badge, or number works. Every SwiftUI view/component lives in its own file and ships with a working `#Preview`.

---

## 2. Color Tokens (Light & Warm Dark)

All semantic colors adapt automatically via Asset Catalog / `Color` dynamic providers so Warm Dark Mode keeps the same calm espresso/stationery character rather than flipping to harsh pure black.

| Token Name | Light Mode (Alabaster) | Warm Dark Mode (Espresso) | Usage |
| :--- | :---: | :---: | :--- |
| `tallyCanvas` | `#F7F4EE` | `#161715` | Main screen background |
| `tallySurface` | `#FBF9F5` | `#20221E` | Elevated cards, sheets, tab bar surface |
| `tallyInset` | `#F0ECE3` | `#292B26` | Raw bank alert monospace inset boxes |
| `tallyHairline` | `#E4DED3` | `#32352F` | 1px card strokes, list dividers |
| `tallyInkPrimary` | `#1F211E` | `#F2EFE9` | Headlines, totals, merchant names |
| `tallyInkSecondary` | `#6D6E68` | `#9C9D95` | Dates, metadata labels, raw alert text |
| `tallyInkTertiary` | `#97968E` | `#6E7068` | Small-caps headers, subtle hints |
| `tallySage` | `#4F6F5E` | `#84AA93` | Primary buttons, verified states, active progress bar |
| `tallySageTint` | `#E7EFE9` | `#222E27` | Pill backgrounds (`Auto-Verified`, `Dining`, `96% Match`) |
| `tallyTerracotta` | `#C06C52` | `#D9886C` | `Needs Review` dots, duplicate flags, soft warnings |
| `tallyTerracottaTint` | `#F7E8E2` | `#362520` | Duplicate alert banner background |
| `tallyRefund` | `#3E6B5C` | `#7DB49C` | Refunds / income credits (prefixed with `+$`) |

> **Accessibility rule:** Never rely on color alone. Pair `tallySage` / `tallyTerracotta` with explicit labels (`Verified`, `Review`, `Possible Duplicate`) or icons (`checkmark`, `arrow.triangle.merge`, `exclamationmark`). Target WCAG AA ≥ 4.5:1 contrast on body text and buttons in both modes.

---

## 3. Typography Scale

Uses **system-native** Apple typefaces so there are zero custom font licensing costs, instant loading, and seamless Dynamic Type scaling:

| Role | SwiftUI Style | Weight | Details |
| :--- | :--- | :--- | :--- |
| **Screen Title** (`December`, `Needs Review`) | `.largeTitle` `.serif` | `.regular` / `.medium` | Classic editorial presence |
| **Hero Monthly Total** (`$1,284.50`) | `40pt` `.serif` (scales with `@ScaledMetric`) | `.regular` | Slight negative tracking (`-0.5`), `.monospacedDigit()` |
| **Detail / Card Total** (`-$6.75`, `$42.18`) | `.title2` `.serif` | `.regular` | Clean focal point in Review / Detail cards |
| **Row Merchant Name** | `.body` (`.default`) | `.medium` | Crisp SF Pro readability |
| **Row Amount** | `.body` (`.default`) | `.medium` | `.monospacedDigit()` for tight vertical alignment |
| **Raw Alert Text** | `.footnote` `.monospaced` | `.regular` | Signals verbatim unmodified source evidence |
| **Section Header** (`TODAY`, `CAPTURED FROM`) | `.caption2` (`.default`) | `.semibold` | Uppercase, tracked (`+0.8pt`), `tallyInkTertiary` |
| **Pill / Source Tag** (`Wallet`, `Merged`, `••4821`) | `.caption2` (`.default`) | `.medium` | Compact, calm metadata |

---

## 4. Layout, Spacing & Elevation

- **Horizontal Screen Margin:** `20pt` (generous breathing room).
- **Card Padding:** `16pt` inner padding (`20pt` for hero summary & onboarding cards).
- **Corner Radii:**
  - Cards & Sheets: `16pt` continuous (`RoundedRectangle(cornerRadius: 16, style: .continuous)`).
  - Raw Alert Inset Box: `10pt` continuous.
  - Primary / Secondary Buttons: `12pt` continuous, minimum height `48pt`.
  - Source / Status Pills: Capsule (`999pt`).
- **Borders & Shadows:**
  - Standard cards: `1pt` `tallyHairline` stroke, **no drop shadow**.
  - Bottom sheets & floating overlays: subtle `1pt` `tallyHairline` + very soft ambient shadow (`color: .black.opacity(0.06), radius: 16, y: 6` in Light mode).
- **iOS 26 Compatibility Note:** Keep the tab bar crisp and native with frosted/subtle glass backing matching `tallySurface` so it blends harmoniously with iOS 26 chrome without fighting it.

---

## 5. Core Component Specs

### 5.1 `LedgerRow`
- **Left:** `36×36pt` rounded square or soft circle (`tallyInset`) containing a delicate SF Symbol category icon (`cup.and.saucer`, `cart`, `car`, `fork.knife`).
- **Center:** Cleaned merchant name (1 line, truncates tail) + quiet metadata row below: source pill (`Wallet`, `Alert`, `SMS`, `Email`, or `Merged`) and optional card suffix (`••4821`).
- **Right:** Signed tabular amount (`-$6.75` in `tallyInkPrimary`; `+$12.00` refund in `tallyRefund`). Subtle pending styling (`opacity 0.65` + tiny `"Pending"` label) when `isPending == true`.

### 5.2 `RawAlertInset`
- `tallyInset` background, `10pt` radius, `12pt` padding, `1pt` `tallyHairline`.
- Top tiny small-caps label: source + timestamp (`CHASE ALERT · 2:14 PM`).
- Body: verbatim raw text in `.footnote.monospaced`, `tallyInkPrimary` (or `tallyInkSecondary` in Filtered Out list).

### 5.3 `ReviewCard`
- Elevated `tallySurface` card with `tallyHairline` border.
- Shows `RawAlertInset` on top, delicate down arrow / `"Parsed On-Device"`, key-value rows (`Merchant`, `Amount` in serif, `Category` sage pill, `Card`), and full-width split action row: **Approve** (`tallySage` filled) + **Edit** (`tallyHairline` outlined).

### 5.4 `DuplicateCompareSheet`
- Bottom sheet presentation (`presentationDetents([.medium, .large])`) on `tallySurface`.
- Header: serif `"Possible Duplicate"` + sage pill (`"96% Match"`).
- Two stacked source cards linked by a subtle vertical hairline + small `arrow.triangle.merge` icon.
- Bottom CTAs: **Merge Into One** (`tallySage` filled) + **Keep Both** (`tallyHairline` outlined) — *explicitly fixes the Round 1 mockup label so the user always understands the action.*

### 5.5 `SourceStatusRow` (Connect Sources / Health)
- Status dot (`tallySage` = live, `tallyTerracotta` = paused/missing permissions, `tallyInkTertiary` = off/optional).
- Title + single-line status (`"Live · Last capture 4m ago"` or `"3 apps connected"`).
- Expandable active onboarding card highlights current step with a `tallySage` hairline border and a single primary CTA: **"Open Shortcuts →"**.

### 5.6 Quiet Tab Bar (5 Tabs — Left to Right)
1. **Ledger** (`list.bullet.rectangle`) — Home spending feed & totals.
2. **Review** (`tray`) — Needs Review inbox (shows small `tallyTerracotta` dot or count when > 0; serene empty state when 0).
3. **Budget** (`target`) — Placeholder for budgeting, category caps, and savings goals (`docs/pages/budget.md`).
4. **Insights** (`chart.line.uptrend.xyaxis`) — Placeholder for charts, graphs, on-device AI assistant, recurring trends, and deals/discounts (`docs/pages/insights.md`).
5. **Settings** (`gearshape`) — Capture sources, Shortcuts setup, Currency/FX, Filtered Out log, preferences, privacy, and export (`docs/pages/settings.md`).

---

## 6. Key Iteration Refinements (Round 1 → Round 2)

1. **Duplicate action clarity:** Replaced `"Keep Both | Dismiss"` from Round 1 with unambiguous **`Merge Into One` | `Keep Both`** inside a dedicated side-by-side comparison sheet.
2. **Inline review nudge on Home:** Added a quiet `"2 items need review →"` terracotta line right below the monthly total bar so users immediately notice uncertain captures without loud banners.
3. **Card last-4 visibility:** Added subtle `••4821` tags inside ledger metadata rows to reinforce multi-card accuracy at a glance.
4. **Complete accuracy flows designed:** Added **Connect Sources** (guided Shortcuts setup), **Transaction Detail** (merged 2-source audit trail + `Undo Merge`), and **Filtered Out** log (rescue false negatives).
5. **Warm Dark Mode validated:** Confirmed the palette shifts cleanly to espresso/charcoal (`#161715`) with warm ivory serif typography, preserving the calm editorial brand across both appearances.
