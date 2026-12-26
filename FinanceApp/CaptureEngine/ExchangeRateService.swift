import Foundation

/// Permanent conversion snapshot calculated once for a transaction.
/// Never recalculated on future days so past totals stay stable.
nonisolated struct ExchangeRateSnapshot: Sendable, Equatable {
    let convertedAmount: Decimal
    let convertedCurrencyCode: String
    /// How many units of `convertedCurrencyCode` equal 1 unit of the original currency.
    let ratePerUnit: Decimal
    /// Actual ISO date (`YYYY-MM-DD`) returned by Frankfurter.
    let rateDate: String
    /// True when the transaction lacked a verified date or historical lookup fell back to `latest`.
    let usedFallback: Bool
}

/// Fetches and caches anonymous public daily exchange-rate tables from Frankfurter (`api.frankfurter.dev`).
/// Privacy guarantee: fetches only `?from=<baseCurrency>` — never sends amounts, merchants, or user IDs.
actor ExchangeRateService {
    static let shared = ExchangeRateService()

    nonisolated struct FrankfurterResponse: Codable, Sendable {
        let base: String
        let date: String
        let rates: [String: Decimal]
    }

    private struct CachedTable: Codable, Sendable {
        let response: FrankfurterResponse
        let fetchedAt: Date
    }

    private var memoryCache: [String: CachedTable] = [:]
    private let cacheDefaultsKey = "app.fx.cachedTables.v1"
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
        if let data = UserDefaults.standard.data(forKey: cacheDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: CachedTable].self, from: data) {
            self.memoryCache = decoded
        }
    }

    /// Converts `amount` from `sourceCurrency` into `targetCurrency` using the transaction date's rate
    /// when verified, or the current day's (`latest`) rate if unavailable/unverified.
    func convert(
        amount: Decimal,
        from sourceCurrency: String,
        to targetCurrency: String,
        occurredAt: Date,
        hasVerifiedDate: Bool
    ) async -> ExchangeRateSnapshot? {
        let source = sourceCurrency.uppercased()
        let target = targetCurrency.uppercased()

        if source == target {
            return ExchangeRateSnapshot(
                convertedAmount: amount,
                convertedCurrencyCode: target,
                ratePerUnit: 1,
                rateDate: Self.isoDayString(from: occurredAt),
                usedFallback: false
            )
        }

        guard AppPreferences.autoConvertCurrencies else {
            return nil
        }

        let todayDay = Self.isoDayString(from: Date())
        let txDay = Self.isoDayString(from: occurredAt)
        let canUseHistorical = hasVerifiedDate && txDay <= todayDay

        // 1. Try the transaction date's historical rate table first.
        if canUseHistorical,
           let historical = await fetchTable(base: target, daySegment: txDay, isLatest: false),
           let snapshot = Self.computeSnapshot(amount: amount, from: source, table: historical, usedFallback: false) {
            return snapshot
        }

        // 2. Fallback to current day's (`latest`) rate table.
        if let latest = await fetchTable(base: target, daySegment: "latest", isLatest: true),
           let snapshot = Self.computeSnapshot(amount: amount, from: source, table: latest, usedFallback: true) {
            return snapshot
        }

        return nil
    }

    // MARK: - Network + Local Cache

    private func fetchTable(base: String, daySegment: String, isLatest: Bool) async -> FrankfurterResponse? {
        let cacheKey = "\(base)|\(daySegment)"

        if let cached = memoryCache[cacheKey] {
            if !isLatest {
                // Historical rate tables never change — keep cached permanently.
                return cached.response
            }
            // Refresh `latest` at most once every 12 hours.
            if Date().timeIntervalSince(cached.fetchedAt) < 12 * 3600 {
                return cached.response
            }
        }

        guard let url = URL(string: "https://api.frankfurter.dev/v1/\(daySegment)?from=\(base)") else {
            return memoryCache[cacheKey]?.response
        }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return memoryCache[cacheKey]?.response
            }
            let decoded = try JSONDecoder().decode(FrankfurterResponse.self, from: data)
            memoryCache[cacheKey] = CachedTable(response: decoded, fetchedAt: Date())
            persistCache()
            return decoded
        } catch {
            // Offline fallback: reuse last cached table if available.
            return memoryCache[cacheKey]?.response
        }
    }

    private func persistCache() {
        // Keep cache bounded (most recent 180 date tables).
        if memoryCache.count > 180 {
            let sorted = memoryCache.sorted { $0.value.fetchedAt > $1.value.fetchedAt }.prefix(180)
            memoryCache = Dictionary(uniqueKeysWithValues: sorted.map { ($0.key, $0.value) })
        }
        if let data = try? JSONEncoder().encode(memoryCache) {
            UserDefaults.standard.set(data, forKey: cacheDefaultsKey)
        }
    }

    // MARK: - Exact Decimal Math

    static func computeSnapshot(
        amount: Decimal,
        from source: String,
        table: FrankfurterResponse,
        usedFallback: Bool
    ) -> ExchangeRateSnapshot? {
        guard let inverseRate = table.rates[source], inverseRate > 0 else {
            return nil
        }

        // Frankfurter returns rates relative to `base` (target): 1 target = inverseRate source.
        // Therefore: converted = amount / inverseRate.
        let rawConverted = amount / inverseRate
        let roundedAmount = roundCurrency(rawConverted, currencyCode: table.base)
        let ratePerUnit = roundDecimal(Decimal(1) / inverseRate, scale: 6)

        return ExchangeRateSnapshot(
            convertedAmount: roundedAmount,
            convertedCurrencyCode: table.base.uppercased(),
            ratePerUnit: ratePerUnit,
            rateDate: table.date,
            usedFallback: usedFallback
        )
    }

    static func roundCurrency(_ value: Decimal, currencyCode: String) -> Decimal {
        let scale = currencyCode.uppercased() == "JPY" ? 0 : 2
        return roundDecimal(value, scale: scale)
    }

    private static func roundDecimal(_ value: Decimal, scale: Int) -> Decimal {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, scale, .plain)
        return output
    }

    static func isoDayString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
