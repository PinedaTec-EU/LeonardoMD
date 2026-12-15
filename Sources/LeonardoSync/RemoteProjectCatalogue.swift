import Foundation

/// Content-free remote index. A revision identifies one file, not the whole project.
public struct RemoteFileEntry: Codable, Hashable, Sendable, Identifiable {
    private static let oversizedPackageRevision = "unavailable:size-limit"
    public let path: String
    public let byteCount: Int
    public let revision: String
    public let isUnsavedBuffer: Bool
    public var id: String { path }

    public init(path: String, byteCount: Int, revision: String, isUnsavedBuffer: Bool = false) {
        self.path = path; self.byteCount = byteCount; self.revision = revision; self.isUnsavedBuffer = isUnsavedBuffer
    }

    public init(file: CorpusFile) {
        self.init(path: file.path, byteCount: file.content.count,
                  revision: CorpusRevision.make(files: [file]), isUnsavedBuffer: file.isUnsavedBuffer)
    }

    static func oversizedPackage(path: String, byteCount: Int) -> Self {
        Self(path: path, byteCount: byteCount, revision: oversizedPackageRevision)
    }

    public var isOversizedPackage: Bool {
        (path as NSString).pathExtension.lowercased() == DirectReadCapability.packageExtension
            && byteCount > CorpusLimits().maximumFileBytes && revision == Self.oversizedPackageRevision
            && !isUnsavedBuffer
    }

    var hasTransferableRevision: Bool {
        byteCount >= 0 && byteCount <= CorpusLimits().maximumFileBytes
            && revision.hasPrefix("sha256:") && revision.count == 71
            && revision.dropFirst(7).allSatisfy { $0.isHexDigit && $0.unicodeScalars.allSatisfy(\.isASCII) }
    }

    public func validate(_ file: CorpusFile) throws {
        guard !isOversizedPackage else { throw SyncError.sizeLimitExceeded }
        guard file.path == path, file.content.count == byteCount,
              CorpusRevision.make(files: [file]) == revision else { throw SyncError.invalidSnapshot }
    }
}

public struct RemoteProjectCatalogue: Codable, Hashable, Sendable {
    public let files: [RemoteFileEntry]
    public let directories: [String]
    public init(files: [RemoteFileEntry], directories: [String] = []) { self.files = files; self.directories = directories }
    public init(snapshot: CorpusSnapshot) { files = snapshot.files.map(RemoteFileEntry.init); directories = [] }

    public func validate(descriptor: SharedProjectDescriptor) throws {
        guard files.count <= CorpusLimits().maximumFiles else { throw SyncError.sizeLimitExceeded }
        guard directories.count <= CorpusLimits().maximumFiles else { throw SyncError.sizeLimitExceeded }
        for directory in directories { try descriptor.scope.validate(directory + "/catalogue.md") }
        var paths = Set<String>()
        for file in files {
            try descriptor.scope.validate(file.path)
            try descriptor.selection?.validate(file.path)
            guard file.isOversizedPackage || file.hasTransferableRevision,
                  paths.insert(file.path.precomposedStringWithCanonicalMapping.lowercased()).inserted else {
                throw SyncError.invalidSnapshot
            }
        }
        let keys = paths.map { $0 + "/" }.sorted()
        for (ancestor, next) in zip(keys, keys.dropFirst()) where next.hasPrefix(ancestor) {
            throw SyncError.invalidSnapshot
        }
    }

    public var folders: [String] {
        var result = Set(directories)
        for directory in directories {
            var parts = directory.split(separator: "/").map(String.init)
            while parts.count > 1 {
                parts.removeLast(); result.insert(parts.joined(separator: "/"))
            }
        }
        for file in files {
            var parts = file.path.split(separator: "/").map(String.init)
            while parts.count > 1 {
                parts.removeLast(); result.insert(parts.joined(separator: "/"))
            }
        }
        return result.sorted()
    }

    /// Returns only the folders that are directly inside the requested folder.
    ///
    /// The catalogue keeps paths relative to the project root. Consumers should
    /// use this projection when rendering a navigable folder view instead of
    /// flattening every descendant into one list.
    public func immediateFolders(at path: String) -> [String] {
        let prefix = path.isEmpty ? "" : path + "/"
        return folders.filter { candidate in
            guard candidate.hasPrefix(prefix), candidate != path else { return false }
            return !candidate.dropFirst(prefix.count).contains("/")
        }
    }

    /// Returns only the files that are directly inside the requested folder.
    public func immediateFiles(at path: String) -> [RemoteFileEntry] {
        let prefix = path.isEmpty ? "" : path + "/"
        return files.filter { entry in
            guard entry.path.hasPrefix(prefix) else { return false }
            return !entry.path.dropFirst(prefix.count).contains("/")
        }
    }
}

public struct RemoteFileRequest: Codable, Sendable {
    public let path: String
    public let revision: String
    public init(path: String, revision: String) { self.path = path; self.revision = revision }
}
