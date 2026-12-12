import Foundation
import Testing
@testable import Voxstead

struct UsageTests {
    @Test @MainActor func localCountersRequireOptInAndSeparateProfilesAndMonths() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let log = LocalAIUsage(defaults: defaults)
        let first = UUID(), other = UUID()
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        var counts = ResponseUsage()
        counts.merge(["prompt_tokens": 43, "completion_tokens": 12])
        log.record(counts, for: first, now: now)
        #expect(log.summary(for: first, now: now) == nil)
        log.setEnabled(true, for: first, now: now)
        log.record(counts, for: first, now: now)
        log.record(ResponseUsage(), for: first, now: now)
        let restored = LocalAIUsage(defaults: defaults)
        let summary = try #require(restored.summary(for: first, now: now))
        #expect(summary.completed == 2 && summary.reported == 1)
        #expect(summary.input == 43 && summary.output == 12)
        #expect(restored.summary(for: other, now: now) == nil)
        let next = now.addingTimeInterval(32 * 86400)
        #expect(restored.summary(for: first, now: next)?.completed == 0)
        restored.setEnabled(false, for: first)
        #expect(LocalAIUsage(defaults: defaults).summary(for: first) == nil)
    }

    @Test func streamedUsageUsesFinalCountsOnce() throws {
        var stream = LiveReplyStream(anthropic: true)
        for line in [
            #"data: {"type":"message_start","message":{"usage":{"input_tokens":20,"output_tokens":1}}}"#, "",
            #"data: {"type":"message_delta","usage":{"output_tokens":5}}"#, ""
        ] { _ = try stream.accept(line) }
        #expect(stream.usage.input == 20 && stream.usage.output == 5)
        var chat = ChatGPTResponseStream()
        _ = try chat.accept(line: #"data: {"type":"response.completed","response":{"status":"completed","output":[],"usage":{"input_tokens":25,"output_tokens":11}}}"#)
        _ = try chat.accept(line: "")
        #expect(chat.usage.input == 25 && chat.usage.output == 11)
        var invalid = ResponseUsage()
        invalid.merge(["input_tokens": -10, "output_tokens": Int.max])
        #expect(invalid == ResponseUsage())
    }
}
