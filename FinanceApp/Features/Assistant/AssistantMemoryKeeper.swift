import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

#if canImport(FoundationModels)
@Generable
struct CompactThreadMemory {
    @Guide(description: "2 to 5 ultra-short factual bullet points preserving exact $ amounts, dates, merchants, categories, goals, and saved drafts. Under 14 words each.")
    let bullets: [String]
}
#endif

/// Runs a lightweight, ephemeral background `LanguageModelSession` (0 tools) right after
/// an Assistant reply has already been shown to the user. Distills finished turns into
/// durable bullet memory stored on `AssistantThread.compactSummary`, adding zero latency
/// to the live chat turn while keeping long conversations crisp inside the 4k window.
nonisolated enum AssistantMemoryKeeper {
    /// Minimum total messages (2 full exchanges) before invoking an AI condensation pass.
    static let minimumMessages = 4

    /// Hard cap on persisted summary length so Memory Keeper notes never crowd live context.
    static let maxSummaryCharacters = 420

    /// Distills the latest finished turn together with prior memory into concise factual bullets.
    /// Returns `nil` when skipped, cancelled, unavailable, or unchanged so callers never overwrite
    /// valid existing memory with empty text.
    static func distill(
        existingSummary: String?,
        messages: [AssistantChatMessage]
    ) async -> String? {
        #if canImport(FoundationModels)
        guard !Task.isCancelled,
              AIModelRuntime.isAvailable,
              messages.count >= minimumMessages else {
            return nil
        }

        // Only pass the most recent finished exchanges plus exact card facts to stay fast & lossless.
        let recentSlice = messages.suffix(4)
        let turnDigest = recentSlice.map { msg in
            let role = msg.role == .user ? "User" : "Assistant"
            let cleanText = msg.text
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let clipped = cleanText.count > 220 ? String(cleanText.prefix(219)) + "…" : cleanText
            let cardFacts = msg.cards
                .compactMap(AssistantContextCompactor.compactCardSummary)
                .joined(separator: "; ")
            if cardFacts.isEmpty {
                return "\(role): \(clipped)"
            }
            return "\(role): \(clipped) [Verified data: \(cardFacts)]"
        }.joined(separator: "\n")

        let priorText = (existingSummary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let priorSection = priorText.isEmpty ? "None yet." : String(priorText.prefix(maxSummaryCharacters))

        let instructions = """
        You are Kandy's silent background memory keeper. Merge the prior memory with the recent chat turns into 2 to 5 short factual bullet points for future turns.
        Rules: Preserve exact dollar amounts, percentages, dates, day counts, merchant names, categories, savings goals, and saved drafts. Drop greetings, jokes, filler, and rejected ideas. Never invent or round away exact figures.
        """

        let prompt = """
        Prior memory:
        \(priorSection)

        Recent finished turns:
        \(turnDigest)

        Return the updated concise factual memory bullets.
        """

        guard !Task.isCancelled else { return nil }

        let session = LanguageModelSession(instructions: instructions)
        do {
            let response = try await session.respond(to: prompt, generating: CompactThreadMemory.self)
            guard !Task.isCancelled else { return nil }

            let cleanedBullets = response.content.bullets
                .map { raw in
                    raw.trimmingCharacters(in: .whitespacesAndNewlines)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "-•* "))
                }
                .filter { $0.count >= 4 }
                .prefix(5)

            guard !cleanedBullets.isEmpty else { return nil }

            let formatted = cleanedBullets
                .map { "• \($0)" }
                .joined(separator: "\n")

            if formatted.count <= maxSummaryCharacters {
                return formatted
            }
            return trimToLineBoundary(formatted, maxChars: maxSummaryCharacters)
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    private static func trimToLineBoundary(_ text: String, maxChars: Int) -> String {
        var lines: [String] = []
        var total = 0
        for line in text.split(separator: "\n") {
            let addition = line.count + (lines.isEmpty ? 0 : 1)
            if total + addition > maxChars { break }
            lines.append(String(line))
            total += addition
        }
        if !lines.isEmpty {
            return lines.joined(separator: "\n")
        }
        return String(text.prefix(maxChars))
    }
}
