# Enabling Kandy Widgets & Deep Links in Xcode

All shared widget models, Warm Editorial views, privacy mode (`Hide amounts on widgets`), deep-link handling (`kandy://...`), and snapshot syncing (`WidgetSnapshotStore`) are **already built and live inside `FinanceApp`**.

Preview all widget sizes anytime inside the app: **Settings → Widgets & Live Activities**.

## One-time 3-step Xcode setup (2 minutes)

1. **Add the Widget Extension target**
   - In Xcode: **File → New → Target → Widget Extension** → Name: `KandyWidgets` (uncheck *Include Configuration App Intent* for simplest setup).
   - Replace the generated bundle file with [KandyWidgetsBundle.swift](file:///Users/dylanwang/CSProjects/FinanceApp/KandyWidgets/KandyWidgetsBundle.swift).

2. **Enable App Groups on both targets**
   - Select `FinanceApp` target → **Signing & Capabilities → + Capability → App Groups** → add your real group ID (e.g., `group.com.yourname.kandy`).
   - Repeat for `KandyWidgets` using the **exact same App Group ID**.
   - Update `AppEnvironment.appGroupPlaceholder` in [AppEnvironment.swift](file:///Users/dylanwang/CSProjects/FinanceApp/FinanceApp/App/AppEnvironment.swift) to match.

3. **Add shared files to `KandyWidgets` Target Membership**
   - Select each file in Xcode File Inspector and check `KandyWidgets`:
     - `WidgetSnapshot.swift`
     - `WidgetPreviewCards.swift`
     - `AppTheme.swift`
     - `AppEnvironment.swift`
     - `BudgetCalculations.swift`
     - `DomainEnums.swift`
   - Under `FinanceApp` target → **Info → URL Types**, add URL scheme `kandy` so widget `+ Add` (`kandy://add`) and `Scan` (`kandy://scan`) links jump straight into those sheets.
