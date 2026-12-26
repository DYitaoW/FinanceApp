import Foundation

/// Strips HTML tags, common entities, tracking URLs, and email footer boilerplate
/// while preserving amounts, merchants, card hints, and transaction wording.
nonisolated enum BoilerplateStripper {
    static func clean(_ input: String) -> String {
        var text = input

        // Replace common HTML block breaks with newlines before stripping tags.
        let breakPattern = try? NSRegularExpression(pattern: "(?i)<\\s*(br|/p|/div|/tr|/li)\\s*/?>")
        if let breakPattern {
            text = breakPattern.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: "\n"
            )
        }

        // Remove <style> and <script> blocks entirely.
        let scriptStyle = try? NSRegularExpression(pattern: "(?is)<(script|style)[^>]*>.*?</\\1>")
        if let scriptStyle {
            text = scriptStyle.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: " "
            )
        }

        // Strip remaining HTML tags.
        let htmlTags = try? NSRegularExpression(pattern: "<[^>]+>")
        if let htmlTags {
            text = htmlTags.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: " "
            )
        }

        // Decode common HTML entities.
        let entities: [(String, String)] = [
            ("&nbsp;", " "),
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'")
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }

        // Remove URLs (often long tracking links).
        let urls = try? NSRegularExpression(pattern: "https?://\\S+")
        if let urls {
            text = urls.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: " "
            )
        }

        // Trim everything after common email disclaimer / unsubscribe markers.
        let stopMarkers = [
            "unsubscribe",
            "manage your email preferences",
            "you are receiving this email because",
            "this is an automated message",
            "please do not reply to this email",
            "confidentiality notice:",
            "to stop receiving these alerts"
        ]
        let lines = text.components(separatedBy: .newlines)
        var keptLines: [String] = []
        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            let lower = trimmed.lowercased()
            if stopMarkers.contains(where: { lower.contains($0) }) {
                break
            }
            keptLines.append(trimmed)
        }

        let joined = keptLines.joined(separator: "\n")
        return collapseWhitespace(joined)
    }

    private static func collapseWhitespace(_ input: String) -> String {
        input
            .components(separatedBy: .newlines)
            .map { line in
                line
                    .split(whereSeparator: { $0.isWhitespace })
                    .joined(separator: " ")
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
