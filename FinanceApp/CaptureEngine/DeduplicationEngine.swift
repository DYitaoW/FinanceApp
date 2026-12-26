import Foundation

/// Lightweight Sendable snapshot of an existing Transaction used by DeduplicationEngine.
nonisolated struct ExistingTransactionSnapshot: Sendable {
    let id: UUID
    let amount: Decimal
    let currencyCode: String
    let direction: TransactionDirection
    let occurredAt: Date
    let rawMerchant: String
    let cleanMerchant: String
    let isPending: Bool
    let cardLast4: String?
    let cardAccountID: UUID?
    let categoryName: String?
    let sourceTypes: Set<CaptureSourceType>
}

/// Candidate details of the incoming event being scored against existing transactions.
nonisolated struct IncomingTransactionSnapshot: Sendable {
    let amount: Decimal
    let currencyCode: String
    let direction: TransactionDirection
    let occurredAt: Date
    let rawMerchant: String
    let cleanMerchant: String
    let isPending: Bool
    let cardLast4: String?
    let cardAccountID: UUID?
    let categoryName: String?
    let sourceType: CaptureSourceType
}

/// Decision returned by DeduplicationEngine.
nonisolated enum DedupDecision: Sendable {
    case distinct
    case autoMerge(targetID: UUID, score: Double, reason: String)
    case possibleDuplicate(targetID: UUID, score: Double, reviewReason: ReviewReason, detail: String)
}

