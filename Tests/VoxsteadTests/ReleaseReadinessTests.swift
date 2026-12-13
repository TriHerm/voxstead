import Foundation
import Testing
@testable import Voxstead

struct ReleaseReadinessTests {
    @Test @MainActor func switchingAndRemovingProvidersStopsAutomaticUseAcrossLaunches() throws {
        let folder = try WhisperEngine.scratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = LibraryFile(url: folder.appending(path: "library.json"))
        let first = ProviderProfile(model: "first")
        let second = ProviderProfile(model: "second")
        let settings = WorkspaceSettings(automaticReplyProviderID: first.id, translationLanguage: "Spanish",
                                         autoDebrief: true, autoCoach: true, providers: [first, second])
        try file.save(WorkspaceDocument(settings: settings))
        let store = WorkspaceStore(library: file)
        #expect(store.selectedProvider == first)
        store.autoReplyProviderID = first.id
        store.setLiveAutomation(true)
        store.providerID = second.id
        #expect(store.selectedProvider == second)
        #expect(!store.liveAutomationEnabled)
        #expect(!store.autoRepliesEnabled)
        #expect(store.document.settings.automaticReplyProviderID == nil)
        #expect(store.document.settings.autoDebrief == false)
        #expect(store.document.settings.autoCoach == false)
        #expect(store.document.settings.pauseDictationAI == true)
        #expect(store.document.settings.translationLanguage == "Spanish")
        store.providerID = nil
        #expect(WorkspaceStore(library: file).selectedProvider == nil)
        #expect(store.availableProviders.count == 2)
        store.providerID = first.id
        try store.removeProvider(first.id)
        let reopened = WorkspaceStore(library: file)
        #expect(reopened.selectedProvider == nil)
        #expect(reopened.availableProviders == [second])
        reopened.addTranscript(title: "Local", text: "Still accessible")
        #expect(reopened.document.sessions.first?.transcript.contains("Still accessible") == true)
    }

    @Test func unavailablePlansNeverFallThroughToPaidKeys() {
        let plan = ProviderProfile(kind: .chatGPT, model: "plan")
        let key = ProviderProfile(model: "pay-per-use")
        let settings = WorkspaceSettings(preferredProviderID: plan.id, providers: [plan, key])
        #expect(settings.initialProviderID(allowsChatGPT: true) == plan.id)
        #expect(settings.initialProviderID(allowsChatGPT: false) == nil)
        #expect(settings.availableProviders(allowsChatGPT: false) == [key])
        #expect(settings.providers.count == 2)
    }

    @Test @MainActor func backupRestoresContentWithoutActivatingConnections() throws {
        let folder = try WhisperEngine.scratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = LibraryFile(url: folder.appending(path: "library.json"))
        let profile = ProviderProfile(model: "example")
        let known = ProviderProfile(model: "known")
        let server = ServerProfile(address: "/example", enabled: true)
        var backup = WorkspaceDocument(settings: .init(preferredProviderID: profile.id, autoDebrief: true,
                                                        providers: [profile, known], servers: [server]))
        try file.save(backup)
        backup.settings.providers[0].endpoint = "https://changed.invalid"
        backup.settings.servers[0].arguments = ["changed"]
        let store = WorkspaceStore(library: file)
        try store.restoreLibrary(backup)
        let restored = try file.load().settings
        #expect(restored.providers[0].id != profile.id)
        #expect(restored.providers[1] == known)
        #expect(restored.servers[0].id != server.id)
        #expect(!restored.servers[0].enabled)
        #expect(restored.autoDebrief == false)
        #expect(WorkspaceStore(library: file).selectedProvider == nil)
        backup.settings.servers[0].id = profile.id
        try file.save(backup)
        #expect(throws: WorkspaceError.self) { try LibraryFile.readBackup(file.url) }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["VOXSTEAD_TEST_BUNDLE"] != nil))
    func packagedWhisperProcessesEnglishAndSpanishWithoutLocalInstallation() async throws {
        let env = ProcessInfo.processInfo.environment
        let path = try #require(env["VOXSTEAD_TEST_BUNDLE"])
        let empty = try WhisperEngine.scratchDirectory()
        defer { try? FileManager.default.removeItem(at: empty) }
        let engine = try #require(WhisperEngine.resolve(bundle: URL(fileURLWithPath: path), local: empty, useBundle: true))
        for (key, word) in [("VOXSTEAD_TEST_AUDIO", "Tuesday"), ("VOXSTEAD_TEST_AUDIO_ES", "presupuesto")] {
            let audio = try #require(env[key])
            let segments = try await engine.transcribe(URL(fileURLWithPath: audio), convert: true)
            #expect(segments.contains { $0.text.localizedCaseInsensitiveContains(word) })
        }
    }

    @Test func releaseDoesNotRunLocalHelperWhenBundledSpeechIsDamaged() throws {
        let folder = try WhisperEngine.scratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = folder.appending(path: "whisper-cli-v1.9.5")
        try Data("fixture".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
        let model = folder.appending(path: "ggml-base.bin")
        try Data().write(to: model)
        let handle = try FileHandle(forWritingTo: model)
        defer { try? handle.close() }
        try handle.truncate(atOffset: 147_951_465)
        #expect(WhisperEngine.resolve(bundle: folder, local: folder, useBundle: false) != nil)
        #expect(WhisperEngine.resolve(bundle: folder, local: folder, useBundle: true) == nil)
        try handle.truncate(atOffset: 32)
        #expect(WhisperEngine.resolve(bundle: folder, local: folder, useBundle: false) == nil)
    }

    @Test @MainActor func supportReportOmitsPrivateFields() {
        let profile = ProviderProfile(name: "secret", endpoint: "https://secret.invalid/v1", model: "secret-model")
        let settings = WorkspaceSettings(speechVocabulary: ["secret"], microphoneID: "secret", providers: [profile])
        let report = SupportReport.make(settings: settings, provider: profile, hotkeyError: false)
        #expect(!report.contains("secret"))
        #expect(report.contains("OpenAI"))
    }

    @Test @MainActor func firstUseCanOpenPhoneSetupWithoutRecording() throws {
        let folder = try WhisperEngine.scratchDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = WorkspaceStore(library: LibraryFile(url: folder.appending(path: "library.json")))
        store.presentFirstUseGuide()
        store.finishGuide(.phoneCall)
        store.performGuideAction()
        #expect(store.showMeetingSetup && store.isPhoneCallSetup)
        #expect(store.captureID == nil)
        #expect(store.document.sessions.isEmpty)
    }
}
