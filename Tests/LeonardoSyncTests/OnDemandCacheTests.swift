import XCTest
import LeonardoCore
@testable import LeonardoSync

final class OnDemandCacheTests: XCTestCase {
    private func fixture(_ count: Int = 3) throws -> (URL, OnDemandCache, SharedProjectDescriptor, [CorpusFile]) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let descriptor = SharedProjectDescriptor(id: UUID(), name: "Example", scope: try CorpusScope(folder: ""))
        let files = (0..<count).map { CorpusFile(path: "docs/\($0).md", content: Data("file \($0)".utf8)) }
        return (root, OnDemandCache(root: root), descriptor, files)
    }

    @MainActor
    func testOversizedPackageStillOpensTheRetainedRevision() async throws {
        let (root, cache, descriptor, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = DownloadLibrary(cache: cache)
        let package = try makePackage(in: root, heading: "Last readable copy")
        let current = RemoteFileEntry(file: package)
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: .init(files: [current]))
        library.fetch = { _, _ in package }
        await library.retain(id: descriptor.id, path: package.path, isFolder: false, keep: true)

        let oversized = RemoteFileEntry.oversizedPackage(path: package.path,
            byteCount: CorpusLimits().maximumFileBytes + 1)
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: .init(files: [oversized]))
        library.fetch = { _, _ in throw SyncError.sizeLimitExceeded }

        let result = try await library.openResult(id: descriptor.id, path: package.path)
        XCTAssertEqual(result.file, package)
        XCTAssertEqual(result.updateFailureCause?.underlying as? SyncError, .sizeLimitExceeded)

        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: .init(files: []))
        let deletedProject = try await cache.project(id: descriptor.id)
        XCTAssertNil(deletedProject?.downloads[package.path], "A withdrawn path must still remove its cached bytes")
    }

    @MainActor
    func testMalformedPackageCannotReplaceTheRetainedRevision() async throws {
        let (root, cache, descriptor, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = DownloadLibrary(cache: cache)
        let package = try makePackage(in: root, heading: "Last readable copy")
        let current = RemoteFileEntry(file: package)
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: .init(files: [current]))
        library.fetch = { _, _ in package }
        await library.retain(id: descriptor.id, path: package.path, isFolder: false, keep: true)

        let malformed = CorpusFile(path: package.path, content: Data("Not a ZIP archive".utf8))
        let malformedEntry = RemoteFileEntry(file: malformed)
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: .init(files: [malformedEntry]))
        library.fetch = { _, _ in malformed }

        let result = try await library.openResult(id: descriptor.id, path: package.path)
        XCTAssertEqual(result.file, package)
        XCTAssertTrue(result.updateFailureCause?.underlying is LeonardoPackageError)
        let restored = OnDemandCache(root: root)
        let retained = try await restored.read(id: descriptor.id, entry: malformedEntry, allowStale: true)
        XCTAssertEqual(retained, package)

        let replacement = try makePackage(in: root, heading: "Readable replacement")
        let replacementEntry = RemoteFileEntry(file: replacement)
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: .init(files: [replacementEntry]))
        library.fetch = { _, _ in replacement }
        let refreshed = try await library.openResult(id: descriptor.id, path: package.path)
        XCTAssertEqual(refreshed.file, replacement)
        XCTAssertNil(refreshed.updateFailure)
    }

    private func makePackage(in root: URL, heading: String) throws -> CorpusFile {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("article.mdlz")
        let source = """
        ---
        {"format":"mdlf","formatVersion":1,"document":{"kind":"document","title":"Article"}}
        ---
        # \(heading)
        """
        try LeonardoPackageTransport.export(documentURL: root.appendingPathComponent("article.mdlf"),
                                            content: source, to: url)
        return CorpusFile(path: "article.mdlz", content: try Data(contentsOf: url))
    }

    @MainActor
    func testLocalExclusionInheritsAndPersistsWithoutRemovingExplicitException() async throws {
        let (root, cache, descriptor, files) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let entries = files.map(RemoteFileEntry.init)
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: entries))
        for (entry, file) in zip(entries, files) {
            try await cache.store(id: descriptor.id, entry: entry, file: file)
        }

        try await cache.setLocalSyncPolicies(id: descriptor.id, changes: [
            .init(path: "docs", isFolder: true, policy: .excluded),
            .init(path: entries[1].path, isFolder: false, policy: .offline)
        ])
        let restored = OnDemandCache(root: root)
        let storedProject = try await restored.project(id: descriptor.id)
        let project = try XCTUnwrap(storedProject)
        XCTAssertEqual(project.catalogue.files, entries)
        XCTAssertEqual(project.effectivePolicy(entries[0].path), .excluded)
        XCTAssertNil(project.downloads[entries[0].path])
        XCTAssertTrue(project.isAvailableOffline(entries[1]))
        do {
            try await restored.store(id: descriptor.id, entry: entries[0], file: files[0])
            XCTFail("An excluded file must not be stored by a late transfer.")
        } catch LocalSyncPolicyError.excluded {}

        try await restored.setLocalSyncPolicies(id: descriptor.id, changes: [
            .init(path: entries[1].path, isFolder: false, policy: .inherit)
        ])
        let inherited = try await restored.project(id: descriptor.id)
        XCTAssertEqual(inherited?.effectivePolicy(entries[1].path), .excluded)
        XCTAssertNil(inherited?.downloads[entries[1].path])
    }

    @MainActor
    func testExcludedFileDoesNotFetchUntilLocalExceptionIsApplied() async throws {
        let (root, cache, descriptor, files) = try fixture(1)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = DownloadLibrary(cache: cache)
        let file = files[0]
        let entry = RemoteFileEntry(file: file)
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: .init(files: [entry]))
        var requests = 0
        library.fetch = { _, _ in
            requests += 1
            return file
        }
        try await library.setLocalSyncPolicies(id: descriptor.id, changes: [
            .init(path: "docs", isFolder: true, policy: .excluded)
        ])
        do {
            _ = try await library.open(id: descriptor.id, path: file.path)
            XCTFail("Opening an excluded remote file must not start a download.")
        } catch LocalSyncPolicyError.excluded {}
        XCTAssertEqual(requests, 0)
        try await library.setLocalSyncPolicies(id: descriptor.id, changes: [
            .init(path: file.path, isFolder: false, policy: .onDemand)
        ])
        let result = try await library.open(id: descriptor.id, path: file.path)
        XCTAssertEqual(result, file)
        XCTAssertEqual(requests, 1)
    }

    func testThousandFileIndexDoesNotStoreContent() async throws {
        let (root, cache, descriptor, files) = try fixture(1_000)
        defer { try? FileManager.default.removeItem(at: root) }
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(snapshot: CorpusSnapshot(revision: "one", files: files)))
        let project = try await cache.project(id: descriptor.id)
        let usage = try await cache.usage()
        XCTAssertEqual(project?.catalogue.files.count, 1_000)
        XCTAssertEqual(usage.temporaryBytes, 0)
        XCTAssertEqual(usage.offlineBytes, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Blobs").path))
        let reopened = try await OnDemandCache(root: root).project(id: descriptor.id)
        XCTAssertEqual(reopened?.catalogue.files.count, 1_000)
    }

    func testLRUEvictionAndIndependentRetentionSurviveRestartAndClear() async throws {
        let (root, cache, descriptor, files) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let entries = files.map(RemoteFileEntry.init)
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: entries))
        try await cache.setLimit(bytes: files[0].content.count * 2)
        try await cache.store(id: descriptor.id, entry: entries[0], file: files[0])
        try await cache.store(id: descriptor.id, entry: entries[1], file: files[1])
        let first = try await cache.read(id: descriptor.id, entry: entries[0])
        XCTAssertNotNil(first, "First cached file must exist before eviction")
        try await cache.store(id: descriptor.id, entry: entries[2], file: files[2])
        let evicted = try await cache.read(id: descriptor.id, entry: entries[1])
        XCTAssertNil(evicted)
        try await cache.setRetained(id: descriptor.id, path: files[0].path, isFolder: false, keep: true)
        try await cache.setLimit(bytes: 0)
        let restored = OnDemandCache(root: root)
        try await restored.clearTemporary()
        let retained = try await restored.read(id: descriptor.id, entry: entries[0])
        let usage = try await restored.usage()
        XCTAssertEqual(retained, files[0])
        XCTAssertEqual(usage.temporaryBytes, 0)
        XCTAssertEqual(usage.offlineBytes, files[0].content.count)
        XCTAssertEqual(usage.limitBytes, 0)
        try await restored.setRetained(id: descriptor.id, path: files[0].path, isFolder: false, keep: false)
        let released = try await restored.read(id: descriptor.id, entry: entries[0])
        XCTAssertNil(released)
    }

    func testFolderIncludesNewDescendantsAndSupportsChildExclusion() async throws {
        let (root, cache, descriptor, files) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: files.prefix(2).map(RemoteFileEntry.init)))
        try await cache.setRetained(id: descriptor.id, path: "docs", isFolder: true, keep: true)
        try await cache.setRetained(id: descriptor.id, path: files[0].path, isFolder: false, keep: false)
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: files.map(RemoteFileEntry.init)))
        let value = try await cache.project(id: descriptor.id)
        XCTAssertEqual(Set(value!.pendingOfflineFiles.map(\.path)), Set([files[1].path, files[2].path]))
        try await cache.remove(id: descriptor.id)
        let removed = try await cache.project(id: descriptor.id)
        XCTAssertNil(removed)
    }

    func testFolderRetentionIgnoresFileNamedOffline() async throws {
        let (root, cache, descriptor, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let entry = RemoteFileEntry(file: CorpusFile(path: "docs/offline.md", content: Data()))
        let catalogue = RemoteProjectCatalogue(files: [entry], directories: ["docs/archive"])
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: catalogue)
        try await cache.setRetained(id: descriptor.id, path: "", isFolder: true, keep: true)
        try await cache.setRetained(id: descriptor.id, path: entry.path, isFolder: false, keep: false)
        var project = try await cache.project(id: descriptor.id)
        XCTAssertEqual(project?.keepsFolder("docs"), true)
        XCTAssertEqual(project?.keeps(entry.path), false)

        try await cache.setRetained(id: descriptor.id, path: "docs", isFolder: true, keep: false)
        try await cache.setRetained(id: descriptor.id, path: entry.path, isFolder: false, keep: true)
        project = try await cache.project(id: descriptor.id)
        XCTAssertEqual(project?.keepsFolder(""), true)
        XCTAssertEqual(project?.keepsFolder("docs"), false)
        XCTAssertEqual(project?.keepsFolder("docs/archive"), false)
        XCTAssertEqual(project?.keeps(entry.path), true)
    }

    func testProjectRootRetentionAndReleasePreserveRetainedFiles() async throws {
        let (root, cache, descriptor, files) = try fixture(2)
        defer { try? FileManager.default.removeItem(at: root) }
        let entries = files.map(RemoteFileEntry.init)
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: entries))
        for (entry, file) in zip(entries, files) {
            try await cache.store(id: descriptor.id, entry: entry, file: file)
        }

        try await cache.setRetained(id: descriptor.id, path: "", isFolder: true, keep: true)
        try await cache.release(id: descriptor.id, path: "", isFolder: true)
        var project = try await cache.project(id: descriptor.id)
        XCTAssertEqual(project?.catalogue.files.filter { project?.isAvailableOffline($0) == true }.count, 2)

        try await cache.setRetained(id: descriptor.id, path: "", isFolder: true, keep: false)
        try await cache.setRetained(id: descriptor.id, path: entries[0].path, isFolder: false, keep: true)
        try await cache.release(id: descriptor.id, path: "", isFolder: true)
        project = try await cache.project(id: descriptor.id)
        XCTAssertEqual(Set(project?.downloads.keys.map { $0 } ?? []), [entries[0].path])
        XCTAssertEqual(project?.catalogue.files.count, 2)
    }

    func testMalformedOrOutOfScopeCatalogueAndIncorrectContentAreRejected() async throws {
        let (root, cache, descriptor, files) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let entry = RemoteFileEntry(file: files[0])
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: [entry]))
        do {
            try await cache.store(id: descriptor.id, entry: entry, file: CorpusFile(path: entry.path, content: Data("incorrect".utf8)))
            XCTFail("Content identity must be checked")
        } catch { XCTAssertEqual(error as? SyncError, .invalidSnapshot) }
        let limited = SharedProjectDescriptor(id: descriptor.id, name: "Limited", scope: try CorpusScope(folder: "other"))
        do {
            try await cache.update(id: descriptor.id, descriptor: limited, catalogue: RemoteProjectCatalogue(files: [entry]))
            XCTFail("Scope must be checked")
        } catch { XCTAssertEqual(error as? SyncError, .outsideScope) }
    }

    func testRetainedMarkdownRetainsReferencedImagesOutsideFolder() async throws {
        let (root, cache, descriptor, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let document = CorpusFile(path: "docs/guide.md", content: Data("![Image](../images/photo.png)\n`![not real](../images/unused.png)`".utf8))
        let image = CorpusFile(path: "images/photo.png", content: Data([1, 2, 3]))
        let unused = CorpusFile(path: "images/unused.png", content: Data([4]))
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: [document, image, unused].map(RemoteFileEntry.init)))
        try await cache.setRetained(id: descriptor.id, path: document.path, isFolder: false, keep: true)
        try await cache.store(id: descriptor.id, entry: RemoteFileEntry(file: document), file: document)
        let value = try await cache.project(id: descriptor.id)
        XCTAssertEqual(value?.pendingOfflineFiles.map(\.path), [image.path])
        try await cache.store(id: descriptor.id, entry: RemoteFileEntry(file: image), file: image)
        try await cache.clearTemporary()
        let usage = try await cache.usage()
        XCTAssertEqual(usage.offlineBytes, document.content.count + image.content.count)
    }

    func testRetainedLeonardoDocumentRetainsReferencedImagesOutsideFolder() async throws {
        let (root, cache, descriptor, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let document = CorpusFile(path: "docs/request.mdlf", content: Data("""
        ---
        {"format":"mdlf","formatVersion":1}
        ---
        ![Image](../images/photo.png)
        """.utf8))
        let image = CorpusFile(path: "images/photo.png", content: Data([1, 2, 3]))
        let unused = CorpusFile(path: "images/unused.png", content: Data([4]))
        try await cache.update(id: descriptor.id, descriptor: descriptor,
            catalogue: RemoteProjectCatalogue(files: [document, image, unused].map(RemoteFileEntry.init)))
        try await cache.setRetained(id: descriptor.id, path: document.path, isFolder: false, keep: true)
        try await cache.store(id: descriptor.id, entry: RemoteFileEntry(file: document), file: document)
        let afterDocument = try await cache.project(id: descriptor.id)
        XCTAssertEqual(afterDocument?.pendingOfflineFiles.map(\.path), [image.path])
        try await cache.store(id: descriptor.id, entry: RemoteFileEntry(file: image), file: image)
        try await cache.clearTemporary()
        let usage = try await cache.usage()
        XCTAssertEqual(usage.offlineBytes, document.content.count + image.content.count)
    }

    func testRetainedLeonardoLayoutRetainsAuthorizedBackgroundImage() async throws {
        let (root, cache, descriptor, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let document = CorpusFile(path: "invoice.mdlf", content: Data("""
        ---
        {"format":"mdlf","formatVersion":1,"document":{"kind":"document","title":"Invoice"},"layout":{"background":{"image":"assets/letterhead.svg"}}}
        ---
        # Invoice
        """.utf8))
        let image = CorpusFile(path: "assets/letterhead.svg", content: Data("<svg/>".utf8))
        let unused = CorpusFile(path: "assets/unused.svg", content: Data("<svg/>".utf8))
        try await cache.update(id: descriptor.id, descriptor: descriptor,
            catalogue: RemoteProjectCatalogue(files: [document, image, unused].map(RemoteFileEntry.init)))
        try await cache.setRetained(id: descriptor.id, path: document.path, isFolder: false, keep: true)
        try await cache.store(id: descriptor.id, entry: RemoteFileEntry(file: document), file: document)

        let afterDocument = try await cache.project(id: descriptor.id)
        XCTAssertEqual(afterDocument?.pendingOfflineFiles.map(\.path), [image.path])
        try await cache.store(id: descriptor.id, entry: RemoteFileEntry(file: image), file: image)
        try await cache.clearTemporary()
        let usage = try await cache.usage()
        XCTAssertEqual(usage.offlineBytes, document.content.count + image.content.count)
    }

    @MainActor func testOpenDownloadsOnceAndRetentionContinuesAfterFailure() async throws {
        let (root, cache, descriptor, files) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = DownloadLibrary(cache: cache)
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: files.map(RemoteFileEntry.init)))
        var requests: [String] = []
        library.fetch = { _, entry in
            requests.append(entry.path)
            if entry.path == files[1].path { throw SyncError.publicationPending }
            return files.first { $0.path == entry.path }!
        }
        _ = try await library.open(id: descriptor.id, path: files[0].path)
        _ = try await library.open(id: descriptor.id, path: files[0].path)
        XCTAssertEqual(requests, [files[0].path])
        await library.retain(id: descriptor.id, path: "docs", isFolder: true, keep: true)
        XCTAssertEqual(library.usage.pendingOfflineFiles, 1)
        library.fetch = { _, entry in files.first { $0.path == entry.path }! }
        await library.downloadRetained(id: descriptor.id)
        XCTAssertEqual(library.usage.pendingOfflineFiles, 0)
        try await library.remove(id: descriptor.id)
        XCTAssertTrue(library.projects.isEmpty)
    }
}