/// Weighted scoring engine matching Wallet taps, bank pushes, SMS, email, and pending→posted alerts.
/// Follows the thresholds defined in `docs/03-ai-pipeline-and-dedup.md`.
nonisolated enum DeduplicationEngine {

    static func evaluate(
        incoming: IncomingTransactionSnapshot,
        against existing: [ExistingTransactionSnapshot]
    ) -> DedupDecision {
        var bestMatch: (snapshot: ExistingTransactionSnapshot, score: Double, specialReason: ReviewReason?, detail: String)?

        for candidate in existing {
            // Only compare matching financial directions.
            guard candidate.direction == incoming.direction else { continue }
            guard candidate.currencyCode.uppercased() == incoming.currencyCode.uppercased() else { continue }

            let timeDelta = abs(incoming.occurredAt.timeIntervalSince(candidate.occurredAt))
            guard timeDelta <= 7 * 24 * 3600 else { continue }

            // Check special restaurant tip / gas pump / hotel hold updates first.
            if let special = checkPendingAdjustment(incoming: incoming, candidate: candidate, timeDelta: timeDelta) {
                if bestMatch == nil || special.score > bestMatch!.score {
                    bestMatch = (candidate, special.score, special.reason, special.detail)
                }
                continue
            }

            // Standard candidate window: 4 days.
            guard timeDelta <= 4 * 24 * 3600 else { continue }

            var score = 0.0
            var reasons: [String] = []

            // 1. Exact amount & currency (+45)
            guard incoming.amount == candidate.amount else { continue }
            score += 45
            reasons.append("exact amount")

            // 2. Card account / last-4 (+20 / strong mismatch penalty -50)
            if let inAcct = incoming.cardAccountID, let exAcct = candidate.cardAccountID {
                if inAcct == exAcct {
                    score += 20
                    reasons.append("same card")
                } else {
                    score -= 50
                    reasons.append("different card")
                }
            } else if let inLast4 = incoming.cardLast4, let exLast4 = candidate.cardLast4 {
                if inLast4 == exLast4 {
                    score += 20
                    reasons.append("same ••\(inLast4)")
                } else {
                    score -= 50
                    reasons.append("different card ••\(inLast4) vs ••\(exLast4)")
                }
            }

            // 3. Merchant similarity (+20 scaled)
            let rawSim = MerchantNormalizer.similarity(incoming.rawMerchant, candidate.rawMerchant)
            let cleanSim = MerchantNormalizer.similarity(incoming.cleanMerchant, candidate.cleanMerchant)
            let sim = max(rawSim, cleanSim)
            if sim >= 0.8 {
                score += 20
                reasons.append("matching merchant")
            } else if sim >= 0.45 {
                score += 12
                reasons.append("similar merchant")
            }

            // 4. Timestamp proximity (+2 to +15)
            if timeDelta <= 600 {
                score += 15
                reasons.append("within 10m")
            } else if timeDelta <= 7200 {
                score += 10
                reasons.append("within 2h")
            } else if timeDelta <= 86400 {
                score += 5
            } else {
                score += 2
            }

            // 5. Pending -> Posted upgrade pair (+10)
            let isPendingUpgrade = candidate.isPending != incoming.isPending
            if isPendingUpgrade {
                score += 10
                reasons.append("pending→posted")
            }

            // 6. Guardrail against collapsing two genuine rapid identical taps from the same source.
            let sameSourceOnly = candidate.sourceTypes.count == 1 && candidate.sourceTypes.contains(incoming.sourceType)
            if sameSourceOnly && !isPendingUpgrade && timeDelta <= 120 {
                score -= 15
                reasons.append("same-source rapid repeat")
            }

            let detail = reasons.joined(separator: ", ")
            if bestMatch == nil || score > bestMatch!.score {
                bestMatch = (candidate, score, nil, detail)
            }
        }

        guard let best = bestMatch else {
            return .distinct
        }

        if let specialReason = best.specialReason {
            return .possibleDuplicate(
                targetID: best.snapshot.id,
                score: best.score,
                reviewReason: specialReason,
                detail: best.detail
            )
        }

        let isDifferentSource = !best.snapshot.sourceTypes.contains(incoming.sourceType)
        let isPendingUpgrade = best.snapshot.isPending != incoming.isPending

        if best.score >= 80 && (isDifferentSource || isPendingUpgrade) {
            return .autoMerge(targetID: best.snapshot.id, score: best.score, reason: best.detail)
        }

        if best.score >= 55 {
            return .possibleDuplicate(
                targetID: best.snapshot.id,
                score: best.score,
                reviewReason: .possibleDuplicate,
                detail: best.detail
            )
        }

        return .distinct
    }

    private static func checkPendingAdjustment(
        incoming: IncomingTransactionSnapshot,
        candidate: ExistingTransactionSnapshot,
        timeDelta: TimeInterval
    ) -> (score: Double, reason: ReviewReason, detail: String)? {
        // One must be pending and the other posted (finalized).
        guard candidate.isPending != incoming.isPending else { return nil }
        guard incoming.amount != candidate.amount else { return nil }

        // Require matching merchant similarity and no conflicting card.
        let sim = max(
            MerchantNormalizer.similarity(incoming.cleanMerchant, candidate.cleanMerchant),
            MerchantNormalizer.similarity(incoming.rawMerchant, candidate.rawMerchant)
        )
        guard sim >= 0.6 else { return nil }

        if let a = incoming.cardLast4, let b = candidate.cardLast4, a != b { return nil }
        if let a = incoming.cardAccountID, let b = candidate.cardAccountID, a != b { return nil }

        let pendingAmount = candidate.isPending ? candidate.amount : incoming.amount
        let postedAmount = candidate.isPending ? incoming.amount : candidate.amount
        guard pendingAmount > 0, postedAmount > 0 else { return nil }

        // Gas pump $1 verification hold or hotel pre-auth hold replaced by final amount within 7 days.
        if (pendingAmount == Decimal(1) || pendingAmount >= Decimal(100)) && timeDelta <= 7 * 24 * 3600 {
            return (70, .holdReplacement, "Pre-auth hold (\(pendingAmount)) may be replaced by \(postedAmount).")
        }

        // Restaurant tip update: posted is 1%–35% higher than pending within 5 days.
        if timeDelta <= 5 * 24 * 3600 && postedAmount > pendingAmount {
            let ratio = NSDecimalNumber(decimal: (postedAmount - pendingAmount) / pendingAmount).doubleValue
            let isDining = (candidate.categoryName ?? incoming.categoryName)?.lowercased().contains("dining") == true
            if ratio >= 0.01 && ratio <= 0.35 && (isDining || sim >= 0.85) {
                return (72, .pendingTipUpdate, "Posted amount \(postedAmount) may include a tip over \(pendingAmount).")
            }
        }

        return nil
    }
}
