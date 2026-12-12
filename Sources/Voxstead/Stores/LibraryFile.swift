import Foundation

struct LibraryFile: Sendable {
    let url: URL

    static let userLibrary = LibraryFile(
        url: URL.applicationSupportDirectory
            .appending(path: "Voxstead", directoryHint: .isDirectory)
            .appending(path: "library.json")
    )

    static func migratePreviewIfNeeded() throws {
        let target = userLibrary
        let original = LibraryFile(url: URL.applicationSupportDirectory.appending(path: "CluinnOSS/library.json"))
        guard !FileManager.default.fileExists(atPath: target.url.path),
              FileManager.default.fileExists(atPath: original.url.path) else { return }
        try target.save(original.load())
    }

    func load() throws -> WorkspaceDocument {
        do { return try JSONDecoder().decode(WorkspaceDocument.self, from: Data(contentsOf: url)) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return WorkspaceDocument() }
    }

    static func readBackup(_ url: URL) throws -> WorkspaceDocument {
        let document = try JSONDecoder().decode(WorkspaceDocument.self, from: Data(contentsOf: url))
        guard Set(document.sessions.map(\.id)).count == document.sessions.count else {
            throw WorkspaceError("The backup contains duplicate sessions.")
        }
        let ids = document.settings.providers.map(\.id) + document.settings.servers.map(\.id)
        guard Set(ids).count == ids.count else {
            throw WorkspaceError("The backup contains duplicate connection identifiers.")
        }
        return document
    }

    func restore(_ document: WorkspaceDocument) throws -> URL? {
        let fileManager = FileManager.default
        var archive: URL?
        if fileManager.fileExists(atPath: url.path) {
            let folder = url.deletingLastPathComponent().appending(path: "Library Recovery", directoryHint: .isDirectory)
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
            let original = folder.appending(path: "library-\(UUID().uuidString).json")
            try fileManager.copyItem(at: url, to: original)
            archive = original
        }
        try save(document)
        return archive
    }

    func save(_ document: WorkspaceDocument) throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        try JSONEncoder().encode(document).write(to: url, options: .atomic)
    }
}

/// All workspace writes use this queue. Older autosave snapshots cannot overwrite newer changes.
final class LibraryWriter: @unchecked Sendable {
    private let file: LibraryFile
    private let queue = DispatchQueue(label: "labs.triherm.voxstead.library", qos: .utility)
    private var writtenRevision: UInt64?

    init(file: LibraryFile) { self.file = file }

    func save(_ document: WorkspaceDocument, revision: UInt64) throws {
        try queue.sync { try write(document, revision: revision) }
    }

    func saveInBackground(_ document: WorkspaceDocument, revision: UInt64) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                continuation.resume(with: Result { try self.write(document, revision: revision) })
            }
        }
    }

    func restore(_ document: WorkspaceDocument, revision: UInt64) throws -> URL? {
        try queue.sync {
            let archive = try file.restore(document)
            writtenRevision = revision
            return archive
        }
    }

    private func write(_ document: WorkspaceDocument, revision: UInt64) throws {
        if let writtenRevision, revision <= writtenRevision { return }
        try file.save(document)
        writtenRevision = revision
    }
}

extension WorkspaceDocument {
    /// A backup may come from a different Mac. Only reuse Keychain references for known destinations.
    func preparedForRestore(existing: WorkspaceSettings) -> WorkspaceDocument {
        var copy = self
        copy.settings.preferredProviderID = nil
        copy.settings.aiDisabled = true
        copy.settings.pauseAutomaticAI()
        copy.settings.providers = settings.providers.map { profile in
            var restored = profile
            if !existing.providers.contains(where: {
                $0.id == profile.id && $0.kind == profile.kind && $0.endpoint == profile.endpoint
            }) { restored.id = UUID() }
            return restored
        }
        copy.settings.servers = settings.servers.map { server in
            var restored = server
            restored.enabled = false
            if !existing.servers.contains(where: {
                $0.id == server.id && $0.transport == server.transport && $0.address == server.address
                    && $0.arguments == server.arguments && $0.environmentName == server.environmentName
            }) { restored.id = UUID() }
            return restored
        }
        return copy
    }
}