extension OnDemandCacheTests {
    @MainActor func testStaleRetainedVersionSurvivesFailedUpdate() async throws {
        let (root, cache, descriptor, files) = try fixture(1)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = DownloadLibrary(cache: cache)
        let oldEntry = RemoteFileEntry(file: files[0])
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: [oldEntry]))
        library.fetch = { _, _ in files[0] }
        await library.retain(id: descriptor.id, path: files[0].path, isFolder: false, keep: true)
        let updated = CorpusFile(path: files[0].path, content: Data("changed".utf8))
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: [RemoteFileEntry(file: updated)]))
        library.fetch = { _, _ in throw SyncError.publicationPending }
        let fallback = try await library.open(id: descriptor.id, path: files[0].path)
        XCTAssertEqual(fallback, files[0])
        XCTAssertEqual(library.usage.pendingOfflineFiles, 1)
        let reopened = OnDemandCache(root: root)
        let persisted = try await reopened.read(id: descriptor.id, entry: RemoteFileEntry(file: updated), allowStale: true)
        XCTAssertEqual(persisted, files[0])
    }

    @MainActor func testLateDownloadCannotResurrectRevokedCache() async throws {
        let (root, cache, descriptor, files) = try fixture(1)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = DownloadLibrary(cache: cache)
        try await library.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: files.map(RemoteFileEntry.init)))
        var complete: CheckedContinuation<CorpusFile, Never>?
        library.fetch = { _, _ in await withCheckedContinuation { complete = $0 } }
        let opening = Task { try await library.open(id: descriptor.id, path: files[0].path) }
        while complete == nil { await Task.yield() }
        try await library.remove(id: descriptor.id)
        complete?.resume(returning: files[0])
        do { _ = try await opening.value; XCTFail("A denied download must not return") } catch {}
        let removed = try await cache.project(id: descriptor.id)
        XCTAssertNil(removed)
        XCTAssertTrue(library.projects.isEmpty)
    }

    func testCataloguePreservesEmptyFoldersAndDoesNotReadUnselectedContent() async throws {
        let (root, _, descriptor, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("docs/empty"), withIntermediateDirectories: true)
        try Data("visible".utf8).write(to: root.appendingPathComponent("docs/one.md"))
        try Data("private".utf8).write(to: root.appendingPathComponent("private.md"))
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("docs/link.md"), withDestinationURL: root.appendingPathComponent("private.md"))
        let catalogue = try await ProjectCorpusReader().catalogue(root: root, selection: CorpusSelection(folders: ["docs"], documents: []))
        try catalogue.validate(descriptor: descriptor)
        XCTAssertEqual(catalogue.files.map(\.path), ["docs/one.md"])
        XCTAssertTrue(catalogue.folders.contains("docs/empty"))
    }
}

