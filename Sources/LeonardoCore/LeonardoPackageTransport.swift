import CryptoKit
import Foundation

public enum LeonardoPackageError: Error, LocalizedError, Sendable {
    case invalidArchive(String)
    case destinationExists
    case changedOnDisk
    case missingAsset(String)

    public var errorDescription: String? {
        switch self {
        case .invalidArchive(let reason): "Invalid Leonardo package: \(reason)"
        case .destinationExists: "Choose a new folder; extraction never overwrites existing files."
        case .changedOnDisk: "The package changed on disk. Reopen it before saving."
        case .missingAsset(let path): "A referenced local resource could not be packaged: \(path)"
        }
    }
}

public struct LeonardoPackageWorkspace: Sendable {
    public let packageURL: URL?
    public let directoryURL: URL
    public let documentURL: URL
    public let localizedDocument: LeonardoLocalizedPackage?
    private let sourceDigest: Data?
    private let temporary: Bool
    fileprivate let extractionOwnership: LeonardoExtractionOwnership

    fileprivate init(
        packageURL: URL?,
        directoryURL: URL,
        documentURL: URL,
        digest: Data?,
        localizedDocument: LeonardoLocalizedPackage? = nil,
        temporary: Bool,
        extractionOwnership: LeonardoExtractionOwnership
    ) {
        self.packageURL = packageURL
        self.directoryURL = directoryURL
        self.documentURL = documentURL
        self.sourceDigest = digest
        self.localizedDocument = localizedDocument
        self.temporary = temporary
        self.extractionOwnership = extractionOwnership
    }

    /// Compares the original archive, including changes to assets or metadata.
    /// An unreadable or removed source also requires conflict/reload handling.
    public func hasSourceChanged() -> Bool {
        do {
            try verifySource()
            return false
        } catch {
            return true
        }
    }

    fileprivate func verifySource() throws {
        guard let packageURL, let sourceDigest else { return }
        guard try LeonardoPackageTransport.digest(packageURL) == sourceDigest else { throw LeonardoPackageError.changedOnDisk }
    }

    fileprivate func relocated(to url: URL) -> Self {
        Self(packageURL: url, directoryURL: directoryURL, documentURL: documentURL,
             digest: sourceDigest, localizedDocument: localizedDocument, temporary: temporary, extractionOwnership: extractionOwnership)
    }

    fileprivate func removeTemporaryFiles() {
        if temporary {
            LeonardoSecureExtraction.removeOwnedTemporaryWorkspace(
                at: directoryURL,
                ownership: extractionOwnership
            )
        }
    }

    fileprivate func verifyExtractionOwnership() throws {
        try LeonardoSecureExtraction.verifyWorkspace(at: directoryURL, ownership: extractionOwnership)
    }
}

public enum LeonardoPackageTransport {
    public static func open(_ packageURL: URL, extractingTo destination: URL? = nil) throws -> LeonardoPackageWorkspace {
        try open(packageURL, extractingTo: destination, hooks: nil)
    }

    /// Reopens the existing user-owned extraction without reading its original archive.
    public static func reopenExtraction(documentURL: URL) throws -> LeonardoPackageWorkspace {
        guard documentURL.isFileURL, ["mdlf", "mdlr"].contains(documentURL.pathExtension.lowercased()) else {
            throw LeonardoPackageError.invalidArchive("Expected an extracted MDLF/MDLR document")
        }
        let folder = documentURL.deletingLastPathComponent()
        do {
            let ownership = try LeonardoSecureExtraction.existingWorkspaceOwnership(at: folder)
            let source = (try? boundedRead(documentURL)).flatMap { String(data: $0, encoding: .utf8) }
            let localizedDocument: LeonardoLocalizedPackage?
            if let source, (try? LeonardoFormatParser.parse(source))?.metadata.document.translations != nil {
                localizedDocument = try packageDocuments(directoryEntries(folder)).1
            } else {
                localizedDocument = nil
            }
            return LeonardoPackageWorkspace(packageURL: nil, directoryURL: folder, documentURL: documentURL,
                                            digest: nil, localizedDocument: localizedDocument,
                                            temporary: false, extractionOwnership: ownership)
        } catch let error as LeonardoSecureExtractionFailure {
            throw error.packageError
        }
    }

    internal static func openForTesting(
        _ packageURL: URL,
        extractingTo destination: URL? = nil,
        hooks: LeonardoSecureExtractionHooks
    ) throws -> LeonardoPackageWorkspace {
        try open(packageURL, extractingTo: destination, hooks: hooks)
    }

