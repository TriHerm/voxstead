import AppKit
import SwiftUI

struct MeetingSetupView: View {
    let store: WorkspaceStore
    let phoneCall: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @State private var source: String
    @State private var apps: [CaptureApp] = []
    @State private var setupError: String?
    @State private var showPreparation: Bool
    @State private var preparation: String
    @AppStorage("suggestedReplyLanguage") private var replyLanguage = ""
    @AppStorage("macAudioSpokenLanguage") private var macAudioLanguage = ""
    @State private var explanationLanguage: String
    @State private var translateCaptions: Bool
    @State private var includeMeaning: Bool
    @State private var showSpeechTerms = false
    @State private var speechTerms = ""
    @State private var prepAnswer: String?
    @State private var callLocale = "en-US"
    private var automaticReplies: Bool {
        guard let provider = store.selectedProvider else { return false }
        return store.document.settings.automaticReplyProviderID == provider.id
    }
    @State private var callerName = ""
    @State private var localModelPreparation: ReplyModelPreparation?

    private struct CaptureApp: Identifiable {
        let id: String
        let name: String
    }

    private struct ReplyModelPreparation {
        let id = UUID()
        let provider: ProviderProfile
        var message: String?
        var preparing: Bool { message == nil }
    }

    init(store: WorkspaceStore, phoneCall: Bool) {
        self.store = store
        self.phoneCall = phoneCall
        _source = State(initialValue: !phoneCall && store.document.settings.includeSystemAudio ? "system" : "mic")
        _preparation = State(initialValue: store.meetingSetupPreparation)
        _showPreparation = State(initialValue: !store.meetingSetupPreparation.isEmpty)
        let captions = phoneCall ? nil : store.document.settings.meetingCaptionLanguage
        _explanationLanguage = State(initialValue: phoneCall ? "Spanish" : (captions ?? "English"))
        _translateCaptions = State(initialValue: captions != nil)
        _includeMeaning = State(initialValue: false)
    }