extension OnDemandCacheTests {
    @MainActor func testRestoredOfflineCatalogueCanBeOpenedWithoutCallingTheNetwork() async throws {
        let (root, cache, descriptor, files) = try fixture(1)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = DownloadLibrary(cache: cache)
        try await first.update(id: descriptor.id, descriptor: descriptor,
                               catalogue: RemoteProjectCatalogue(files: files.map(RemoteFileEntry.init)))
        first.fetch = { _, _ in files[0] }
        await first.retain(id: descriptor.id, path: "docs", isFolder: true, keep: true)
        let restarted = DownloadLibrary(cache: OnDemandCache(root: root))
        restarted.fetch = { _, _ in XCTFail("Offline reading must not depend on the source"); throw SyncError.revoked }
        try await restarted.restore(allowedIDs: [descriptor.id],
            authorizations: [descriptor.id: RemoteDownloadAuthorization(descriptor: descriptor)])
        XCTAssertEqual(restarted.projects.map(\.id), [descriptor.id])
        let file = try await restarted.open(id: descriptor.id, path: files[0].path)
        XCTAssertEqual(file, files[0])
        await restarted.clearTemporary()
        XCTAssertEqual(restarted.usage.offlineBytes, file.content.count)
        try await restarted.update(id: descriptor.id, descriptor: descriptor, catalogue: RemoteProjectCatalogue(files: []))
        do {
            _ = try await restarted.open(id: descriptor.id, path: file.path)
            XCTFail("A removed catalogue entry must no longer open")
        } catch { XCTAssertEqual(error as? SyncError, .revoked) }
    }
}

