import Foundation
import LeonardoCore
import OSLog

public enum LocalSyncPolicy: String, CaseIterable, Sendable {
    case inherit, offline, onDemand, excluded
}

public struct LocalSyncPolicyChange: Sendable {
    public let path: String
    public let isFolder: Bool
    public let policy: LocalSyncPolicy

    public init(path: String, isFolder: Bool, policy: LocalSyncPolicy) {
        self.path = path
        self.isFolder = isFolder
        self.policy = policy
    }
}

public enum LocalSyncPolicyError: LocalizedError {
    case excluded
    public var errorDescription: String? { "This item is excluded on this Mac." }
}

public struct OfflineRetentionRule: Codable, Equatable, Sendable, Identifiable {
    public let path: String
    public let isFolder: Bool
    public let keep: Bool
    var excluded: Bool?

    public var policy: LocalSyncPolicy { excluded == true ? .excluded : (keep ? .offline : .onDemand) }
    public var id: String { (isFolder ? "folder:" : "file:") + path }
    public func contains(_ value: String) -> Bool {
        isFolder ? path.isEmpty || value.hasPrefix(path + "/") : path == value
    }
}

public struct CachedRemoteProject: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public var descriptor: SharedProjectDescriptor
    public var catalogue: RemoteProjectCatalogue
    public var retention: [OfflineRetentionRule]
    public var downloads: [String: CachedDownload]
    public var dependencies: [String: [String]]
    public var deniedPaths: Set<String>? = nil

    public func explicitPolicy(_ path: String, isFolder: Bool) -> LocalSyncPolicy {
        retention.first { $0.path == path && $0.isFolder == isFolder }?.policy ?? .inherit
    }

    public func effectivePolicy(_ path: String, isFolder: Bool = false) -> LocalSyncPolicy {
        resolvedPolicy(path, isFolder: isFolder) ?? .onDemand
    }

    private func resolvedPolicy(_ path: String, isFolder: Bool) -> LocalSyncPolicy? {
        retention.filter { rule in
            (rule.path == path && rule.isFolder == isFolder) || (rule.isFolder && rule.contains(path))
        }.max { $0.path.count < $1.path.count }?.policy
    }

    public func keeps(_ path: String) -> Bool {
        if let policy = resolvedPolicy(path, isFolder: false) { return policy == .offline }
        return dependencies.contains {
            effectivePolicy($0.key) == .offline && $0.value.contains(path)
        }
    }

    public func keepsFolder(_ path: String) -> Bool { effectivePolicy(path, isFolder: true) == .offline }
    public func isDownloaded(_ entry: RemoteFileEntry) -> Bool { downloads[entry.path]?.revision == entry.revision }
    public func isAvailableOffline(_ entry: RemoteFileEntry) -> Bool {
        guard keeps(entry.path), !(deniedPaths ?? []).contains(entry.path), isDownloaded(entry) else { return false }
        return (dependencies[entry.path] ?? []).allSatisfy { path in
            guard let image = catalogue.files.first(where: { $0.path == path }) else { return false }
            return !(deniedPaths ?? []).contains(path) && isDownloaded(image)
        }
    }
    public var pendingOfflineFiles: [RemoteFileEntry] {
        catalogue.files.filter { keeps($0.path) && ((deniedPaths ?? []).contains($0.path) || !isDownloaded($0)) }
    }
}

public struct CachedDownload: Codable, Equatable, Sendable {
    public let revision: String
    public let byteCount: Int
    public let isUnsavedBuffer: Bool
    public var lastAccess: UInt64
}

public struct OnDemandCacheUsage: Equatable, Sendable {
    public var temporaryBytes: Int = 0
    public var offlineBytes: Int = 0
    public var pendingOfflineFiles: Int = 0
    public var limitBytes: Int = 0
}

