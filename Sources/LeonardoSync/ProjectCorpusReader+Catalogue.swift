import Foundation

extension ProjectCorpusReader {
    /// Hash one saved file at a time. The index is independent of the aggregate snapshot byte cap.
    public func catalogue(root: URL, selection: CorpusSelection,
                          excludingExtensions: Set<String> = [DirectReadCapability.packageExtension]) throws -> RemoteProjectCatalogue {
        let excluded = Set(excludingExtensions.map { $0.lowercased() })
        let normalized = root.standardizedFileURL.resolvingSymlinksInPath()
        guard try normalized.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true,
              let enumerator = FileManager.default.enumerator(at: normalized,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) else {
            throw SyncError.invalidPath
        }
        let scope = try CorpusScope(folder: "")
        var entries: [RemoteFileEntry] = []
        var directories: [String] = []
        while let url = enumerator.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            let path = url.standardizedFileURL.resolvingSymlinksInPath().pathComponents.dropFirst(normalized.pathComponents.count).joined(separator: "/")
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            if values.isDirectory == true {
                guard (try? scope.validate(path + "/catalogue.md")) != nil, selection.includesDirectory(path) else {
                    enumerator.skipDescendants()
                    continue
                }
                if selection.contains(path + "/catalogue.md") {
                    guard directories.count < CorpusLimits().maximumFiles else { throw SyncError.sizeLimitExceeded }
                    directories.append(path)
                }
                continue
            }
            guard (try? selection.validate(path)) != nil else { continue }
            guard !excluded.contains((path as NSString).pathExtension.lowercased()) else { continue }
            guard entries.count < CorpusLimits().maximumFiles else { throw SyncError.sizeLimitExceeded }
            // Reuse the canonical guarded reader for symlink, regular-file and individual size validation.
            do {
                let value = try snapshot(root: normalized, selection: CorpusSelection(folders: [], documents: [path]),
                                         excludingExtensions: excluded)
                if let file = value.files.first { entries.append(RemoteFileEntry(file: file)) }
            } catch let failure as CorpusReadFailure
                where failure.reason == .fileTooLarge
                    && (path as NSString).pathExtension.lowercased() == DirectReadCapability.packageExtension {
                guard let size = failure.observed, size > CorpusLimits().maximumFileBytes else { throw failure }
                // Represent the unavailable revision so an authorized cached copy survives refresh.
                entries.append(.oversizedPackage(path: path, byteCount: size))
            }
        }
        return RemoteProjectCatalogue(files: entries.sorted { $0.path < $1.path }, directories: directories.sorted())
    }
}
