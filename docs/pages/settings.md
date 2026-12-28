# Settings Page — Guide & Planned Organization

> **Status:** Redesigned grouped Settings hub with **Face ID / Passcode App Lock** (`AppLockManager` + `AppLockOverlayView`) and submenus: `CaptureSetupView`, `MerchantRulesView`, `DataBackupView` (local JSON backup/restore + CSV export, no iCloud yet), and `DeveloperToolsView`.  
> **Tab Position:** 4th tab (`Transactions` · `Budget` · `Insights` · **`Settings`**)  
> **Goal:** One calm, uncluttered home for **capture sources, setup, preferences, privacy, and data ownership**.

---

## Target Section Structure (As App Grows)

Keeping the top-level **Settings** screen clean means pushing detailed tools into sub-pages instead of stacking huge cards vertically:

### 1. Capture Sources & Setup
- **Guided Onboarding / Setup (`ConnectSourcesView`)** — step-by-step Shortcuts setup (Apple Pay `Transaction`, `Notification`, `Email`, `SMS`) + `Open Shortcuts →`.
- **Capture Health** — active dot, event counts, last-seen timestamp, hidden lock-screen preview warnings.
- **Filtered Out Log** *(sub-page)* — 30-day audit log of ignored OTP/promos with `Not spam?` rescue.

### 2. Accounts & Cleanup Rules
- **Linked Cards** *(sub-page)* — link Wallet pass names (`Sapphire Preferred`) with bank alert last-4s (`••4821`).
- **Merchant Rules & Categories** *(sub-page)* — edit/delete saved `MerchantAlias` cleanup rules and customize categories.

### 3. Currency & Preferences
- **Home Currency & Auto-Convert** (`CurrencySettingsCard`) — Frankfurter historical-date FX snapshot toggle + home currency picker.
- **Appearance** — System / Light (Alabaster) / Warm Dark (Espresso).
- **Default Start of Month** — e.g., 1st or custom payday cycle.

### 4. Privacy, Sync & Data
- **App Lock** — optional Face ID / Passcode (`LAContext`) + switcher blur.
- **iCloud Sync** — optional private CloudKit sync toggle (still zero developer servers).
- **Import / Export** — Phase 4 CSV/PDF statement import + **Export My Data (CSV / JSON)**.
- **Reset / Delete All Data** — clear local store cleanly.

### 5. Developer / Testing
- **Test Capture Simulator** *(move to a `Testing` sub-page for production)* — keep hidden or gated behind a debug/review toggle once ready for the App Store.
