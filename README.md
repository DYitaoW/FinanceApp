# FinanceApp (Name TBD)

Privacy-first iPhone spending tracker built with **SwiftUI**, **SwiftData**, **App Intents**, and on-device **Apple Intelligence (`FoundationModels`)**.

- **Minimum OS:** iOS 27.0 (iPhone only, Portrait)
- **Swift:** Swift 6 (`SWIFT_APPROACHABLE_CONCURRENCY = YES`, default `MainActor` isolation)
- **Visual Direction:** Warm Editorial Finance (Direction B — Alabaster Light & Espresso Warm Dark)
- **Architecture:** Zero bank logins, zero developer servers, local regex fallback, optional private iCloud (CloudKit) sync

## Design & Planning Docs

- [01-product-spec.md](docs/01-product-spec.md)
- [02-architecture-and-capture.md](docs/02-architecture-and-capture.md)
- [03-ai-pipeline-and-dedup.md](docs/03-ai-pipeline-and-dedup.md)
- [04-data-model.md](docs/04-data-model.md)
- [05-implementation-plan.md](docs/05-implementation-plan.md)
- [06-design-system.md](docs/06-design-system.md)
- [07-testing-plan.md](docs/07-testing-plan.md)

Visual references are saved in `docs/` (`color-schema.jpg`, `ui-accuracy-flows.jpg`, `ui-home-merge-dark.jpg`, `ui-phase2-3-future.jpg`, `ui-welcome-phase4.jpg`).

## Remaining Manual Steps in Xcode

1. **Signing & Capabilities:** Replace the placeholder Bundle ID (`devplaceholder...`) with your real reverse-DNS placeholder until the final name is chosen.
2. **Capabilities (when ready):** Add **App Groups** (matching `AppEnvironment.appGroupPlaceholder` or your real group ID), **iCloud → CloudKit** (optional private sync), and **Background Modes → Background processing** (for `BGProcessingTask` pending-queue retries).
3. **Unit Test Target:** Add a `FinanceAppTests` target (**File → New → Target → Unit Testing Bundle**) to run the Phase 1 benchmark corpus in `Tests/Corpus/`.
