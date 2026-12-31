# Core ML Alert Direction Classifier (Future Reference)

> **Status:** Deferred until a larger corpus of real anonymized bank alerts is collected.  
> **Scope:** Narrow classification **only** (direction & transaction vs. non-transaction) — *not* amount/date/merchant extraction.

---

## 1. Why (and Why Not)

| Task | Use Core ML? | Why |
| --- | --- | --- |
| **Direction & alert intent** (`purchase`, `refund`, `cardPayment`, `transfer`, `income`, `declined`, `nonTransaction`) | **Yes (later)** | Tiny (~1–3 MB), `<5 ms` latency, minimal battery, **runs in the background** inside App Intents / Shortcuts (unlike `FoundationModels`), and works on devices without Apple Intelligence. |
| **Confidence pre-scoring** (*"is this a completed charge?"*) | **Yes (later)** | Helps prioritize `Needs Review` without brittle regex rules. |
| **Exact amount, currency, date, merchant extraction** | **No** | Standard classifiers cannot extract arbitrary values; NER taggers need thousands of bank-specific annotated alerts. Keep `DecimalParser` + `RegexExtractor` + `MerchantCatalog` + `FoundationModels` fallback. |

---

## 2. Target Labels

Align strictly with `TransactionDirection` in [DomainEnums.swift](file:///Users/dylanwang/CSProjects/FinanceApp/FinanceApp/Models/DomainEnums.swift):

- `purchase`
- `refund`
- `cardPayment`
- `transfer`
- `income`
- `declined`
- `nonTransaction` (OTPs, promos, marketing, login alerts, balance notices)

---

## 3. Dataset Strategy (Real + Synthetic Hybrid)

1. **Seed corpus:** Build from [Tests/Corpus/](file:///Users/dylanwang/CSProjects/FinanceApp/Tests/Corpus/) (`single_alerts.json`, `negatives.json`, `wallet_payloads.json`, `dedup_pairs.json`).
2. **Minimum useful size:** ~**50–100+ examples per label** (~400–700 total).
3. **Training split:** Combine synthetic bank-alert templates (Chase, Wells Fargo, Amex, Capital One, Citi, BofA, Discover, PayPal, Venmo, Cash App, Apple Card) **plus** real anonymized notifications collected while dogfooding.
4. **Validation / test split (golden rule):** Hold out **only real anonymized alerts** for testing so accuracy reflects real-world phrasing, truncation, and abbreviations (`AUTH`, `POS`, `ACH`, `DBT`).
5. **Scrub PII & mask brittle tokens before training:**
   - Replace dollar amounts with `<AMT>` (`$14.82` → `<AMT>`).
   - Replace card last-4 digits with `<LAST4>` (`4821` → `<LAST4>`).
   - Replace personal names/addresses/order IDs with generic tokens.
   - This forces the model to learn *intent and sentence structure*, not `"$350 = cardPayment"`.

### CSV Schema Example

```csv
text,label
"Wells Fargo: <AMT> purchase at <MERCHANT> with card <LAST4>",purchase
"Chase: You received a <AMT> refund from <MERCHANT>",refund
"Amex: Thank you for your payment of <AMT>",cardPayment
"Citi: Your purchase of <AMT> at <MERCHANT> was declined",declined
"Capital One: Your verification code is <CODE>",nonTransaction
"BofA: Save 20% with BankAmeriDeals this weekend",nonTransaction
```

---

## 4. Training with Create ML (macOS)

Two easy local options:
- **GUI:** Open **Create ML** → *Text Classification* → drop in `alerts_train.csv` and `alerts_test.csv` → choose **Transfer Learning** (or **Maximum Entropy** for `<500` rows) → click **Train**.
- **Swift script (macOS CLI):**

```swift
import CreateML
import Foundation

let trainURL = URL(fileURLWithPath: "alerts_train.csv")
let testURL = URL(fileURLWithPath: "alerts_test.csv")

let trainingData = try MLDataTable(contentsOf: trainURL)
let testingData = try MLDataTable(contentsOf: testURL)

let params = MLTextClassifier.ModelParameters(
    algorithm: .maxEnt(revision: nil) // switch to .transferLearning(.dynamicEmbedding, revision: nil) at 500+ rows
)

let classifier = try MLTextClassifier(
    trainingData: trainingData,
    textColumn: "text",
    labelColumn: "label",
    parameters: params
)

let metrics = classifier.evaluation(on: testingData, textColumn: "text", labelColumn: "label")
print("Evaluation accuracy: \(1.0 - metrics.classificationError)")

try classifier.write(to: URL(fileURLWithPath: "AlertDirectionClassifier.mlmodel"))
```

---

## 5. Runtime Integration in Kandy

1. Drop `AlertDirectionClassifier.mlmodel` into `FinanceApp/CaptureEngine/`.
2. Load via `NaturalLanguage.NLModel` inside a small `nonisolated enum AlertDirectionMLClassifier`:
   ```swift
   let hypotheses = model.predictedLabelHypotheses(for: maskedText, maximumCount: 2)
   ```
3. **Never drop alerts silently:**
   - High probability + agreement with `RegexExtractor` → boosts background confidence.
   - Disagreement or low probability (`< 0.75`) → routes to **Needs Review** (and defers `FoundationModels` double-check until the app is `.active`).
4. **Feedback loop (local only):** Whenever an alert lands in **Needs Review** or gets corrected during dogfooding, copy the anonymized raw text into `Tests/Corpus/`, label it, and retrain in seconds. No user data ever leaves the device.
