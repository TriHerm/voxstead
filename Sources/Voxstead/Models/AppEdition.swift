import Foundation

enum AppEdition: String {
    case oss, managed

    static let current = AppEdition(rawValue: Bundle.main.object(forInfoDictionaryKey: "VoxsteadEdition") as? String ?? "") ?? .oss

    static var allowsChatGPTPlan: Bool {
        current == .oss && Bundle.main.object(forInfoDictionaryKey: "VoxsteadAllowsChatGPTPlan") as? Bool == true
    }

    var title: String {
        switch self {
        case .oss: "Open source"
        case .managed: "Managed preview"
        }
    }
}

extension ProviderProfile {
    var usageDescription: String {
        if kind == .chatGPT { return "Uses your ChatGPT allowance or credits." }
        let host = URL(string: endpoint)?.host ?? kind.title
        if ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host.lowercased()) {
            return "Requests go to \(host). Check the model’s settings for cloud usage."
        }
        return "Requests go to \(host). Your provider may charge for usage."
    }
}

extension WorkspaceSettings {
    var hasDictationAI: Bool {
        !(translationLanguage ?? "").isEmpty || !(personas ?? []).isEmpty
    }

    mutating func pauseAutomaticAI() {
        autoDebrief = false
        autoCoach = false
        automaticReplyProviderID = nil
        if hasDictationAI { pauseDictationAI = true }
    }

    func availableProviders(allowsChatGPT: Bool) -> [ProviderProfile] {
        providers.filter { $0.kind != .chatGPT || allowsChatGPT }
    }

    func initialProviderID(allowsChatGPT: Bool) -> UUID? {
        guard aiDisabled != true else { return nil }
        // Older libraries lacked a preference. Never substitute a different account.
        let candidate = preferredProviderID ?? providers.first?.id
        return availableProviders(allowsChatGPT: allowsChatGPT)
            .first { $0.id == candidate && !$0.model.isEmpty }?.id
    }
}
