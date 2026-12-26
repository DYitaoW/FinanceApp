# 07 — Testing & Verification Plan

> **Goal:** Make sure capture, AI extraction, regex fallback, merchant cleanup, and deduplication are **quantifiably trustworthy** before investing heavily in UI polish.  
> **App Name:** **TBD** *(neutral placeholder used in test fixtures)*

---

## 1. Benchmark Corpus Format (`Tests/Corpus/`)

Build **120–150 anonymized JSON fixtures** split across four files so accuracy can be measured deterministically in CI/Xcode and re-run after every prompt, regex, or threshold change:

| Fixture File | Target Count | Coverage |
| :--- | :---: | :--- |
| `single_alerts.json` | 60+ | Chase, Amex, Capital One, Citi, BofA, Wells Fargo, Apple Wallet push, SMS, and multi-line Email receipts (with footers/URLs) |
| `wallet_payloads.json` | 20+ | Structured Apple Pay taps (retail, coffee, transit, foreign currency, long processor descriptors) |
| `negatives.json` | 30+ | OTP/2FA codes, sign-in alerts, statement-ready notices, cashback promos, balance summaries, payment-due reminders, declined attempts, **redacted lock-screen previews** |
| `dedup_pairs.json` | 25+ | True duplicates, pending→posted, restaurant tip adjustments, gas pump/hotel holds, SMS+Email pairs, and **must-not-merge** hard negatives (e.g., two identical `$4.50` taps 60s apart, same amount on two different cards) |

### Fixture Schema Example
```json
{
  "id": "chase_push_001",
  "sourceType": "notification",
  "sourceAppOrSender": "Chase",
  "title": "Transaction alert",
  "body": "You made a $42.18 transaction with SQ *RAMEN SHOP on card ending in 4821.",
  "receivedAt": "2026-12-25T19:14:00Z",
  "locale": "en_US",
  "expected": {
    "shouldPassPreFilter": true,
    "direction": "purchase",
    "isPending": false,
    "amount": "42.18",
    "currencyCode": "USD",
    "cleanMerchantContains": "Ramen Shop",
    "cardLast4": "4821",
    "expectedRoute": "autoVerified"
  }
}
```

> **Note:** Keep `amount` as a **JSON string** (`"42.18"`) in fixtures to assert exact `Decimal` equality without floating-point artifacts.

---

## 2. Automated Test Suites

### A. Deterministic Unit Tests *(Run in Simulator & CI — Instant)*
- **`PreFilterTests`:** Rejects OTP/2FA/promos/logins; passes all real purchases (including minimal alerts like `"Charged $12 at Uber"` and EU formats `"12,50 €"`). Verify **≤ 1% false negatives** on real purchase fixtures.
- **`BoilerplateStripperTests`:** Strips HTML remnants, unsubscribe footers, tracking URLs, and disclaimers without removing amounts, dates, or merchant names.
- **`MerchantNormalizerTests`:** Strips `SQ *`, `TST*`, `PAYPAL *`, `APLPAY `, `#1042`, city/state suffixes, preserves acronyms (`CVS`, `REI`, `IKEA`, `H&M`), and honors `MerchantAlias` overrides (`createdByUser == true` always wins).
- **`DecimalParserTests`:** Parses `$1,234.56`, `1.234,56 €`, `£9.99`, `¥1,200`, `CA$25.00`, and resolves bare `$` using `defaultCurrencyCode`. Rejects/flags mismatches between LLM `Double?` and verbatim raw text tokens.
- **`RegexFallbackTests`:** Validates on-device regex parser across `single_alerts.json` when Foundation Models is mocked as unavailable; verifies uncertain extractions route to `needsReview` rather than polluting `autoVerified`.
- **`DeduplicationTests`:** Verifies every pair in `dedup_pairs.json`:
  - Wallet tap + bank push 15s later → **auto-merge** (score ≥ 80).
  - Ambiguous match (score 55–79) → **Needs Review** (`possibleDuplicate`).
  - Pending `$50.00` dining + posted `$60.00` 2 days later → `pendingTipUpdate` review item.
  - Gas pump `$1.00` hold + posted `$48.32` → hold-replacement review item.
  - Same amount on **different known last-4 cards** → **never merge** (−50 penalty).
  - Two identical `$4.50` taps on same card ≤ 2 min apart → **do not auto-merge** blindly.
- **`ConcurrencyAndIdempotencyTests`:** Fires 15 concurrent `LogAlertTextIntent`-equivalent calls into `IngestionCoordinator` (including exact duplicate payloads and overlapping Wallet+Alert pairs) and asserts **zero lost events, zero crashes, and zero duplicate ledger rows**.
- **`SwiftDataCloudKitSchemaTests`:** Instantiates the schema cleanly with no `@Attribute(.unique)` constraints and checks inverse relationships + default/optional properties.

