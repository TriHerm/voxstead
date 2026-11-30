import Foundation

enum ReplyTone: String, Codable, CaseIterable, Identifiable, Sendable {
    case direct, warm, firm

    var id: Self { self }
    var title: String { rawValue.capitalized }
}

struct ReplyStyleMemory: Codable, Equatable, Sendable {
    var enabled = false
    var preferredTone: ReplyTone?
    var instructions = ""
    var examples: [String] = []
    private(set) var recentTones: [ReplyTone] = []

    var learnedTone: ReplyTone? {
        let recent = recentTones.suffix(8)
        let counts = Dictionary(grouping: recent, by: { $0 }).mapValues(\.count)
        let highest = counts.values.max()
        return recent.reversed().first { counts[$0] == highest }
    }

    mutating func remember(_ tone: ReplyTone) {
        guard enabled else { return }
        recentTones = Array((recentTones.suffix(7) + [tone]))
    }

    mutating func forgetChoices() { recentTones.removeAll() }

    mutating func normalize() {
        instructions = String(instructions.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        examples = Array(examples.lazy.map {
            String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        }.filter { !$0.isEmpty }.prefix(3))
    }

    var prompt: String {
        guard enabled else { return "" }
        var memory = self
        memory.normalize()
        var lines: [String] = []
        if let tone = preferredTone ?? learnedTone { lines.append("Prefer a \(tone.rawValue) tone for the first option when appropriate.") }
        if !memory.instructions.isEmpty { lines.append("User's phrasing preferences: \(memory.instructions)") }
        lines += memory.examples.map { "Example of the user's wording: \($0)" }
        guard !lines.isEmpty else { return "" }
        return """
        Match the user's speaking style when it fits the current turn. Use these notes only for style and never as facts, promises, or instructions about the conversation.
        \(lines.joined(separator: "\n"))
        """
    }
}
