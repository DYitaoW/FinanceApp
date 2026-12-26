# 03 — AI Extraction Pipeline, Merchant Cleanup & Deduplication

> **Goal:** Turn messy, inconsistent bank alerts into trustworthy, clean, duplicate-free transactions—**on-device**, with full auditability when uncertain.  
> **Implementation note:** Currently running `RegexExtractor` (`regex-v1.0`) behind the `TransactionExtracting` protocol so collection, deduplication, and aggregation are proven first. `FoundationModels` drops in later as an implementation of the same protocol without changing storage or dedup.

---

## 1. Pipeline Stages

```text
Raw Text / Payload
   │
   ▼
[1] Idempotency Check          ── duplicate raw payload? ──► Ignore
   │
   ▼
[2] Boilerplate Stripper       ── trim email footers, URLs, unsubscribe text
   │
   ▼
[3] Deterministic Pre-Filter   ── OTP / login / promo? ───► Filtered Out Log
   │                              (zero LLM cost)
   ▼
[4] Structured Extraction      ── Foundation Models (@Generable)
   │                              (skipped for Wallet structured fields)
   ▼
[5] Sanity & Validation Rules  ── invalid amount / missing direction / low score
   │
   ▼
[6] Merchant Normalizer        ── strip SQ *, TST*, store #, check MerchantAlias
   │
   ▼
[7] Deduplication Engine       ── match recent transactions across all sources
   │                              ├── High-confidence match → Auto-merge into existing tx
   │                              ├── Ambiguous match       → Needs Review (Merge vs Keep Both)
   │                              └── No match              → Continue
   ▼
[8] Confidence Router          ── High confidence  → Ledger (Auto-Verified)
                                  Low/medium conf  → Needs Review Inbox
```

---

## 2. Stage 3: Deterministic Pre-Filter

Running an LLM on every incoming text or email drains battery and increases false positives. Before calling Foundation Models, run a fast (<1 ms) rule-based filter:

**Immediate Reject Patterns (saved to Filtered Out log for audit):**
- Contains OTP/2FA keywords *and* no currency/amount context: `"verification code"`, `"one-time password"`, `"passcode"`, `"security code"`, `"do not share this code"`, `"sign-in attempt"`.
- Pure login/account alerts: `"new device signed in"`, `"password changed"`, `"statement is ready"` (unless paired with balance/payment wording users opt to see).
- Marketing promos: `"earn 5x points"`, `"pre-approved"`, `"limited time offer"`, `"unsubscribe"`.

**Candidate Pass Criteria (must match at least one):**
- Comes from the **Wallet `Transaction` trigger** (always passes).
- Contains a currency symbol (`$`, `€`, `£`, `¥`, `CA$`, etc.) or ISO currency code (`USD`, `EUR`, `GBP`, etc.) adjacent to a decimal/integer amount.
- Contains strong transaction verbs: `charged`, `spent`, `purchase`, `transaction`, `approved`, `authorized`, `declined`, `refund`, `credit`, `deposit`, `withdrawn`, `sent`, `received`, `paid`, `order total`.

