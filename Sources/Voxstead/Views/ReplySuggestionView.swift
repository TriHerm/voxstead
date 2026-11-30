import SwiftUI

struct ReplySuggestionView: View {
    let suggestion: ReplySuggestion
    let copy: @MainActor (String) -> Void
    var showMeaning: Bool = true
    var rememberTone: (@MainActor (ReplyTone) -> Void)?
    var simplify: (@MainActor (String) -> Void)?
    @State private var selectedTone: ReplyTone?

    var body: some View {
        let options = suggestion.alternatives ?? []
        let alternate = options.first { $0.tone == selectedTone }
        let sentence = alternate?.sentence ?? suggestion.sentence
        let meaning = alternate == nil ? suggestion.meaning : alternate?.meaning
        VStack(alignment: .leading, spacing: 9) {
            if !options.isEmpty {
                Picker("Reply tone", selection: $selectedTone) {
                    Text("Suggested").tag(nil as ReplyTone?)
                    ForEach(options) { Text($0.tone.title).tag(Optional($0.tone)) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            Text(sentence)
                .font(.title3.weight(.semibold))
                .textSelection(.enabled)
            if showMeaning, let meaning {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Meaning").font(.caption.weight(.medium))
                    Text(meaning).font(.callout).textSelection(.enabled)
                }
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 10) {
                Button {
                    copy(sentence)
                    if let tone = alternate?.tone ?? suggestion.tone { rememberTone?(tone) }
                } label: {
                    Label("Copy phrase", systemImage: "document.on.document")
                }
                if let simplify { Button("Simpler") { simplify(sentence) }.buttonStyle(.link) }
            }
            .controlSize(.small)
        }
        .onChange(of: suggestion) { selectedTone = nil }
    }
}
