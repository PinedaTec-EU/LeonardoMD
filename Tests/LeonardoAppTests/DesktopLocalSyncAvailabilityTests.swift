import Foundation
import XCTest
import LeonardoSync
@testable import LeonardoApp

final class DesktopLocalSyncAvailabilityTests: XCTestCase {
    @MainActor
    func testFolderAvailabilityUsesEffectiveFileRules() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cache = OnDemandCache(root: root)
        let descriptor = SharedProjectDescriptor(id: UUID(), name: "Synthetic", scope: try CorpusScope(folder: ""))
        let files = ["docs/notes.md", "docs/guide.md"].map {
            RemoteFileEntry(file: CorpusFile(path: $0, content: Data()))
        }
        try await cache.update(id: descriptor.id, descriptor: descriptor, catalogue: .init(files: files))
        try await cache.setLocalSyncPolicies(id: descriptor.id, changes: [
            .init(path: "docs", isFolder: true, policy: .excluded)
        ])

        let excluded = try await cache.project(id: descriptor.id)
        XCTAssertEqual(
            DesktopLocalSyncInspector.folderAvailability("docs", project: try XCTUnwrap(excluded)),
            L10n.text("Excluded on this Mac")
        )

        try await cache.setLocalSyncPolicies(id: descriptor.id, changes: [
            .init(path: files[0].path, isFolder: false, policy: .onDemand)
        ])
        let mixed = try await cache.project(id: descriptor.id)
        XCTAssertEqual(
            DesktopLocalSyncInspector.folderAvailability("docs", project: try XCTUnwrap(mixed)),
            L10n.text("Some items excluded")
        )

        try await cache.setLocalSyncPolicies(id: descriptor.id, changes: [
            .init(path: files[1].path, isFolder: false, policy: .onDemand)
        ])
        let allAllowed = try await cache.project(id: descriptor.id)
        XCTAssertEqual(
            DesktopLocalSyncInspector.folderAvailability("docs", project: try XCTUnwrap(allAllowed)),
            L10n.text("On demand")
        )
    }
}