    private static func open(
        _ packageURL: URL,
        extractingTo destination: URL?,
        hooks: LeonardoSecureExtractionHooks?
    ) throws -> LeonardoPackageWorkspace {
        let bytes = try boundedRead(packageURL)
        let entries = try LeonardoZIPArchive.read(bytes)
        let (main, localizedDocument) = try packageDocuments(entries)
        let temporary = destination == nil
        let folder = destination ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("Leonardo-\(UUID().uuidString)", isDirectory: true)
        let ownership: LeonardoExtractionOwnership
        do {
            ownership = try LeonardoSecureExtraction.extract(entries: entries, to: folder, hooks: hooks)
        } catch let error as LeonardoSecureExtractionFailure {
            throw error.packageError
        }
        return LeonardoPackageWorkspace(packageURL: temporary ? packageURL : nil, directoryURL: folder,
            documentURL: folder.appendingPathComponent(main.name), digest: temporary ? Data(SHA256.hash(data: bytes)) : nil,
            localizedDocument: localizedDocument, temporary: temporary, extractionOwnership: ownership)
    }

    /// Returns a refreshed fingerprint for subsequent conflict-aware saves.
    @discardableResult
    public static func save(
        _ workspace: LeonardoPackageWorkspace,
        beforeArchiveCommit: (@Sendable () -> Void)? = nil
    ) throws -> LeonardoPackageWorkspace {
        guard let packageURL = workspace.packageURL else { return workspace }
        try checkCancellation()
        try workspace.verifySource()
        try workspace.verifyExtractionOwnership()
        let entries = try directoryEntries(workspace.directoryURL)
        try checkCancellation()
        let (_, localizedDocument) = try packageDocuments(entries)
        let bytes = try LeonardoZIPArchive.write(entries)
        try checkCancellation()
        try workspace.verifySource()
        try workspace.verifyExtractionOwnership()
        beforeArchiveCommit?()
        try checkCancellation()
        try bytes.write(to: packageURL, options: [.atomic])
        return LeonardoPackageWorkspace(packageURL: packageURL, directoryURL: workspace.directoryURL,
            documentURL: workspace.documentURL, digest: Data(SHA256.hash(data: bytes)), localizedDocument: localizedDocument, temporary: true,
            extractionOwnership: workspace.extractionOwnership)
    }

    public static func export(documentURL: URL, content: String, to packageURL: URL, assetRoot: URL? = nil) throws {
        if try LeonardoFormatParser.parse(content).metadata.document.translations != nil {
            let root = documentURL.deletingLastPathComponent()
            let related = try directoryEntries(root, subdirectories: ["assets", "translations"])
            let entries = [LeonardoZIPArchive.Entry(name: documentURL.lastPathComponent, data: Data(content.utf8))] + related
            _ = try packageDocuments(entries)
            try LeonardoZIPArchive.write(entries).write(to: packageURL, options: [.atomic])
            return
        }
        let resources = try LeonardoPortableResources.collect(content: content, documentURL: documentURL, assetRoot: assetRoot)
        let fileName = documentURL.deletingPathExtension().lastPathComponent + "." +
            (documentURL.pathExtension.lowercased() == "mdlr" ? "mdlr" : "mdlf")
        let entries = [LeonardoZIPArchive.Entry(name: fileName, data: Data(resources.content.utf8))] + resources.assets
        _ = try packageDocuments(entries)
        let bytes = try LeonardoZIPArchive.write(entries)
        try bytes.write(to: packageURL, options: [.atomic])
    }

    /// File operations may rename a package while its extracted workspace stays open.
    public static func relocating(_ workspace: LeonardoPackageWorkspace, to packageURL: URL) -> LeonardoPackageWorkspace {
        workspace.relocated(to: packageURL)
    }

    public static func discard(_ workspace: LeonardoPackageWorkspace) { workspace.removeTemporaryFiles() }

    fileprivate static func digest(_ url: URL) throws -> Data { Data(SHA256.hash(data: try boundedRead(url))) }

    private static func checkCancellation() throws {
        try Task.checkCancellation()
    }

    private static func boundedRead(_ url: URL) throws -> Data {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber, size.intValue <= LeonardoZIPArchive.maximumArchiveBytes,
              attributes[.type] as? FileAttributeType == .typeRegular else {
            throw LeonardoPackageError.invalidArchive("Invalid archive file or size")
        }
        return try Data(contentsOf: url)
    }

    public static func readLocalizedDocument(at url: URL) throws -> LeonardoLocalizedPackage? {
        try readLocalizedDocument(boundedRead(url))
    }

