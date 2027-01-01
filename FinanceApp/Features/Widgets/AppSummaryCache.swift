import Foundation
import SwiftData

/// Lightweight, 100% on-device precomputed summary cache stored in RAM and mirrored
/// atomically to `Application Support/Kandy/summary_cache_v1.json`.
///
/// Avoids recomputing cumulative series, spending-mix slices, top merchants, recurring
/// radar, and monthly hero totals on every launch or tab switch. Automatically invalidated
/// whenever any SwiftData save occurs (`ModelContext.didSave`) or `bumpVersion()` is called.
@MainActor
enum AppSummaryCache {
    nonisolated struct CachedInsightsPayload: Codable, Sendable {
        let dataVersion: Int
        let cachedAt: Date
        let summary: InsightsCalculations.PeriodSummary
        let overallBudget: Decimal
        let cumulativeSeries: [InsightsCalculations.DailyCumulativePoint]
        let cutoffBucket: Int
        let categorySlices: [InsightsCalculations.CategorySlice]
        let topMerchantsBySpend: [InsightsCalculations.MerchantStat]
        let topMerchantsByVisits: [InsightsCalculations.MerchantStat]
        let radarItems: [InsightsCalculations.RadarItem]
        let radarMonthlyEstimate: Decimal
        let cardRows: [CardAccountDetector.CardSpendRow]
    }

    nonisolated struct CachedLedgerSummary: Codable, Sendable {
        let dataVersion: Int
        let cachedAt: Date
        let total: Decimal
        let pendingFXCount: Int
        let todaySpent: Decimal
        let transactionCount: Int
    }

    private nonisolated struct DiskStore: Codable, Sendable {
        var insights: [String: CachedInsightsPayload] = [:]
        var ledger: [String: CachedLedgerSummary] = [:]
    }

    private static let versionDefaultsKey = "kandy.summaryCache.dataVersion"
    private static let maxInsightsEntries = 12
    private static let maxLedgerEntries = 18

    private static var store = DiskStore()
    private static var didStartObserver = false
    private static var didStartDiskLoad = false
    private static var saveToken: NSObjectProtocol?
    private static var pendingWriteTask: Task<Void, Never>?
    private static var observedContainer: ModelContainer?

    private nonisolated static let widgetRelevantEntities: Set<String> = [
        "Transaction",
        "BudgetRule",
        "SavingsGoal",
        "SavingsContribution",
        "RecurringExpense",
        "Trip",
        "ReviewItem",
        "Category"
    ]

    /// Monotonically incremented whenever SwiftData changes.
    static var currentDataVersion: Int {
        UserDefaults.standard.integer(forKey: versionDefaultsKey)
    }

    static func startObservingSaves(container: ModelContainer? = nil) {
        if let container {
            observedContainer = container
        }
        guard !didStartObserver else { return }
        didStartObserver = true
        loadFromDiskAsync()
        saveToken = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave,
            object: nil,
            queue: .main
        ) { notification in
            let shouldRefreshWidgets = containsWidgetRelevantChange(in: notification)
            Task { @MainActor in
                bumpVersion()
                if shouldRefreshWidgets, let container = observedContainer {
                    WidgetSnapshotStore.buildAndSave(container: container)
                    LocalAlertManager.scheduleEvaluation(container: container)
                }
            }
        }
    }

    private nonisolated static func containsWidgetRelevantChange(in notification: Notification) -> Bool {
        guard let userInfo = notification.userInfo else { return false }
        let keys = [
            ModelContext.NotificationKey.insertedIdentifiers.rawValue,
            ModelContext.NotificationKey.updatedIdentifiers.rawValue,
            ModelContext.NotificationKey.deletedIdentifiers.rawValue
        ]
        for key in keys {
            if let ids = userInfo[key] as? [PersistentIdentifier],
               ids.contains(where: { widgetRelevantEntities.contains($0.entityName) }) {
                return true
            }
        }
        return false
    }

    /// Reads the JSON cache off the main thread to avoid startup disk I/O hangs.
    private static func loadFromDiskAsync() {
        guard !didStartDiskLoad else { return }
        didStartDiskLoad = true
        Task.detached(priority: .userInitiated) {
            let loaded = readDiskStore()
            await MainActor.run {
                // Merge without clobbering any newer entries generated before disk load finished.
                for (key, value) in loaded.insights {
                    if let existing = store.insights[key], existing.cachedAt >= value.cachedAt {
                        continue
                    }
                    store.insights[key] = value
                }
                for (key, value) in loaded.ledger {
                    if let existing = store.ledger[key], existing.cachedAt >= value.cachedAt {
                        continue
                    }
                    store.ledger[key] = value
                }
            }
        }
    }

    static func bumpVersion() {
        let next = currentDataVersion + 1
        UserDefaults.standard.set(next, forKey: versionDefaultsKey)
    }

    // MARK: - Insights Cache

    static func loadInsights(key: String) -> CachedInsightsPayload? {
        store.insights[key]
    }

    static func saveInsights(_ payload: CachedInsightsPayload, for key: String) {
        store.insights[key] = payload
        if store.insights.count > maxInsightsEntries {
            let sorted = store.insights.sorted { $0.value.cachedAt < $1.value.cachedAt }
            for (oldKey, _) in sorted.prefix(store.insights.count - maxInsightsEntries) {
                store.insights.removeValue(forKey: oldKey)
            }
        }
        scheduleDiskFlush()
    }

    // MARK: - Ledger Hero Cache

    static func loadLedgerSummary(key: String) -> CachedLedgerSummary? {
        store.ledger[key]
    }

    static func saveLedgerSummary(_ payload: CachedLedgerSummary, for key: String) {
        store.ledger[key] = payload
        if store.ledger.count > maxLedgerEntries {
            let sorted = store.ledger.sorted { $0.value.cachedAt < $1.value.cachedAt }
            for (oldKey, _) in sorted.prefix(store.ledger.count - maxLedgerEntries) {
                store.ledger.removeValue(forKey: oldKey)
            }
        }
        scheduleDiskFlush()
    }

    // MARK: - Disk Persistence

    private nonisolated static var cacheURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("Kandy", isDirectory: true)
        return dir.appendingPathComponent("summary_cache_v1.json")
    }

    private nonisolated static func readDiskStore() -> DiskStore {
        guard let url = cacheURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(DiskStore.self, from: data) else {
            return DiskStore()
        }
        return decoded
    }

    private static func scheduleDiskFlush() {
        pendingWriteTask?.cancel()
        guard let encoded = try? JSONEncoder().encode(store) else { return }
        pendingWriteTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let url = cacheURL else { return }
            let dir = url.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? encoded.write(to: url, options: .atomic)
        }
    }
}
