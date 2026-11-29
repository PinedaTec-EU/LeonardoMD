import Foundation

/// User-selected repository-relative folders and individual documents. An empty folder
/// explicitly selects the root; an empty selection never implicitly shares a project.
public struct CorpusSelection: Codable, Equatable, Sendable {
    public let folders: [String]
    public let documents: [String]
    public let excludedFolders: [String]
    public let readOnlyFolders: [String]
    private let folderSet: Set<String>
    private let documentSet: Set<String>

    public init(folders: [String], documents: [String], excludedFolders: [String] = [],
                readOnlyFolders: [String] = []) throws {
        let root = try CorpusScope(folder: "")
        guard !folders.isEmpty || !documents.isEmpty else { throw SyncError.invalidPath }
        guard folders.count + documents.count + excludedFolders.count + readOnlyFolders.count <= CorpusLimits().maximumFiles else { throw SyncError.sizeLimitExceeded }
        for folder in folders + excludedFolders + readOnlyFolders {
            _ = try CorpusScope(folder: folder)
            if !folder.isEmpty { try root.validate(folder + "/selection.md") }
        }
        for document in documents { try root.validate(document) }
        var aliases: [String: String] = [:]
        for path in folders + documents + excludedFolders + readOnlyFolders {
            let key = path.precomposedStringWithCanonicalMapping.lowercased()
            guard aliases[key] == nil || aliases[key] == path else { throw SyncError.invalidPath }
            aliases[key] = path
        }
        guard !excludedFolders.contains("") else { throw SyncError.invalidPath }
        self.excludedFolders = Array(Set(excludedFolders)).sorted()
        self.readOnlyFolders = Array(Set(readOnlyFolders)).sorted()
        let selectedFolders = Set(folders)
        self.folders = selectedFolders.filter { folder in
            folder.isEmpty || !Self.covered(folder, by: selectedFolders)
        }.sorted()
        self.documents = Set(documents).filter { !Self.covered($0, by: selectedFolders) }.sorted()
        self.folderSet = Set(self.folders)
        self.documentSet = Set(self.documents)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(folders: container.decode([String].self, forKey: .folders),
                      documents: container.decode([String].self, forKey: .documents),
                      excludedFolders: container.decodeIfPresent([String].self, forKey: .excludedFolders) ?? [],
                      readOnlyFolders: container.decodeIfPresent([String].self, forKey: .readOnlyFolders) ?? [])
    }

    private enum CodingKeys: String, CodingKey { case folders, documents, excludedFolders, readOnlyFolders }

    public func contains(_ path: String) -> Bool {
        !excludes(path) && (documentSet.contains(path) || Self.covered(path, by: folderSet))
    }

    func includesDirectory(_ path: String) -> Bool {
        guard !excludes(path) else { return false }
        return folders.contains { Self.isWithin(path, folder: $0) || Self.isWithin($0, folder: path) }
            || documents.contains { contains($0) && Self.isWithin($0, folder: path) }
    }

    public func validateWrite(_ path: String) throws {
        try validate(path)
        guard !readOnlyFolders.contains(where: { Self.isWithin(path, folder: $0) }) else {
            throw SyncError.readOnly
        }
    }

    public func validateWrites(from before: CorpusSnapshot, to after: CorpusSnapshot) throws {
        let previous = Dictionary(before.files.map { ($0.path, $0.content) }, uniquingKeysWith: { first, _ in first })
        let updated = Dictionary(after.files.map { ($0.path, $0.content) }, uniquingKeysWith: { first, _ in first })
        guard previous.count == before.files.count, updated.count == after.files.count else {
            throw SyncError.invalidSnapshot
        }
        for path in Set(previous.keys).union(updated.keys) where previous[path] != updated[path] {
            try validateWrite(path)
        }
    }

    private func excludes(_ path: String) -> Bool {
        excludedFolders.contains { Self.isWithin(path, folder: $0) }
    }

    private static func isWithin(_ path: String, folder: String) -> Bool {
        folder.isEmpty || path == folder || path.hasPrefix(folder + "/")
    }

    /// Returns whether this selection authorizes every path and subtree in `other`.
    /// A selected folder remains a subtree, so a list of individual documents cannot
    /// cover it even when those documents happen to exist today.
    public func covers(_ other: CorpusSelection) -> Bool {
        let readableFolders = other.folders.filter { !other.excludes($0) }
        for folder in readableFolders {
            guard folderSet.contains("") || folderSet.contains(where: {
                folder == $0 || folder.hasPrefix($0 + "/")
            }) else { return false }
        }
        for excluded in excludedFolders where readableFolders.contains(where: {
            Self.isWithin(excluded, folder: $0) || Self.isWithin($0, folder: excluded)
        }) {
            guard other.excludedFolders.contains(where: { Self.isWithin(excluded, folder: $0) }) else {
                return false
            }
        }
        return other.documents.filter(other.contains).allSatisfy(contains)
    }

    public func validate(_ path: String) throws {
        try CorpusScope(folder: "").validate(path)
        guard contains(path) else { throw SyncError.outsideScope }
    }

    public func validate(_ snapshot: CorpusSnapshot, limits: CorpusLimits = CorpusLimits()) throws {
        try snapshot.validate(scope: CorpusScope(folder: ""), limits: limits)
        for file in snapshot.files { try validate(file.path) }
    }

    private static func covered(_ path: String, by folders: Set<String>) -> Bool {
        if folders.contains("") { return true }
        var components = path.split(separator: "/").map(String.init)
        while components.count > 1 {
            components.removeLast()
            if folders.contains(components.joined(separator: "/")) { return true }
        }
        return false
    }
}