    public static func readLocalizedDocument(_ bytes: Data) throws -> LeonardoLocalizedPackage? {
        try packageDocuments(LeonardoZIPArchive.read(bytes)).1
    }

    private static func packageDocuments(_ entries: [LeonardoZIPArchive.Entry]) throws
        -> (LeonardoZIPArchive.Entry, LeonardoLocalizedPackage?) {
        let documents = entries.filter {
            !$0.name.contains("/") && ["mdlf", "mdlr"].contains(($0.name as NSString).pathExtension.lowercased())
        }
        guard documents.count == 1, let primary = documents.first,
              let source = String(data: primary.data, encoding: .utf8) else {
            throw LeonardoPackageError.invalidArchive("Expected one root MDLF/MDLR document")
        }
        let metadata = try LeonardoFormatParser.parse(source).metadata
        let attachments = entries.filter { $0.name != primary.name }
        let assets = attachments.filter { $0.name.hasPrefix("assets/") }
        let variants = attachments.filter { !$0.name.hasPrefix("assets/") }
        guard let translations = metadata.document.translations else {
            guard variants.isEmpty else {
                throw LeonardoPackageError.invalidArchive("Expected assets/ resources")
            }
            return (primary, nil)
        }
        guard primary.name.lowercased().hasSuffix(".mdlf"), !translations.isEmpty,
              let locale = metadata.document.locale, LeonardoLocalizedPackage.isLanguageTag(locale),
              LeonardoLocalizedPackage.isReadingDocument(metadata),
              Set(translations.values).count == translations.count,
              Set(translations.values) == Set(variants.map(\.name)) else {
            throw LeonardoPackageError.invalidArchive("Invalid translation declaration")
        }

        var sources = [locale.lowercased(): source]
        let variantEntries = Dictionary(uniqueKeysWithValues: variants.map { ($0.name, $0.data) })
        for (tag, path) in translations {
            let key = tag.lowercased()
            guard LeonardoLocalizedPackage.isLanguageTag(tag), sources[key] == nil,
                  path.hasPrefix("translations/"), path.split(separator: "/").count == 2,
                  path.lowercased().hasSuffix(".mdlf"), let bytes = variantEntries[path],
                  let translation = String(data: bytes, encoding: .utf8) else {
                throw LeonardoPackageError.invalidArchive("Invalid translation entry: \(path)")
            }
            let translated = try LeonardoFormatParser.parse(translation).metadata
            guard LeonardoLocalizedPackage.isReadingDocument(translated),
                  translated.document.translations == nil,
                  translated.document.locale?.lowercased() == key else {
                throw LeonardoPackageError.invalidArchive("Invalid translated document: \(path)")
            }
            sources[key] = translation
        }
        return (primary, LeonardoLocalizedPackage(
            principalLanguage: locale.lowercased(), sources: sources,
            assets: Dictionary(uniqueKeysWithValues: assets.map { ($0.name, $0.data) })
        ))
    }

    private static func directoryEntries(_ root: URL, subdirectories: Set<String>? = nil) throws -> [LeonardoZIPArchive.Entry] {
        try rejectSymlinkComponents(root)
        guard let iterator = FileManager.default.enumerator(atPath: root.path) else {
            throw LeonardoPackageError.invalidArchive("Cannot read package workspace")
        }
        var entries: [LeonardoZIPArchive.Entry] = []
        var total = 0
        for case let relative as String in iterator {
            try checkCancellation()
            if let subdirectories,
               let component = relative.split(separator: "/").first,
               !subdirectories.contains(String(component)) {
                iterator.skipDescendants()
                continue
            }
            let url = root.appendingPathComponent(relative)
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { throw LeonardoPackageError.invalidArchive("Symbolic links cannot be packaged") }
            guard values.isRegularFile == true else { continue }
            let bytes = try boundedRead(url)
            total += bytes.count
            guard total <= LeonardoZIPArchive.maximumExpandedBytes else { throw LeonardoPackageError.invalidArchive("Package is too large") }
            entries.append(.init(name: relative, data: bytes))
        }
        return entries
    }

    private static func rejectSymlinkComponents(_ url: URL) throws {
        // Foundation may canonicalize /private/var back to /var. Walk lexical
        // components and allow only the two OS-owned aliases, never user links.
        var path = ""
        for component in url.standardizedFileURL.path.split(separator: "/") {
            path += "/" + component
            let value = try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType
            if value == .typeSymbolicLink && path != "/var" && path != "/tmp" {
                throw LeonardoPackageError.invalidArchive("Symbolic link destination")
            }
        }
    }
}
