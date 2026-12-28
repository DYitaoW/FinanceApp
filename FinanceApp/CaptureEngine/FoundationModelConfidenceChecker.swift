import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Result from the on-device Apple Intelligence extraction confidence double-check.
nonisolated struct AIConfidenceCheckResult: Sendable, Equatable {
    let score: Double
    let reason: String
}

/// Optional on-device confidence verifier using Apple Intelligence (`FoundationModels`).
/// Evaluates whether the deterministically extracted amount, currency, merchant, and
/// direction accurately reflect the raw alert text. Callers compare this score with
/// `RegexExtractor`'s confidence and keep the lower of the two.
///
/// Zero cloud calls; gracefully returns `nil` when Apple Intelligence is disabled,
/// unsupported, or fails.
nonisolated enum FoundationModelConfidenceChecker {

    #if canImport(FoundationModels)
    @Generable
    struct ConfidenceAssessment {
        @Guide(description: "Integer score from 0 to 100 for how confident you are that the extracted amount, currency, merchant, and transaction type accurately represent a real single financial event in the alert.")
        let confidencePercent: Int

        @Guide(description: "Short reason under 15 words if confidence is below 80; otherwise 'Looks accurate'.")
        let reason: String
    }
    #endif

    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability {
            return true
        }
        return false
        #else
        return false
        #endif
    }

    static func verify(
        cleanedText: String,
        amount: Decimal,
        currencyCode: String,
        merchant: String,
        direction: TransactionDirection,
        isPending: Bool
    ) async -> AIConfidenceCheckResult? {
        #if canImport(FoundationModels)
        guard isAvailable else { return nil }

        let snippet = String(cleanedText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
        guard !snippet.isEmpty else { return nil }

        let session = LanguageModelSession(
            instructions: """
            You are a strict financial alert verification checker.
            Given a raw alert text and fields extracted by a regex parser, score 0–100 how accurately the extracted fields represent a real single financial transaction.
            Lower the score (below 80) if:
            - The extracted amount looks like a balance, credit limit, points, order ID, or wrong number instead of the transaction total.
            - The merchant looks like boilerplate, a bank name, or a truncated/wrong phrase.
            - The transaction direction (purchase, refund, income, transfer, payment, declined) does not match the wording.
            - The alert looks promotional, informational, or ambiguous.
            Give 85–100 only when every extracted field clearly matches the alert wording.
            """
        )

        let prompt = """
        Alert: \(snippet)
        Extracted:
        - Amount: \(currencyCode.uppercased()) \(amount)
        - Merchant: \(merchant)
        - Type: \(direction.displayName)\(isPending ? " (Pending)" : "")
        """

        do {
            let response = try await session.respond(
                to: prompt,
                generating: ConfidenceAssessment.self
            )
            let clamped = max(0, min(100, response.content.confidencePercent))
            let reason = response.content.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            return AIConfidenceCheckResult(
                score: Double(clamped) / 100.0,
                reason: reason.isEmpty ? "Flagged by AI double-check." : reason
            )
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }
}
