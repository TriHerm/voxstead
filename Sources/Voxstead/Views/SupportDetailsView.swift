import AVFoundation
import SwiftUI

struct SupportDetailsView: View {
    let store: WorkspaceStore
    @State private var copied = false

    var body: some View {
        DisclosureGroup("View support details") {
            let report = SupportReport.make(settings: store.document.settings,
                                            provider: store.selectedProvider, hotkeyError: store.hotkeyError != nil)
            Text(report).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
            Button(copied ? "Copied" : "Copy details") {
                store.copyText(report)
                copied = true
            }
        }
        Text("Review the details before sharing. Nothing is sent automatically.")
            .font(.caption).foregroundStyle(.secondary)
    }
}

enum SupportReport {
    static func make(settings: WorkspaceSettings, provider: ProviderProfile?, hotkeyError: Bool) -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "development"
        let build = info?["CFBundleVersion"] as? String ?? "local"
        let access: String = switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: "Allowed"
        case .denied, .restricted: "Blocked"
        default: "Not requested"
        }
        let speech = WhisperEngine.installed == nil ? "Unavailable" : (WhisperEngine.bundled ? "Bundled" : "Installed")
        return """
        Voxstead \(version) (\(build)) · \(AppEdition.current.title)
        macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
        Microphone access: \(access)
        Input: \(settings.microphoneID == nil ? "System default" : "Selected device")
        Automatic dictation: \(speech)
        Dictation shortcut: \(hotkeyError ? "Unavailable" : "No error reported")
        AI provider: \(provider?.kind.title ?? "Off")
        """
    }
}
