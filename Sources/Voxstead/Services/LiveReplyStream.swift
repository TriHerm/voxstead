import Foundation

/// The live request carries no tools, so only spoken text and completion are accepted.
struct LiveReplyStream {
    let anthropic: Bool
    private var fields: [Substring] = []
    private(set) var text = ""
    private(set) var usage = ResponseUsage()
    private(set) var receivedFinishReason = false

    init(anthropic: Bool) { self.anthropic = anthropic }

    mutating func accept(_ line: String) throws -> Bool {
        if line.hasPrefix("data:") {
            let value = line.dropFirst(5)
            fields.append(value.first == " " ? value.dropFirst() : value)
            return false
        }
        guard line.isEmpty, !fields.isEmpty else { return false }
        let payload = fields.joined(separator: "\n")
        fields.removeAll(keepingCapacity: true)
        if !anthropic, payload == "[DONE]" { return true }
        guard let event = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any],
              event["error"] == nil || event["error"] is NSNull, event["type"] as? String != "error" else {
            throw WorkspaceError("The provider interrupted the live reply.")
        }
        usage.merge(event["usage"])
        if anthropic {
            usage.merge((event["message"] as? [String: Any])?["usage"])
            if event["type"] as? String == "message_stop" { return true }
            let block = event["content_block"] as? [String: Any]
            if block?["type"] as? String == "tool_use" {
                throw WorkspaceError("The provider requested a tool for the live reply.")
            }
            if block?["type"] as? String == "text", let initial = block?["text"] as? String { text += initial }
            if let delta = event["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
               let content = delta["text"] as? String {
                text += content
            }
        } else if let choice = (event["choices"] as? [[String: Any]])?.first {
            let delta = choice["delta"] as? [String: Any]
            let reason = choice["finish_reason"] as? String
            if (delta?["tool_calls"] as? [Any])?.isEmpty == false
                || delta?["function_call"] as? [String: Any] != nil || reason == "tool_calls" || reason == "function_call" {
                throw WorkspaceError("The provider requested a tool for the live reply.")
            }
            if let content = delta?["content"] as? String { text += content }
            receivedFinishReason = reason != nil
        }
        return false
    }
}
