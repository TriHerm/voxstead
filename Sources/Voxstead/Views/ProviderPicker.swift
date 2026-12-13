import SwiftUI

struct ProviderPicker: View {
    @Bindable var store: WorkspaceStore

    var body: some View {
        Picker("AI provider", selection: $store.providerID) {
            Text("Off").tag(nil as UUID?)
            ForEach(store.availableProviders) { profile in
                Text("\(profile.name) · \(profile.model.isEmpty ? "Choose a model" : profile.model)")
                    .tag(Optional(profile.id))
                    .disabled(profile.model.isEmpty)
            }
        }
        .disabled(store.runningID != nil)
        .help("Switching providers turns off automatic replies, debriefs and coaching.")
    }
}