extension OnDemandCacheTests {
    func testRemovingRetentionDiscardsStaleFallbackAndKeepsIndexReadableAfterRestart() async throws {
        let (root, cache, descriptor, files) = try fixture(1)
        defer { try? FileManager.default.removeItem(at: root) }
        let original = files[0]
        try await cache.update(id: descriptor.id, descriptor: descriptor,
                               catalogue: RemoteProjectCatalogue(files: [RemoteFileEntry(file: original)]))
        try await cache.setRetained(id: descriptor.id, path: original.path, isFolder: false, keep: true)
        try await cache.store(id: descriptor.id, entry: RemoteFileEntry(file: original), file: original)
        let replacement = CorpusFile(path: original.path, content: Data("updated source".utf8))
        try await cache.update(id: descriptor.id, descriptor: descriptor,
                               catalogue: RemoteProjectCatalogue(files: [RemoteFileEntry(file: replacement)]))
        try await cache.setRetained(id: descriptor.id, path: original.path, isFolder: false, keep: false)
        let reopened = OnDemandCache(root: root)
        let restored = try await reopened.project(id: descriptor.id)
        XCTAssertNotNil(restored)
        XCTAssertNil(restored?.downloads[original.path])
        let usage = try await reopened.usage()
        XCTAssertEqual(usage.temporaryBytes, 0)
        XCTAssertEqual(usage.offlineBytes, 0)
    }
}