    private var audioCheck: MeetingAudioCheck { store.meetingAudioCheck }
    private var selectedApp: CaptureApp? { apps.first { $0.id == source } }
    private var sourceAvailable: Bool { source == "mic" || source == "system" || selectedApp != nil }
    private var canUseCapture: Bool { store.captureID == nil && !store.importingAudio && !store.isQuitting }
    private var preparing: Bool { store.runningID == WorkspaceStore.meetingPrepJobID }
    private var spokenLocale: String { phoneCall ? callLocale : store.document.settings.locale }
    private var macAudioLocale: String? { source != "mic" && !macAudioLanguage.isEmpty ? macAudioLanguage : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: phoneCall ? "phone.fill" : "video.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 39, height: 39)
                    .background(Color.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(phoneCall ? "Phone call" : "Start a meeting")
                        .font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Text(phoneCall ? "Use your phone on speaker or capture a call on this Mac."
                         : "Choose what to listen to and how you want to reply.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(19)

            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    audioSection
                    if phoneCall { phoneLanguage } else { languageSection }
                    replySettings
                    DisclosureGroup(phoneCall ? "Caller and preparation notes" : "Preparation notes", isExpanded: $showPreparation) {
                        if phoneCall { phonePreparation } else { preparationControls }
                    }
                    .padding(13)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
                    if let setupError {
                        Label(setupError, systemImage: "exclamationmark.circle")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 19)
                .padding(.bottom, 16)
            }
            .frame(minHeight: 305, idealHeight: phoneCall ? 470 : 393, maxHeight: 505)

            Divider()
            HStack(spacing: 9) {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(phoneCall ? "Start listening" : "Start meeting", action: startMeeting)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!sourceAvailable || !canUseCapture || audioCheck.isRunning || preparing
                              || preparation.count > 3_000)
            }
            .padding(.horizontal, 19)
            .padding(.vertical, 13)
        }
        .frame(width: 500)
        .background(.background)
        .onChange(of: source) { _, _ in audioCheck.clearResult() }
        .onChange(of: macAudioLanguage) { _, _ in audioCheck.clearResult() }
        .onChange(of: store.document.settings.microphoneID) { _, _ in audioCheck.clearResult() }
        .onChange(of: spokenLocale) { _, _ in
            audioCheck.clearResult()
            prepAnswer = nil
        }
        .onChange(of: preparation) { _, _ in prepAnswer = nil }
        .onChange(of: speechTerms) { _, _ in audioCheck.clearResult() }
        .onDisappear {
            audioCheck.dismiss()
            if preparing { store.cancelModel() }
        }
        .task {
            audioCheck.clearResult()
            refreshApps()
        }
    }

    private var audioSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label("Audio", systemImage: "waveform").font(.headline)
                Spacer()
                Button(action: refreshApps) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh audio apps")
                .accessibilityLabel("Refresh audio apps")
                .disabled(audioCheck.isRunning || preparing)
            }
            VStack(spacing: 9) {
                LabeledContent("Microphone") {
                    MicrophonePicker(selection: Binding(
                        get: { store.document.settings.microphoneID },
                        set: { value in store.updateSettings { $0.microphoneID = value } }
                    ))
                    .labelsHidden()
                }
                let audioLabel = phoneCall ? "Call audio" : "Meeting audio"
                LabeledContent(audioLabel) {
                    Picker(audioLabel, selection: $source) {
                        if !sourceAvailable { Text("Unavailable app").tag(source) }
                        Text("Microphone only").tag("mic")
                        Text("Microphone + all Mac audio").tag("system")
                        if !apps.isEmpty {
                            Divider()
                            ForEach(apps) { app in Text("Microphone + \(app.name)").tag(app.id) }
                        }
                    }
                    .labelsHidden()
                }
            }
            .disabled(audioCheck.isRunning || preparing)
            Divider()
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(!sourceAvailable ? "The selected app is unavailable. Reopen it and refresh, or choose another source." : audioCheck.message ?? (source == "mic"
                    ? (phoneCall ? "For a phone on speaker, check that the microphone can hear both voices."
                       : "Check that your microphone can hear you.")
                    : "For browser calls, choose the browser playing the call."))
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if audioCheck.isRunning {
                    Button("Stop check") { audioCheck.cancelByUser() }
                } else {
                    Button("Check audio") {
                        if let provider = store.selectedProvider, provider.canPrepareLocalModel,
                           localModelPreparation?.provider != provider {
                            prepareReplyModel(provider)
                        }
                        audioCheck.start(locale: spokenLocale, macAudioLocale: macAudioLocale, systemAudio: source != "mic",
                                         target: selectedApp?.id, microphoneID: store.document.settings.microphoneID,
                                         vocabulary: SpeechVocabulary.clean(SpeechVocabulary.meetingTerms(from: speechTerms)
                                                                            + (store.document.settings.speechVocabulary ?? [])),
                                         phoneCall: phoneCall)
                    }
                    .disabled(!sourceAvailable || !canUseCapture || preparing)
                    .help("Check audio on this Mac without saving a transcript")
                }
            }
            if audioCheck.isListening {
                CaptureSignalView(includesMacAudio: source != "mic", activity: audioCheck.activity)
            }
            if !audioCheck.speechPreview.isEmpty { audioCheckPreview }
            if phoneCall, source == "mic", let message = audioCheck.voiceSetupMessage {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(13)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
    }

    private var audioCheckPreview: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("What Voxstead heard").font(.caption.weight(.semibold))
            ForEach([AudioSource.microphone, .system], id: \.self) { input in
                if let text = audioCheck.speechPreview[input] {
                    Text("\(input.title): \(text)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Language", systemImage: "character.bubble").font(.headline)
            LabeledContent(source == "mic" ? "Spoken language" : "Microphone language") {
                SpokenLanguagePicker(selection: Binding(
                    get: { store.document.settings.locale },
                    set: { code in store.updateSettings { $0.locale = code } }
                ))
                .labelsHidden()
            }
            macAudioLanguagePicker
            Text("Choose the language people will speak. Captions can use a different language.")
                .font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("Names and terms", isExpanded: $showSpeechTerms) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Help Voxstead hear names, acronyms, and unusual words in this meeting.")
                        .font(.caption).foregroundStyle(.secondary)
                    TextField("Enter terms separated by commas", text: $speechTerms)
                        .textFieldStyle(.roundedBorder)
                }
                .padding(.top, 5)
            }
            .font(.callout)
            Divider()
            LabeledContent("Translate live captions") {
                Toggle("Translate live captions", isOn: $translateCaptions)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            if translateCaptions {
                ExplanationLanguagePicker(selection: $explanationLanguage, label: "Translate and explain in")
                if let target = ExplanationLanguage.lookup(explanationLanguage),
                   CaptionLanguagePair.code(for: store.document.settings.locale) != target.id {
                    CaptionLanguagesButton(pair: .init(source: store.document.settings.locale, target: target.id)) {}
                }
            }
        }
        .disabled(audioCheck.isRunning || preparing)
        .padding(13)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
    }

    private var phonePreparation: some View {
        VStack(alignment: .leading, spacing: 7) {
            TextField("Caller’s name (optional)", text: $callerName)
                .textFieldStyle(.roundedBorder)
            PreparationProfilesControl(store: store, notes: $preparation)
            Text("Add goals, dates, codes, or limits. These notes stay visible during the call and guide your replies.")
                .font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $preparation)
                .frame(height: 72)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityLabel("Phone call preparation notes")
            if preparation.count > 3_000 {
                Text("Keep your notes to 3,000 characters.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.top, 7)
    }

    private var phoneLanguage: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("Language", systemImage: "character.bubble").font(.headline)
            LabeledContent(source == "mic" ? "Spoken language" : "Microphone language") {
                SpokenLanguagePicker(selection: $callLocale).labelsHidden()
            }
            macAudioLanguagePicker
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(audioCheck.isRunning)
        .padding(13)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
    }

    @ViewBuilder private var macAudioLanguagePicker: some View {
        if source != "mic" {
            LabeledContent("Mac audio language") {
                SpokenLanguagePicker(selection: $macAudioLanguage, allowsSameAsMicrophone: true).labelsHidden()
            }
        }
    }

    private var replySettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Suggested replies", systemImage: "text.bubble").font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let provider = store.selectedProvider {
                Toggle("Suggest replies automatically", isOn: Binding(
                    get: { automaticReplies },
                    set: { enabled in store.updateSettings { $0.automaticReplyProviderID = enabled ? provider.id : nil } }
                )).toggleStyle(.switch)
                Text(automaticReplies
                     ? "Voxstead sends recent speech and notes to \(provider.name) for each suggestion. \(provider.usageDescription)"
                     : "Ask for a reply to share recent speech and notes with \(provider.name). \(provider.usageDescription)")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ExplanationLanguagePicker(selection: $replyLanguage, label: "Say my reply in", allowsOriginal: true,
                                          originalLabel: "Conversation language")
                Toggle("Show the meaning of replies", isOn: $includeMeaning)
                if !translateCaptions && (includeMeaning || !phoneCall) {
                    ExplanationLanguagePicker(selection: $explanationLanguage, label: "Explain in")
                }
                if provider.canPrepareLocalModel { localReplyModelControls(provider) }
            } else {
                Text("Captions work on this Mac. Connect a provider in Settings for suggested replies.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
    }

    private func localReplyModelControls(_ provider: ProviderProfile) -> some View {
        let preparation = localModelPreparation?.provider == provider ? localModelPreparation : nil
        return VStack(alignment: .leading, spacing: 5) {
            if preparation?.preparing == true {
                ProgressView("Preparing reply model…").controlSize(.small)
            } else {
                Button("Prepare reply model") { prepareReplyModel(provider) }
                    .help("Load the local Ollama model before the call. This sends no conversation text.")
                if let message = preparation?.message {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func prepareReplyModel(_ provider: ProviderProfile) {
        let preparation = ReplyModelPreparation(provider: provider)
        localModelPreparation = preparation
        Task {
            let message: String
            do {
                try await ModelClient(profile: provider, key: "").prepareLocalOllamaModel()
                message = "Model prepared. Ollama can keep it loaded for five minutes."
            } catch let error as URLError where [.cannotConnectToHost, .cannotFindHost].contains(error.code) {
                message = "Start Ollama on this Mac, then try again."
            } catch {
                message = error.localizedDescription
            }
            guard localModelPreparation?.id == preparation.id else { return }
            localModelPreparation?.message = message
        }
    }

    private func startMeeting() {
        let app = selectedApp
        let terms = SpeechVocabulary.meetingTerms(from: speechTerms)
        let assistance = MeetingAssistance(mode: includeMeaning ? .languageSupport : .conversation,
                                           explanationLanguage: explanationLanguage,
                                           replyLanguage: replyLanguage.isEmpty ? nil : replyLanguage,
                                           translateCaptions: translateCaptions ? true : nil,
                                           preparation: preparation, speechTerms: terms.isEmpty ? nil : terms,
                                           phoneCall: phoneCall ? true : nil,
                                           automaticPhoneReplies: automaticReplies && store.selectedProvider != nil,
                                           callerName: phoneCall ? callerName : nil)
        if store.startCapture(.meeting, meetingAudio: source != "mic", targetBundle: app?.id,
                              targetName: app?.name, assistance: assistance, meetingLocale: spokenLocale,
                              macAudioLocale: macAudioLocale) != nil {
            let nextCaptionLanguage = translateCaptions ? explanationLanguage : nil
            if !phoneCall, store.document.settings.meetingCaptionLanguage != nextCaptionLanguage {
                store.updateSettings { $0.meetingCaptionLanguage = nextCaptionLanguage }
            }
            dismiss()
            openWindow(id: "live-meeting")
        } else {
            setupError = store.error ?? "Finish the current capture or import before starting a meeting."
        }
    }

    private var preparationControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            PreparationProfilesControl(store: store, notes: $preparation)
                .disabled(preparing)
            Text("Write your goal, key questions, or constraints. Your notes stay with the meeting and can guide suggested replies.")
                .font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $preparation)
                .frame(height: 62)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityLabel("Meeting preparation notes")
                .disabled(preparing)
            if preparation.count > 3_000 {
                Text("Shorten your notes to 3,000 characters before continuing.").font(.caption)
            }
            if preparing {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Preparing…").foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { store.cancelModel() }
                }
            } else if let provider = store.selectedProvider {
                HStack {
                    Button("Help me prepare") {
                        prepAnswer = nil
                        store.askMeetingPreparation(preparation, onResult: { prepAnswer = $0 })
                    }
                    .disabled(preparation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || preparation.count > 3_000 || store.runningID != nil)
                    Text("Sends these notes to \(provider.name).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let prepAnswer {
                ScrollView { AnswerText(text: prepAnswer).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(maxHeight: 116)
            } else if !preparing, let error = store.error {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.top, 8)
    }

    private func refreshApps() {
        var seen: Set<String> = []
        apps = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier,
                  let name = app.localizedName, id != Bundle.main.bundleIdentifier, seen.insert(id).inserted else { return nil }
            return CaptureApp(id: id, name: name)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
