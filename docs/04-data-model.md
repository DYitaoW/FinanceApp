# 04 — Data Model (SwiftData)

> Designed for **auditability**, **accurate deduplication**, and smooth evolution into **Phase 2–4** (budgets, recurring payments, receipt/PDF import) without destructive schema migrations.

---

## 1. Entity Relationship Diagram

```mermaid
erDiagram
    TRANSACTION ||--o{ RAW_CAPTURE_EVENT : "evidenced by"
    CARD_ACCOUNT ||--o{ TRANSACTION : "charged to"
    CATEGORY ||--o{ TRANSACTION : "categorized as"
    MERCHANT_ALIAS ||--o{ TRANSACTION : "normalized via"
    CATEGORY ||--o{ MERCHANT_ALIAS : "default category"
    CATEGORY ||--o{ BUDGET_RULE : "Phase 2 cap"
    MERCHANT_ALIAS ||--o{ RECURRING_PATTERN : "Phase 3 detected"
    TRANSACTION ||--o{ REVIEW_ITEM : "may generate"

    TRANSACTION {
        UUID id PK
        Decimal amount
        String currencyCode
        String direction
        Date occurredAt
        String rawMerchant
        String cleanMerchant
        Bool isPending
        String verificationState
        Double confidenceScore
        String note
        Bool isExcludedFromTotals
        Bool hasVerifiedDate
        Decimal convertedAmount
        String convertedCurrencyCode
        Decimal exchangeRateUsed
        String exchangeRateDate
        Bool usedCurrentDayRateFallback
        Date createdAt
        Date updatedAt
    }

    RAW_CAPTURE_EVENT {
        UUID id PK
        String idempotencyKey "app-enforced"
        String sourceType
        String sourceAppOrSender
        String title
        String rawBody
        Decimal structuredAmount
        String structuredCurrency
        String structuredMerchant
        String structuredCardName
        Date receivedAt
        String processingStatus
        String filterReason
        String parserVersion
        UUID linkedTransactionID FK
    }

    CARD_ACCOUNT {
        UUID id PK
        String displayName
        String issuerName
        String last4
        String walletPassName
        String accountType
        Bool isHidden
    }

    MERCHANT_ALIAS {
        UUID id PK
        String normalizedPattern "app-enforced"
        String displayName
        Bool createdByUser
        Int matchCount
        Date lastUsedAt
    }

    CATEGORY {
        UUID id PK
        String name
        String symbolName
        String colorToken
        Bool isSystem
        Int sortOrder
    }

    REVIEW_ITEM {
        UUID id PK
        String reason
        UUID candidateDuplicateID FK
        Double duplicateScore
        String status
        Date createdAt
        Date resolvedAt
    }

    BUDGET_RULE {
        UUID id PK
        Decimal monthlyLimit
        String periodType
        Bool isEnabled
    }

    RECURRING_PATTERN {
        UUID id PK
        String cadence
        Decimal expectedAmount
        Date nextExpectedDate
        Bool isConfirmed
    }
```

---

## 2. Core SwiftData Entities

### `Transaction`
The single source of truth shown in the Ledger, Totals, and future Budgets/Charts.
- **`amount: Decimal`** — Always use `Decimal` (never `Double`) for currency math to avoid floating-point rounding drift (`0.1 + 0.2 != 0.3`).
- **`direction: TransactionDirection`** — `purchase`, `refund`, `cardPayment`, `transfer`, `income`, `declined`.
  - Only `purchase` counts toward spending totals (with `refund` optionally netted against the same category/month).
  - `cardPayment`, `transfer`, and `declined` stay viewable in history with `isExcludedFromTotals = true` by default so bill payoffs never double-count swipes.
- **`verificationState: VerificationState`:**
  - `autoVerified` — High confidence from structured Wallet data or verified LLM extraction.
  - `needsReview` — Queued in **Needs Review** inbox (excluded from finalized stats OR clearly marked "incl. pending review" based on user toggle).
  - `userConfirmed` — User tapped Confirm or edited fields (protected from auto-overwrite by later duplicate merges).
  - `mergedArchive` — Soft-archived if manually merged into another row (retains undo capability).