/// Read-only remote bytes only. Editable workspaces and rubric outboxes never enter this store.
/// All mutations are serialized and committed atomically before obsolete blobs are reclaimed.
public actor OnDemandCache: RemoteDownloadCache {
    public static let defaultLimitBytes = 256 * 1_024 * 1_024
    private static let maximumDeniedPaths = 20_000
    private struct State: Codable {
        var limitBytes = OnDemandCache.defaultLimitBytes
        var sequence: UInt64 = 0
        var projects: [CachedRemoteProject] = []
    }
    private struct DeniedPathState: Codable {
        var paths: [UUID: Set<String>] = [:]
    }
    typealias IndexWriter = @Sendable (Data, URL) throws -> Void
    private let root: URL
    private let deniedPathsURL: URL
    private let indexWriter: IndexWriter
    private var state: State?
    private var deniedPathState: DeniedPathState?
    private let logger = Logger(subsystem: "eu.pinedatec.LeonardoMD", category: "download-cache")

    public init(root: URL) {
        let normalizedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        self.root = normalizedRoot
        self.deniedPathsURL = normalizedRoot.deletingLastPathComponent()
            .appendingPathComponent(".\(normalizedRoot.lastPathComponent)-denied-paths.json")
        self.indexWriter = { data, url in try data.write(to: url, options: .atomic) }
    }

    init(root: URL, indexWriter: @escaping IndexWriter) {
        let normalizedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        self.root = normalizedRoot
        self.deniedPathsURL = normalizedRoot.deletingLastPathComponent()
            .appendingPathComponent(".\(normalizedRoot.lastPathComponent)-denied-paths.json")
        self.indexWriter = indexWriter
    }

    public func project(id: UUID) throws -> CachedRemoteProject? {
        try projects().first { $0.id == id }
    }
    public func projects() throws -> [CachedRemoteProject] {
        try applyingDeniedPathOverlay(to: load().projects)
    }

    public func update(id: UUID, descriptor: SharedProjectDescriptor, catalogue: RemoteProjectCatalogue) throws {
        try catalogue.validate(descriptor: descriptor)
        var next = try load()
        var project = next.projects.first { $0.id == id } ?? CachedRemoteProject(
            id: id, descriptor: descriptor, catalogue: catalogue, retention: [], downloads: [:], dependencies: [:])
        project.descriptor = descriptor
        project.catalogue = catalogue
        let entries = Dictionary(uniqueKeysWithValues: catalogue.files.map { ($0.path, $0) })
        project.dependencies = project.dependencies.filter { entries[$0.key] != nil }
        project.downloads = project.downloads.filter { entries[$0.key] != nil && (entries[$0.key]?.revision == $0.value.revision || project.keeps($0.key)) }
        next.projects.removeAll { $0.id == id }; next.projects.append(project)
        try commit(evict(next))
        logger.info("cache_catalogue_updated files=\(catalogue.files.count, privacy: .public)")
    }

    public func setDeniedPath(id: UUID, path: String, denied: Bool) throws {
        var next = try load()
        guard let index = next.projects.firstIndex(where: { $0.id == id }) else { return }
        if denied {
            var witness = try loadDeniedPathState()
            witness.paths[id, default: []].insert(path)
            try saveDeniedPathState(witness)
        }
        var paths = next.projects[index].deniedPaths ?? []
        if denied { paths.insert(path) } else { paths.remove(path) }
        next.projects[index].deniedPaths = paths.isEmpty ? nil : paths
        try commit(next)
        if !denied {
            var witness = try loadDeniedPathState()
            witness.paths[id]?.remove(path)
            if witness.paths[id]?.isEmpty == true { witness.paths[id] = nil }
            try saveDeniedPathState(witness)
        }
    }

    public func setRetained(id: UUID, path: String, isFolder: Bool, keep: Bool) throws {
        var next = try load()
        guard let index = next.projects.firstIndex(where: { $0.id == id }) else { throw SyncError.invalidSnapshot }
        let project = next.projects[index]
        if isFolder {
            guard path.isEmpty || project.catalogue.folders.contains(path) else { throw SyncError.invalidPath }
        } else {
            guard project.catalogue.files.contains(where: { $0.path == path }) else { throw SyncError.invalidPath }
        }
        let rule = OfflineRetentionRule(path: path, isFolder: isFolder, keep: keep)
        next.projects[index].retention.removeAll {
            $0.id == rule.id || (isFolder && (path.isEmpty || $0.path.hasPrefix(path + "/")))
        }
        next.projects[index].retention.append(rule)
        try commit(evict(next))
    }

    public func setLocalSyncPolicies(id: UUID, changes: [LocalSyncPolicyChange]) throws {
        var next = try load()
        guard let index = next.projects.firstIndex(where: { $0.id == id }) else { throw SyncError.revoked }
        var project = next.projects[index]
        let folders = Set(project.catalogue.folders)
        let files = Set(project.catalogue.files.map(\.path))
        for change in changes {
            let exists = change.isFolder ? change.path.isEmpty || folders.contains(change.path)
                : files.contains(change.path)
            guard exists else { throw SyncError.invalidPath }
            let rule = OfflineRetentionRule(path: change.path, isFolder: change.isFolder, keep: change.policy == .offline,
                                            excluded: change.policy == .excluded ? true : nil)
            project.retention.removeAll { $0.id == rule.id }
            if change.policy != .inherit { project.retention.append(rule) }
        }
        next.projects[index] = project
        try commit(evict(next))
        logger.info("local_sync_policy_updated changes=\(changes.count, privacy: .public)")
    }

    public func removeRetentionRule(id: UUID, ruleID: String) throws {
        var next = try load()
        guard let index = next.projects.firstIndex(where: { $0.id == id }) else { return }
        next.projects[index].retention.removeAll { $0.id == ruleID }
        try commit(evict(next))
    }

    public func read(id: UUID, entry: RemoteFileEntry, allowStale: Bool = false) throws -> CorpusFile? {
        var next = try load()
        guard let index = next.projects.firstIndex(where: { $0.id == id }),
              next.projects[index].catalogue.files.contains(entry) else { return nil }
        guard next.projects[index].effectivePolicy(entry.path) != .excluded else { throw LocalSyncPolicyError.excluded }
        guard !(try loadDeniedPathState().paths[id, default: []].contains(entry.path)),
              !(next.projects[index].deniedPaths ?? []).contains(entry.path),
              let record = next.projects[index].downloads[entry.path],
              next.projects[index].isDownloaded(entry) || allowStale else { return nil }
        let url = try blob(id: id, revision: record.revision)
        guard FileManager.default.fileExists(atPath: url.path) else {
            next.projects[index].downloads[entry.path] = nil; try commit(next); return nil
        }
        let file = CorpusFile(path: entry.path, content: try Data(contentsOf: url), isUnsavedBuffer: record.isUnsavedBuffer)
        try RemoteFileEntry(path: entry.path, byteCount: record.byteCount, revision: record.revision, isUnsavedBuffer: record.isUnsavedBuffer).validate(file)
        next.sequence &+= 1
        next.projects[index].downloads[entry.path]?.lastAccess = next.sequence
        try commit(next)
        return file
    }

    public func store(id: UUID, entry: RemoteFileEntry, file: CorpusFile) throws {
        try entry.validate(file)
        var next = try load()
        guard let index = next.projects.firstIndex(where: { $0.id == id }),
              next.projects[index].catalogue.files.contains(entry) else { throw SyncError.invalidSnapshot }
        guard next.projects[index].effectivePolicy(entry.path) != .excluded else { throw LocalSyncPolicyError.excluded }
        if (entry.path as NSString).pathExtension.lowercased() == DirectReadCapability.packageExtension {
            // Validate before replacing the offline record. A matching hash proves
            // transport integrity, but the source package may still be malformed.
            _ = try LeonardoPackageTransport.readOnlyContent(file.content)
        }
        let url = try blob(id: id, revision: entry.revision)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try file.content.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        next.sequence &+= 1
        if let source = String(data: file.content, encoding: .utf8), ["md", "markdown", "txt", "mdlf", "mdlr"].contains((entry.path as NSString).pathExtension.lowercased()) {
            next.projects[index].dependencies[entry.path] = RemoteDocumentResources.imagePaths(
                in: source, documentPath: entry.path, catalogue: next.projects[index].catalogue)
        }
        next.projects[index].downloads[entry.path] = CachedDownload(
            revision: entry.revision, byteCount: entry.byteCount, isUnsavedBuffer: entry.isUnsavedBuffer, lastAccess: next.sequence)
        try commit(evict(next))
        logger.info("cache_file_stored bytes=\(entry.byteCount, privacy: .public)")
    }

    public func setLimit(bytes: Int) throws {
        guard bytes >= 0 else { throw SyncError.sizeLimitExceeded }
        var next = try load(); next.limitBytes = bytes
        try commit(evict(next))
    }

    public func clearTemporary() throws {
        var next = try load()
        for index in next.projects.indices {
            let project = next.projects[index]
            next.projects[index].downloads = project.downloads.filter { project.keeps($0.key) }
        }
        try commit(next)
        logger.info("cache_temporary_cleared")
    }

    public func release(id: UUID, path: String, isFolder: Bool) throws {
        var next = try load()
        guard let index = next.projects.firstIndex(where: { $0.id == id }) else { return }
        let project = next.projects[index]
        next.projects[index].downloads = project.downloads.filter {
            let matches = isFolder ? path.isEmpty || $0.key.hasPrefix(path + "/") : $0.key == path
            return !matches || project.keeps($0.key)
        }
        try commit(next)
    }

    public func remove(id: UUID) throws {
        var next = try load(); next.projects.removeAll { $0.id == id }; try commit(next)
        var witness = try loadDeniedPathState()
        witness.paths[id] = nil
        try saveDeniedPathState(witness)
    }

    public func usage() throws -> OnDemandCacheUsage {
        var current = try load()
        current.projects = try applyingDeniedPathOverlay(to: current.projects)
        var result = OnDemandCacheUsage(limitBytes: current.limitBytes)
        for project in current.projects {
            result.pendingOfflineFiles += project.pendingOfflineFiles.count
            for (path, file) in project.downloads {
                if project.keeps(path) { result.offlineBytes += file.byteCount }
                else { result.temporaryBytes += file.byteCount }
            }
        }
        return result
    }

    private func evict(_ input: State) -> State {
        var next = input
        var candidates: [(Int, String, CachedDownload)] = []
        for index in next.projects.indices {
            let project = next.projects[index]
            let revisions = Dictionary(uniqueKeysWithValues: project.catalogue.files.map { ($0.path, $0.revision) })
            // A stale version is a valid fallback only while retained. It must not
            // become an invalid temporary record when its retention is removed.
            let downloads = project.downloads.filter {
                project.effectivePolicy($0.key) != .excluded &&
                    (project.keeps($0.key) || revisions[$0.key] == $0.value.revision)
            }
            next.projects[index].downloads = downloads
            for (path, file) in downloads where !project.keeps(path) { candidates.append((index, path, file)) }
        }
        var size = candidates.reduce(0) { $0 + $1.2.byteCount }
        for (index, path, file) in candidates.sorted(by: { $0.2.lastAccess < $1.2.lastAccess }) {
            guard size > next.limitBytes else { break }
            next.projects[index].downloads[path] = nil; size -= file.byteCount
        }
        return next
    }

    private func load() throws -> State {
        if let state { return state }
        let url = root.appendingPathComponent("index.json")
        let value = FileManager.default.fileExists(atPath: url.path)
            ? try JSONDecoder().decode(State.self, from: Data(contentsOf: url)) : State()
        guard value.limitBytes >= 0, Set(value.projects.map(\.id)).count == value.projects.count else { throw SyncError.invalidSnapshot }
        for project in value.projects {
            try project.catalogue.validate(descriptor: project.descriptor)
            for (path, record) in project.downloads {
                guard let entry = project.catalogue.files.first(where: { $0.path == path }),
                      record.byteCount >= 0, record.byteCount <= CorpusLimits().maximumFileBytes,
                      record.revision == entry.revision || project.keeps(path) else { throw SyncError.invalidSnapshot }
            }
        }
        var recovered = value
        for index in recovered.projects.indices {
            recovered.projects[index].downloads = try recovered.projects[index].downloads.filter {
                FileManager.default.fileExists(atPath: try blob(id: recovered.projects[index].id, revision: $0.value.revision).path)
            }
        }
        state = recovered
        return recovered
    }

    private func applyingDeniedPathOverlay(to values: [CachedRemoteProject]) throws -> [CachedRemoteProject] {
        let witness = try loadDeniedPathState().paths
        return values.map { original in
            guard let denied = witness[original.id], !denied.isEmpty else { return original }
            var project = original
            project.deniedPaths = (project.deniedPaths ?? []).union(denied)
            return project
        }
    }

    private func loadDeniedPathState() throws -> DeniedPathState {
        if let deniedPathState { return deniedPathState }
        guard FileManager.default.fileExists(atPath: deniedPathsURL.path) else {
            let empty = DeniedPathState()
            deniedPathState = empty
            return empty
        }
        let values = try deniedPathsURL.resourceValues(forKeys: [.isSymbolicLinkKey, .fileSizeKey])
        guard values.isSymbolicLink != true, (values.fileSize ?? 0) <= Self.maximumDeniedPaths * 512 else {
            throw SyncError.invalidSnapshot
        }
        let witness = try JSONDecoder().decode(DeniedPathState.self, from: Data(contentsOf: deniedPathsURL))
        let pathCount = witness.paths.values.reduce(0) { $0 + $1.count }
        guard pathCount <= Self.maximumDeniedPaths,
              witness.paths.values.joined().allSatisfy({ (try? CorpusScope(folder: "").validate($0)) != nil }) else {
            throw SyncError.invalidSnapshot
        }
        deniedPathState = witness
        return witness
    }

    private func saveDeniedPathState(_ witness: DeniedPathState) throws {
        let pathCount = witness.paths.values.reduce(0) { $0 + $1.count }
        guard pathCount <= Self.maximumDeniedPaths,
              witness.paths.values.joined().allSatisfy({ (try? CorpusScope(folder: "").validate($0)) != nil }) else {
            throw SyncError.sizeLimitExceeded
        }
        if pathCount == 0 {
            try? FileManager.default.removeItem(at: deniedPathsURL)
            deniedPathState = DeniedPathState()
            return
        }
        try FileManager.default.createDirectory(at: deniedPathsURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(witness)
        guard data.count <= Self.maximumDeniedPaths * 512 else { throw SyncError.sizeLimitExceeded }
        try data.write(to: deniedPathsURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: deniedPathsURL.path)
        deniedPathState = witness
    }

    private func commit(_ next: State) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("index.json")
        try indexWriter(JSONEncoder().encode(next), url)
        state = next
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        // Physical cleanup follows the durable index. Never traverse user-selected paths.
        let live = Set(try next.projects.flatMap { project in
            try project.downloads.values.map { try blob(id: project.id, revision: $0.revision).path }
        })
        let blobs = root.appendingPathComponent("Blobs", isDirectory: true)
        if let enumerator = FileManager.default.enumerator(at: blobs, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let file as URL in enumerator where !live.contains(file.standardizedFileURL.path) {
                if (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                    try FileManager.default.removeItem(at: file)
                }
            }
        }
    }

    private func blob(id: UUID, revision: String) throws -> URL {
        let digest = String(revision.dropFirst(7))
        guard revision.hasPrefix("sha256:"), digest.count == 64,
              digest.allSatisfy({ $0.isHexDigit && $0.unicodeScalars.allSatisfy(\.isASCII) }) else { throw SyncError.invalidSnapshot }
        return root.appendingPathComponent("Blobs", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true).appendingPathComponent(digest)
    }
}