### B. On-Device AI Benchmark Suite *(Physical Apple Intelligence iPhone Required)*
Run manually in Xcode against `SystemLanguageModel.default` before every prompt change and major iOS beta/release:
- Score all `single_alerts.json`, `negatives.json`, and `wallet_payloads.json` fixtures.
- Print a concise scorecard comparing current run vs. Phase 1 exit targets:

| Metric | Phase 1 Pass Threshold |
| :--- | :---: |
| **Amount & Currency Exact Match (`Decimal`)** | **≥ 99%** |
| **Direction Classification** (`purchase` / `refund` / `cardPayment` / `declined` / `nonTransaction`) | **≥ 97%** |
| **Non-Transaction Rejection Precision** (no OTP/promo leaking into ledger) | **≥ 98%** |
| **False Negative Rate** (missed real purchases) | **≤ 1%** |
| **Duplicate Merge Precision** (no false merges of distinct purchases) | **≥ 98%** |
| **Merchant Cleanup Readability** (before user aliases) | **≥ 90%** |
| **Hallucination Catch Rate** (synthetic test where amount doesn't exist in text) | **100%** routed to `needsReview` |
| **Median On-Device Parse Latency** | **< 2.0s** per candidate alert |

---

## 3. Physical-Device Shortcuts & Integration Checklist

Run on a real iPhone on **iOS 26** and (if available) **iOS 27** before declaring Phase 1 complete:

- [ ] **Wallet `Transaction` trigger:** Tap Apple Pay at a real terminal → verify structured amount, currency, merchant, card name, and timestamp land in `RawCaptureEvent` + `Transaction`.
- [ ] **`Notification` trigger (iOS 27+):** Select 2+ bank apps + Apple Wallet + Gmail/Outlook in **one** automation (`Run Immediately`, `Notify When Run` off). Verify all fire into `LogAlertTextIntent`.
- [ ] **Gmail / Outlook preview truncation check:** Send test alerts with amount in subject vs. buried in body; confirm truncated alerts route safely to `needsReview` or get flagged instead of logging `$0` or garbage.
- [ ] **Apple Mail `Email` trigger (iOS 26+):** Turn **off** Mail push notifications; send a test bank receipt email → verify full body still fires into `LogAlertTextIntent` (noting fetch vs. push timing).
- [ ] **SMS `Message` trigger (iOS 26+):** Send a test bank-style SMS → verify extraction and routing.
- [ ] **Locked-screen & Face ID App Lock behavior:** Lock the phone with *"Show Previews: When Unlocked"* enabled on a bank app → verify whether Shortcuts receives full or redacted text, and confirm `CaptureHealth` warns cleanly if redacted.
- [ ] **Focus Mode / Scheduled Summary:** Deliver a test alert during Do Not Disturb / Scheduled Summary and record whether it triggers immediately or upon summary delivery.
- [ ] **Background kill / deferral recovery:** Verify a `.pending` `RawCaptureEvent` persisted during a simulated LLM busy/unavailable state finishes processing cleanly on next foreground launch.
- [ ] **Apple Intelligence disabled test:** Toggle Apple Intelligence **Off** on device → verify **local regex fallback** takes over seamlessly with zero network calls.
- [ ] **Historical FX Conversion (Frankfurter):** Tap **EUR Alert** in Sources (`18,50 €`) → confirm `LedgerView` totals it inside a single USD total, `LedgerRowView` shows the original `18,50 €` underneath, and `TransactionDetailView` shows `1 EUR = ... USD · <date>`. Confirm old transactions keep their snapshotted rate and do not shift across launches.
- [ ] **Offline / `Auto-convert` off:** Turn off `Auto-convert` or enable Airplane Mode → confirm foreign transactions stay marked `Pending FX` without crashing and backfill once back online.
- [ ] **Zero transaction data leakage:** Verify only `api.frankfurter.dev/v1/{date}?from=<base>` (or `/latest`) is ever requested — no amounts, merchants, or `to=` pairs sent.
- [ ] **Double-trigger dedup dogfooding:** Use Apple Pay on a card that *also* sends a bank push alert → verify Wallet + Alert merge automatically into **one** transaction with **2 linked `RawCaptureEvent` records** and working `Undo Merge`.
- [ ] **Export & Recovery:** Confirm CSV / JSON export produces valid, accurate totals matching the Ledger.

---

## 4. Phase 1 Go / No-Go Gate (Before Phase 2 UI Polish)
1. All automated unit tests pass in Xcode.
2. On-device AI benchmark meets **every** threshold in Section 2B.
3. All critical physical-device checklist items pass with zero lost captures across **1–2 weeks of real-world dogfooding** on personal cards.
4. No external network traffic observed during capture/parse cycles (verify via Xcode Network Instrument / Airplane Mode test).
