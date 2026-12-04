import Foundation
import XCTest
import LeonardoSync
@testable import LeonardoApp

final class SharedProjectPolicyDraftTests: XCTestCase {
    func testHostDraftMapsTreeChoicesToExistingGrant() throws {
        var draft = SharedProjectPolicyDraft(selection: nil, editing: nil)
        let docs = ProjectPolicyItem(path: "docs", isFolder: true)
        let privateFolder = ProjectPolicyItem(path: "docs/private", isFolder: true)
        let standalone = ProjectPolicyItem(path: "notes.md", isFolder: false)
        draft.setScope(.shared, for: docs)
        draft.setScope(.excluded, for: privateFolder)
        draft.setScope(.shared, for: standalone)
        draft.readOnlyFolders.insert(docs.path)

        let grant = try XCTUnwrap(draft.selection)
        XCTAssertTrue(grant.contains("docs/guide.md"))
        XCTAssertFalse(grant.contains("docs/private/guide.md"))
        XCTAssertThrowsError(try grant.validateWrite("docs/guide.md")) {
            XCTAssertEqual($0 as? SyncError, .readOnly)
        }
        XCTAssertNoThrow(try grant.validateWrite("notes.md"))

        draft.setScope(.inherit, for: privateFolder)
        let restored = try XCTUnwrap(draft.selection)
        XCTAssertTrue(restored.contains("docs/private/guide.md"))
        XCTAssertThrowsError(try restored.validateWrite("docs/private/guide.md"))
    }

    func testMissingSavedRulesAreVisibleAndRemovable() throws {
        let selection = try CorpusSelection(folders: [""], documents: [], excludedFolders: ["old/private"])
        var draft = SharedProjectPolicyDraft(selection: selection, editing: nil)
        let missing = ProjectPolicyItem(path: "old/private", isFolder: true)
        XCTAssertEqual(draft.itemsIncludingSavedRules([]), [.init(path: "old", isFolder: true), missing])
        draft.removeRules(for: missing)
        XCTAssertTrue(draft.itemsIncludingSavedRules([]).isEmpty)
        XCTAssertTrue(try XCTUnwrap(draft.selection).excludedFolders.isEmpty)
    }

    func testTreeScannerLeavesOutUnsupportedAndSymlinkedContent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let docs = root.appendingPathComponent("docs", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for (folder, filename) in [(docs, "guide.md"), (docs, "notes.zip"), (output, "report.md")] {
            try Data().write(to: folder.appendingPathComponent(filename))
        }
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("alias"), withDestinationURL: docs)

        let items = try SharedProjectPolicyDraft.scan(root: root)
        XCTAssertEqual(items, [
            .init(path: "docs", isFolder: true),
            .init(path: "docs/guide.md", isFolder: false)
        ])
    }
}
