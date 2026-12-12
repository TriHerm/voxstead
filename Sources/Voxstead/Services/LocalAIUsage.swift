import Foundation
import Observation

/// Providers can omit usage, particularly when streaming. Never estimate missing counts.
struct ResponseUsage: Sendable, Equatable {
    private(set) var input: Int?
    private(set) var output: Int?

    mutating func merge(_ value: Any?) {
        guard let counts = value as? [String: Any] else { return }
        func count(_ value: Any?) -> Int? {
            guard let n = value as? Int, (0...1_000_000_000).contains(n) else { return nil }
            return n
        }
        if let n = count(counts["input_tokens"] ?? counts["prompt_tokens"]) { input = n }
        if let n = count(counts["output_tokens"] ?? counts["completion_tokens"]) { output = n }
    }
}

struct UsageSummary: Codable, Equatable {
    let month: Date
    var completed = 0
    var reported = 0
    var input = 0
    var output = 0

    mutating func record(_ usage: ResponseUsage) {
        completed += 1
        guard let received = usage.input, let generated = usage.output else { return }
        reported += 1
        input += received
        output += generated
    }
}

/// Opt-in counters for one calendar month. No prompts, model names, endpoints or credentials.
@MainActor @Observable
final class LocalAIUsage {
    static let shared = LocalAIUsage()
    private let defaults: UserDefaults
    private let key = "localAIUsage.v1"
    private var summaries: [UUID: UsageSummary]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        summaries = defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode([UUID: UsageSummary].self, from: $0)
        } ?? [:]
    }

    func summary(for id: UUID, now: Date = .now) -> UsageSummary? {
        guard let summary = summaries[id] else { return nil }
        let month = Calendar.current.dateInterval(of: .month, for: now)?.start ?? now
        return summary.month == month ? summary : UsageSummary(month: month)
    }

    func setEnabled(_ enabled: Bool, for id: UUID, now: Date = .now) {
        if enabled {
            guard summaries[id] == nil else { return }
            summaries[id] = UsageSummary(month: Calendar.current.dateInterval(of: .month, for: now)?.start ?? now)
        } else {
            guard summaries.removeValue(forKey: id) != nil else { return }
        }
        save()
    }

    func record(_ usage: ResponseUsage, for id: UUID, now: Date = .now) {
        guard var summary = summary(for: id, now: now) else { return }
        summary.record(usage)
        summaries[id] = summary
        save()
    }

    private func save() {
        if summaries.isEmpty { defaults.removeObject(forKey: key) }
        else if let data = try? JSONEncoder().encode(summaries) { defaults.set(data, forKey: key) }
    }
}
