import SwiftUI

struct PreparationProfilesControl: View {
    let store: WorkspaceStore
    @Binding var notes: String
    @State private var creating = false
    @State private var name = ""
    @State private var removing: PreparationProfile?

    private var normalizedName: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)) }

    private var canSaveProfile: Bool {
        !normalizedName.isEmpty && !(store.document.settings.preparationProfiles ?? []).contains {
            $0.name.localizedCaseInsensitiveCompare(normalizedName) == .orderedSame
        }
    }

    var body: some View {
        let profiles = store.document.settings.preparationProfiles ?? []
        let content = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        Menu("Preparation profiles") {
            ForEach(profiles) { profile in
                Button(profile.name) { notes = profile.notes }
            }
            if !profiles.isEmpty { Divider() }
            Button("Save current notes as profile…") {
                name = ""
                creating = true
            }
            .disabled(content.isEmpty || content.count > 3_000)
            if !profiles.isEmpty {
                Menu("Delete profile") {
                    ForEach(profiles) { profile in
                        Button(profile.name, role: .destructive) { removing = profile }
                    }
                }
            }
        }
        .fixedSize()
        .alert("Save preparation profile", isPresented: $creating) {
            TextField("Profile name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                guard canSaveProfile else { return }
                store.updateSettings { settings in
                    var profiles = settings.preparationProfiles ?? []
                    profiles.append(.init(name: normalizedName, notes: content))
                    settings.preparationProfiles = profiles.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                }
            }
            .disabled(!canSaveProfile)
        }
        .alert("Delete preparation profile?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { profile in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                store.updateSettings { $0.preparationProfiles?.removeAll { $0.id == profile.id } }
            }
        } message: { profile in
            Text(profile.name)
        }
    }
}