extension OnDemandCacheTests {
    @MainActor func testGlobalEvictionRefreshesOtherProjectDownloadedIndicators() async throws {
        let (root, cache, first, files) = try fixture(1)
        defer { try? FileManager.default.removeItem(at: root) }
        let second = SharedProjectDescriptor(id: UUID(), name: "Second", scope: try CorpusScope(folder: ""))
        let library = DownloadLibrary(cache: cache)
        let entry = RemoteFileEntry(file: files[0])
        for descriptor in [first, second] {
            try await library.update(id: descriptor.id, descriptor: descriptor,
                catalogue: RemoteProjectCatalogue(files: [entry]))
        }
        await library.setLimit(bytes: files[0].content.count)
        library.fetch = { _, _ in files[0] }
        _ = try await library.open(id: first.id, path: entry.path)
        XCTAssertTrue(try XCTUnwrap(library.projects.first { $0.id == first.id }).isDownloaded(entry))
        _ = try await library.open(id: second.id, path: entry.path)
        let cachedFirst = try await cache.project(id: first.id)
        XCTAssertFalse(try XCTUnwrap(cachedFirst).isDownloaded(entry))
        XCTAssertFalse(try XCTUnwrap(library.projects.first { $0.id == first.id }).isDownloaded(entry))
        XCTAssertTrue(try XCTUnwrap(library.projects.first { $0.id == second.id }).isDownloaded(entry))
        XCTAssertEqual(library.usage.temporaryBytes, files[0].content.count)
    }
}