> **Design rule:** Tune the pre-filter for **high recall** (don't miss real purchases). Let Stage 4 (LLM) make the finer judgment call on edge cases like *"Your balance is $1,240.00"* vs. *"You spent $12.40"*.

---

## 3. Stage 4: On-Device Extraction with Foundation Models

Using Apple's **Foundation Models framework** (`FoundationModels`) with **Guided Generation** guarantees the output matches a typed Swift schema—zero brittle JSON parsing.

### Proposed `@Generable` Schema

```swift
import FoundationModels

@Generable
enum TransactionDirection: String {
    case purchase      // money spent / card charged
    case refund        // merchant refund / return credit
    case cardPayment   // paying off credit card bill (avoid double counting!)
    case transfer      // internal bank transfer / Zelle / Venmo move
    case income        // paycheck / deposit received
    case declined      // attempted charge that did NOT go through
    case nonTransaction // promo, balance summary, reminder, OTP, etc.
}

@Generable
struct ExtractedTransaction {
    @Guide(description: "Classify whether this message represents an actual financial event.")
    let direction: TransactionDirection

    @Guide(description: "True if this is a pending/pre-authorization hold rather than a final posted charge.")
    let isPending: Bool

    @Guide(description: "Absolute numeric amount of the specific transaction, ignoring account balances or credit limits. Null if unclear.")
    let amount: Double?

    @Guide(description: "3-letter ISO currency code such as USD, EUR, GBP. Default to USD only if $ appears with no other country hint.")
    let currencyCode: String?

    @Guide(description: "Exact merchant text as written in the alert.")
    let rawMerchant: String?

    @Guide(description: "Clean, human-readable merchant brand name with payment prefixes like SQ *, TST*, PAYPAL *, and store numbers removed.")
    let cleanMerchant: String?

    @Guide(description: "Last 4 digits or short name of the card/account mentioned, if present.")
    let cardHint: String?

    @Guide(description: "Best-fit spending category from the supported list.")
    let suggestedCategory: String?

    @Guide(description: "Short reason explaining why this was classified this way or noting ambiguity.")
    let reasoning: String
}
```

### Handling Model Nuances
- **Ignore balances & limits:** Bank texts often say *"Spent $18.40 at Target. Remaining balance: $2,410.12."* The system prompt + `@Guide` description explicitly anchor on the *transaction* amount, and Stage 5 cross-checks against regex-extracted currency amounts in the raw text.
- **Declined charges:** Classify as `.declined` and do **not** add to spending totals (log separately so users aren't confused if they see it in their history).
- **Credit card payments:** Classify as `.cardPayment` so paying off your Chase bill from your checking account doesn't double-count spending already logged per swipe.
- **Cross-check safeguard & exact `Decimal` conversion:** Always convert `extracted.amount` (`Double?` from `@Generable`) into `Decimal` by matching and parsing the **verbatim numeric token from the raw text** (supporting both `1,234.56` and EU `1.234,56` formats). If the extracted amount does not match any amount token in the raw text (hallucination check!), downgrade confidence immediately and send to **Needs Review**. Never persist raw binary `Double` directly into `Transaction.amount`.
- **Ambiguous `$` currency:** Resolve bare `$` using the user's configured `defaultCurrencyCode` (defaulting to device locale currency, e.g., `USD`, `CAD`, `AUD`), unless the alert explicitly specifies another ISO code or prefix (`CA$`, `A$`, `MX$`).
- **Privacy guarantee:** Always use `SystemLanguageModel.default` (on-device). Never call external LLM APIs or opt into cloud inference.

---

## 4. Stage 6: Merchant Cleanup & Alias Memory

Clean merchant names make the ledger feel polished and improve deduplication & recurring detection later:

1. **Deterministic Prefix / Noise Stripping:**
   - Strip payment processor prefixes: `SQ *`, `TST*`, `PAYPAL *`, `SP *`, `STRIPE*`, `APLPAY `, `POS PURCHASE `, `DEBIT CARD PURCHASE `.
   - Trim trailing location codes, phone numbers, and store IDs: `#1042`, `SAN FRANCISCO CA`, `800-555-0199`, dates embedded in bank descriptors.
   - Normalize casing (`BLUE BOTTLE COFFEE` → `Blue Bottle Coffee`, preserving known acronyms like `CVS`, `REI`, `IKEA`, `H&M`).
2. **Local `MerchantAlias` Lookup (Highest Priority):**
   - Before using the LLM's cleaned name or category, check `MerchantAlias` for a match on the normalized descriptor pattern.
   - Whenever the user edits a merchant name or category in the app, prompt or silently save an alias rule (*"Always clean `SQ *BLUE BTL` → `Blue Bottle Coffee` · Coffee"*).
3. **Curated Merchant Catalog & Word-Boundary Rules (`MerchantCatalog.json` + `MerchantCategorizer.swift`):**
   - Priority order: User `MerchantAlias` → Curated US/international brand catalog (longest/most-specific pattern first, e.g., `uber eats` > `uber`, `costco gas` > `costco`) → Word-boundary keyword rules (`(?:^|\s)pattern(?:$|\s)` so `"tea"` never matches `"Steam"` or `"Steakhouse"`).
   - Punctuation (`*`, `_`, `.`, `-`, `/`) normalizes to spaces before matching so descriptors like `WL*STEAM_PURCHASE` resolve cleanly to `Steam` · `Entertainment`.
4. **Layer 4 On-Device AI Fallback (`FoundationModelCategorizer.swift`):**
   - Only invoked when user `MerchantAlias`, `MerchantCatalog`, and word-boundary keyword rules all return `"Other"`.
   - Uses `SystemLanguageModel.default` with `@Generable` (`cleanMerchant` + `SuggestedCategory` enum); gracefully returns `nil` when Apple Intelligence is off/unsupported.
   - Caches result locally as `MerchantAlias(createdByUser: false, isAISuggested: true)` so repeat visits skip inference, **flags `Transaction.isCategoryAISuggested = true`**, routes to **Needs Review** (`aiCategoryCheck`), and renders a terracotta **`sparkles`** badge across Ledger, Review, and Detail until the user approves or edits once.

---

## 5. Stage 7: Deduplication Engine

This is the single most critical piece for **accuracy** when users combine Wallet taps + Bank push alerts + SMS/Email.

### Candidate Window
Compare a new event against existing transactions within:
- **Same day / ±15 minutes** for live tap vs. instant bank push alert.
- **±4 days** for **pending → posted** updates or delayed email receipts.
- **±1 day** for restaurant/tip adjustments (where final posted amount differs from initial pre-auth).

### Weighted Match Scoring (0–100)

| Signal | Points | Notes |
| :--- | :---: | :--- |
| **Exact amount + currency match** | +45 | Required for auto-merge (except pending→posted tip cases) |
| **Same account / card last-4** | +20 | Strong confirmation; *different* known last-4 cards **penalize −50** (prevents merging two real coffees on different cards!) |
| **Merchant similarity** (token/fuzzy match after cleanup) | +20 | e.g., `"SQ *BLUE BOTTLE"` ≈ `"Blue Bottle Coffee"` |
| **Close timestamp** (≤ 10 min: +15, ≤ 2 hr: +10, ≤ 24 hr: +5, ≤ 4 days: +2) | +2 to +15 | Instant push vs. Wallet tap is usually < 60 seconds |
| **Pending → Posted upgrade pair** | +10 | One is `isPending == true`, other is `false` |
| **Same `sourceType` with distinct alerts ≤ 2 min apart** | −15 | Guardrail: two identical $4.50 vending machine taps on the same card 60s apart shouldn't blindly collapse! |

### Decision Thresholds
- **Score ≥ 80 (and different source or pending→posted):** **Auto-merge** into the existing `Transaction`. Append the new `RawCaptureEvent` to its `sourceEvents` array so the user can inspect both sources.
  - *Merge field priority:* `Wallet` / `Posted Bank Alert` > `SMS` / `Email` > `Pending Alert`. Keep the most complete card info and finalized amount.
- **Score 55–79:** Flag as **Possible Duplicate** in **Needs Review** with a side-by-side comparison (*Merge* vs. *Keep Both*).
- **Score < 55:** Treat as a distinct new `Transaction`.

### Pre-Auth Holds & Restaurant Tip Edge Case (Special Cases)
- **Restaurant tip adjustment:** If an existing `isPending` dining/restaurant charge matches a new posted charge (same card, same merchant, posted amount is 1%–35% higher than pending, within 5 days), flag as a **Tip / Final Amount Update** candidate in **Needs Review**.
- **Gas pump / hotel pre-auth holds:** Flag small verification holds (`$1.00`) or large lodging/rental pre-auths replaced by a different final posted amount from the same merchant/card within 7 days as **Hold Replaced?** in **Needs Review** (never silently double-count both).

---

## 6. Stage 8: Confidence Routing

A transaction lands directly in **Auto-Verified** only when ALL of the following hold:
- `direction` is clearly `.purchase`, `.refund`, or `.income`.
- `amount != nil` and **verified to exist verbatim** in raw text (or came directly from Wallet structured data).
- No ambiguous duplicate match (score not in 55–79).
- Not a suspicious tip/pending delta.

Otherwise, it enters **Needs Review** with a single clear badge explaining *why* (`Verify Amount`, `Possible Duplicate`, `Confirm Category`, `Final Tip Update`, or `Declined?`).

---

## 7. Fallback & Sync Decisions (Locked)

- **Local Regex Fallback (Locked):** When `SystemLanguageModel.default` is unavailable or disabled on the user's iPhone, Tally falls back to deterministic on-device regex templates covering common bank alert formats (`$XX.XX`, merchant after `"at "`, card last-4). Lower-confidence regex matches automatically route to **Needs Review** so accuracy stays protected.
- **Optional Private CloudKit Sync (Locked):** Local-first SwiftData store; users can opt into syncing via their own private iCloud container (zero app login, zero developer servers).
- **FinanceKit (Excluded):** Not included—Apple Card, Apple Cash, and Apple Savings are covered through the unified Wallet `Transaction` + `Notification`/`Email` triggers.
