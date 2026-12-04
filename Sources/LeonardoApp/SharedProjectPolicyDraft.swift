import Foundation
import LeonardoCore
import LeonardoSync

struct SharedProjectPolicyDraft {
    enum Scope: Hashable { case inherit, shared, excluded }

    var folders: Set<String>
    var documents: Set<String>
    var excludedFolders: Set<String>
    var readOnlyFolders: Set<String>

    init(selection: CorpusSelection?, editing: MobileSharedProject?) {
        folders = Set(editing?.folders ?? selection?.folders ?? [])
        documents = Set(editing?.documents ?? selection?.documents ?? [])
        excludedFolders = Set(editing?.excludedFolders ?? selection?.excludedFolders ?? [])
        readOnlyFolders = Set(editing?.readOnlyFolders ?? selection?.readOnlyFolders ?? [])
    }

    var selection: CorpusSelection? {
        try? CorpusSelection(folders: Array(folders), documents: Array(documents),
                             excludedFolders: Array(excludedFolders), readOnlyFolders: Array(readOnlyFolders))
    }

    var configuredItems: Set<ProjectPolicyItem> {
        let folderItems = folders.union(excludedFolders).union(readOnlyFolders)
            .filter { !$0.isEmpty }.map { ProjectPolicyItem(path: $0, isFolder: true) }
        let fileItems = documents.map { ProjectPolicyItem(path: $0, isFolder: false) }
        return Set(folderItems + fileItems)
    }

    mutating func removeRules(for item: ProjectPolicyItem) {
        setScope(.inherit, for: item)
        if item.isFolder { readOnlyFolders.remove(item.path) }
    }

    func itemsIncludingSavedRules(_ current: Set<ProjectPolicyItem>) -> [ProjectPolicyItem] {
        let configured = configuredItems
        var result = current.union(configured)
        for item in configured {
            var parent = item.parent
            while !parent.isEmpty {
                let folder = ProjectPolicyItem(path: parent, isFolder: true)
                result.insert(folder)
                parent = folder.parent
            }
        }
        return result.sorted { lhs, rhs in
            if lhs.isFolder != rhs.isFolder { return lhs.isFolder }
            return lhs.path.localizedStandardCompare(rhs.path) == .orderedAscending
        }
    }

    func scope(for item: ProjectPolicyItem) -> Scope {
        if item.isFolder && excludedFolders.contains(item.path) { return .excluded }
        return (item.isFolder ? folders : documents).contains(item.path) ? .shared : .inherit
    }

    mutating func setScope(_ scope: Scope, for item: ProjectPolicyItem) {
        if item.isFolder {
            folders.remove(item.path)
            excludedFolders.remove(item.path)
            if scope == .shared { folders.insert(item.path) }
            if scope == .excluded { excludedFolders.insert(item.path) }
        } else {
            documents.remove(item.path)
            if scope == .shared { documents.insert(item.path) }
        }
    }

    func matches(_ item: ProjectPolicyItem, rules: Set<String>, includeSelf: Bool = true) -> Bool {
        rules.contains { rule in
            if item.path == rule { return includeSelf }
            return rule.isEmpty || item.path.hasPrefix(rule + "/")
        }
    }

    func isShared(_ item: ProjectPolicyItem) -> Bool {
        !matches(item, rules: excludedFolders) &&
        (matches(item, rules: folders) || (!item.isFolder && documents.contains(item.path)))
    }

    func hasSharedDescendants(_ item: ProjectPolicyItem) -> Bool {
        guard item.isFolder else { return false }
        let prefix = item.path.isEmpty ? "" : item.path + "/"
        return folders.contains { $0 != item.path && $0.hasPrefix(prefix) && isShared(.init(path: $0, isFolder: true)) }
            || documents.contains { $0.hasPrefix(prefix) && isShared(.init(path: $0, isFolder: false)) }
    }

    static func scan(root: URL) throws -> Set<ProjectPolicyItem> {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        let root = root.standardizedFileURL.resolvingSymlinksInPath()
        guard try root.resourceValues(forKeys: keys).isDirectory == true,
              let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                                              options: [.skipsHiddenFiles]) else {
            throw SyncError.invalidPath
        }
        let scope = try CorpusScope(folder: "")
        let rootComponents = root.pathComponents
        var items: Set<ProjectPolicyItem> = []
        while let url = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            let values = try url.resourceValues(forKeys: keys)
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            let components = url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
            guard components.starts(with: rootComponents), components.count > rootComponents.count else {
                enumerator.skipDescendants()
                continue
            }
            let path = components.dropFirst(rootComponents.count).joined(separator: "/")
            let isFolder = values.isDirectory == true
            guard (try? scope.validate(isFolder ? path + "/selection.md" : path)) != nil else {
                if isFolder { enumerator.skipDescendants() }
                continue
            }
            guard isFolder || values.isRegularFile == true else { continue }
            items.insert(.init(path: path, isFolder: isFolder))
        }
        return items
    }
}
