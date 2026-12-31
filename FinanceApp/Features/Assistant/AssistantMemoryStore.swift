import Foundation
import SwiftUI

/// Lightweight, 100% on-device short-term memory storing up to 6 concise user preferences
/// or personal goals (e.g., "Keeping Dining under $200/mo") injected compactly into prompts.
nonisolated enum AssistantMemoryStore {
    private static let storageKey = "kandy.assistant.memory.v1"
    static let maxNotes = 6
    static let maxNoteLength = 80

    static func load() -> [String] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let notes = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return notes
    }

    static func save(_ notes: [String]) {
        let trimmed = Array(notes.prefix(maxNotes))
        guard let data = try? JSONEncoder().encode(trimmed) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    @discardableResult
    static func add(_ rawNote: String) -> String? {
        let cleaned = clean(rawNote)
        guard !cleaned.isEmpty else { return nil }
        var current = load()
        current.removeAll { $0.caseInsensitiveCompare(cleaned) == .orderedSame }
        current.insert(cleaned, at: 0)
        save(current)
        return cleaned
    }

    static func remove(at index: Int) {
        var current = load()
        guard current.indices.contains(index) else { return }
        current.remove(at: index)
        save(current)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    /// Detects explicit short-term memory cues in natural user messages.
    static func extractNote(from message: String) -> String? {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let triggers = [
            "remember that ",
            "remember: ",
            "remember ",
            "keep in mind that ",
            "keep in mind ",
            "my goal is to ",
            "my goal is ",
            "i'm trying to ",
            "i am trying to ",
            "please note that ",
            "call me "
        ]
        for trigger in triggers where lower.hasPrefix(trigger) {
            let startIdx = trimmed.index(trimmed.startIndex, offsetBy: trigger.count)
            let body = String(trimmed[startIdx...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard body.count >= 3 else { return nil }
            if trigger == "call me " {
                return clean("User prefers to be called \(body)")
            }
            return clean(body)
        }
        return nil
    }

    static func promptBlock() -> String {
        let notes = load()
        guard !notes.isEmpty else { return "" }
        let bullets = notes.map { "- \($0)" }.joined(separator: "\n")
        return "User memory (keep in mind naturally):\n\(bullets)\n"
    }

    private static func clean(_ text: String) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if collapsed.count <= maxNoteLength { return collapsed }
        return String(collapsed.prefix(maxNoteLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Compact Warm Editorial sheet to inspect, add, or remove Kandy's local memory notes.
struct AssistantMemorySheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var notes: [String] = AssistantMemoryStore.load()
    @State private var draft: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Short-term notes Kandy keeps locally on this device to personalize replies and check-ins. Zero cloud sync.")
                        .font(.caption)
                        .foregroundStyle(AppColor.inkSecondary)

                    HStack(spacing: 8) {
                        TextField("Add a note (e.g., Dining under $200)", text: $draft)
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                            .submitLabel(.done)
                            .onSubmit { addDraft() }

                        Button("Add") {
                            addDraft()
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(AppColor.sage, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if notes.isEmpty {
                        Text("No notes yet. You can also just say \"Remember that I'm saving for a bike\" in chat.")
                            .font(.footnote)
                            .foregroundStyle(AppColor.inkTertiary)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                            )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(notes.enumerated()), id: \.offset) { idx, note in
                                HStack(spacing: 10) {
                                    Text(note)
                                        .font(.subheadline)
                                        .foregroundStyle(AppColor.inkPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Button {
                                        AssistantMemoryStore.remove(at: idx)
                                        notes = AssistantMemoryStore.load()
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.footnote)
                                            .foregroundStyle(AppColor.inkTertiary)
                                            .frame(width: 30, height: 30)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                if idx < notes.count - 1 {
                                    Divider().overlay(AppColor.hairline)
                                }
                            }
                        }
                        .background(AppColor.surface, in: RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppMetrics.cardRadius, style: .continuous)
                                .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
                        )
                    }
                }
                .padding(AppMetrics.screenMargin)
            }
            .background(AppColor.canvas)
            .navigationTitle("Kandy Memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(AppColor.sage)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationBackground(AppColor.canvas)
    }

    private func addDraft() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        AssistantMemoryStore.add(trimmed)
        notes = AssistantMemoryStore.load()
        draft = ""
    }
}

#Preview("Light") {
    AssistantMemorySheet()
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    AssistantMemorySheet()
        .preferredColorScheme(.dark)
}
