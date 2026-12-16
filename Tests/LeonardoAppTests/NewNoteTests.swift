import XCTest
import LeonardoCore
@testable import LeonardoApp

@MainActor
final class NewNoteTests: XCTestCase {
    func testButtonsAndTypedSuffixAgree() async throws {
        let note = NewNote("Plan.v2.md")
        note.select(.leonardo)
        XCTAssertEqual(note.filename, "Plan.v2.mdlf")
        XCTAssertEqual(try LeonardoFormatParser.parse(note.contents()).metadata.document.title, "Plan.v2")
        note.name = "Draft"
        XCTAssertEqual(note.filename, "Draft.mdlf")
        note.name = "Draft.MD"
        XCTAssertEqual(note.format, .markdown)
        XCTAssertEqual(note.filename, "Draft.MD")
        XCTAssertEqual(try note.contents(), "")
        note.name = ""
        XCTAssertFalse(note.valid)
    }

    func testNewNotesOpenUnlockedAndSaveInChosenFormat() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let session = AppSession(preferencesURL: root.appendingPathComponent("preferences.json"))
        session.authorizePath = { _, _ in }
        let project = try await session.files.createProject(named: "Notes", in: root)
        for name in ["Plan.md", "Report.mdlf"] {
            let note = NewNote(name)
            let node = try await session.files.createMarkdown(named: note.filename, in: project, contents: note.contents())
            await session.openDocument(node.url, newlyCreated: true)
            XCTAssertTrue(session.canEditDocument)
            XCTAssertEqual(session.mode, .edit)
            XCTAssertTrue(session.pendingNewNoteFocus)
            XCTAssertTrue(session.editDocument(expected: session.content, replacement: session.content + "Hello"))
            await session.save()
            XCTAssertEqual(session.documentURL, node.url)
            XCTAssertEqual(try String(contentsOf: node.url, encoding: .utf8), session.content)
            await session.openDocument(node.url)
            XCTAssertTrue(session.isProtected)
            XCTAssertFalse(session.pendingNewNoteFocus)
            session.isProtected = false
            XCTAssertTrue(session.editDocument(expected: session.content, replacement: session.content + " again"))
            await session.save()
            XCTAssertEqual(session.documentURL, node.url)
            XCTAssertEqual(try String(contentsOf: node.url, encoding: .utf8), session.content)
            if note.format == .markdown {
                XCTAssertFalse(FileManager.default.fileExists(atPath: project.rootURL.appendingPathComponent("Plan.mdlf").path))
            }
        }
    }
}