- **Relationship:** `sourceEvents: [RawCaptureEvent]` (`deleteRule: .nullify`) so every transaction links back to every raw signal that created or enriched it.

### `RawCaptureEvent`
An **immutable audit record** written immediately when any Shortcuts Intent (or future CSV / PDF / receipt import) fires.
- **`idempotencyKey: String`** — Hash of `(sourceType, sourceAppOrSender, normalizedBody, minuteBucket)` to ignore accidental duplicate Shortcut fires.
- **`processingStatus: ProcessingStatus`:** `pending`, `filteredOut`, `parsed`, `merged`, `needsReview`, `failed`, `ignoredByUser`.
- **`parserVersion: String`** — Stores e.g. `"fm-v1.0"` so future prompt/model improvements can re-parse `pending` or `failed` events cleanly.
- **Retention policy:** Keep linked events permanently with their `Transaction` (tiny plain-text footprint). Keep `filteredOut` events (OTP/promos) for **30 days** so users can rescue false negatives without bloating storage.

### `CardAccount`
Tracks cards loosely **without** needing bank account numbers:
- Matches incoming signals by `walletPassName` (from Wallet trigger) and/or `last4` (from bank alerts).
- Automatically suggested/created when a new card hint is seen; users can merge aliases (e.g., link `"Sapphire Preferred"` Wallet pass name with `"••4821"` from Chase alerts) so deduplication jumps immediately in accuracy!

### `MerchantAlias`
Local memory that makes the app smarter the longer you use it:
- Keyed on a normalized pattern (e.g., `"sq *blue btl"`, `"trader joe"`).
- Stores preferred `displayName` and default `Category`.
- `createdByUser: Bool` ensures user overrides are never overwritten by automatic normalization.

### `Category`
Pre-seeded calm, sensible defaults (editable in Phase 2):
- *Dining, Groceries, Coffee & Drinks, Transportation, Shopping, Entertainment, Health & Wellness, Travel, Bills & Utilities, Subscriptions, Personal Care, Income, Transfers & Payments, Other*.

### `ReviewItem`
Decouples inbox workflow state from `Transaction` so one transaction can track structured review context cleanly:
- `reason`: `verifyAmount`, `verifyDirection`, `possibleDuplicate`, `pendingTipUpdate`, `unknownCard`, `declinedCheck`, `lowConfidence`.
- `candidateDuplicateID` + `duplicateScore` for side-by-side Merge vs. Keep Both UI.

---

## 3. Transaction Lifecycle State Machine

```mermaid
stateDiagram-v2
    [*] --> RawPending: Intent writes event
    RawPending --> FilteredOut: Pre-filter rejects (OTP/promo)
    FilteredOut --> RawPending: User taps "This is a purchase"
    RawPending --> Failed: Model error / timeout
    Failed --> RawPending: Retry queue

    RawPending --> DedupCheck: Extracted & normalized
    DedupCheck --> AutoMerged: Score ≥ 80 (high confidence)
    DedupCheck --> NeedsReview: Score 55–79 OR low extraction confidence
    DedupCheck --> AutoVerified: Score < 55 AND high confidence

    NeedsReview --> UserConfirmed: User confirms / edits (saves alias)
    NeedsReview --> AutoMerged: User taps "Merge"
    NeedsReview --> Discarded: User taps "Not a purchase"

    AutoVerified --> UserConfirmed: User edits / confirms
    AutoMerged --> UserConfirmed: User reviews merged sources
```

---

## 4. Storage & Sync Notes

- **Default:** Local SwiftData store inside the App Group container (if we add Widgets/Share Sheet later, putting the SQLite store in the App Group from Day 1 avoids a painful migration later).
- **Optional Private CloudKit Sync (Locked — opt-in):**
  - Follow SwiftData `@Model` CloudKit compatibility rules from Day 1: all properties optional or have default values, no `@Attribute(.unique)` constraints (enforce `idempotencyKey` uniqueness in code instead), and explicit inverse relationships.
