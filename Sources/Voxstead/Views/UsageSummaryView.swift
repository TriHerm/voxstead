import SwiftUI

struct UsageSummaryView: View {
    let provider: ProviderProfile
    private let usage = LocalAIUsage.shared

    var body: some View {
        Toggle("Count completed AI responses on this Mac", isOn: Binding(
            get: { usage.summary(for: provider.id) != nil },
            set: { usage.setEnabled($0, for: provider.id) }
        ))
        if let summary = usage.summary(for: provider.id) {
            LabeledContent(summary.month.formatted(.dateTime.month(.wide).year()),
                           value: "\(summary.completed.formatted()) responses")
            if summary.reported > 0 {
                LabeledContent("Tokens reported", value: "\(summary.input.formatted()) in · \(summary.output.formatted()) out")
            }
            Text("Token counts available for \(summary.reported) of \(summary.completed) responses. One action can use several responses. Check your provider for actual charges.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Counts reset each calendar month. Turning this off clears the counts for this connection.")
                .font(.caption).foregroundStyle(.secondary)
        } else {
            Text("Optional totals for this connection only. No prompts or replies are stored in the counter.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
