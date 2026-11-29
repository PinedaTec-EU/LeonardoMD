import Foundation
import XCTest
@testable import LeonardoApp

@MainActor
final class UnavailableDocumentTests: XCTestCase {
    func testMissingDocumentFromReadErrorPreservesOriginalPath() throws {
        let folder = FileManager.default.temporaryDirectory
        let url = folder.appendingPathComponent("José’s missing \(UUID().uuidString).mdlz")
        XCTAssertThrowsError(try Data(contentsOf: url)) { error in
            let document = UnavailableDocument(error: error)
            XCTAssertEqual(document?.url.path, url.path)
            XCTAssertEqual(document?.availableFolder?.path, folder.path)
        }
    }

    func testMissingFolderStillAllowsRecoveringTheOriginalPath() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("document.mdlz")
        let error = NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError,
                            userInfo: [NSFilePathErrorKey: url.path])
        let document = try XCTUnwrap(UnavailableDocument(error: error))
        XCTAssertEqual(document.url.path, url.path)
        XCTAssertNil(document.availableFolder)
    }

    func testPermissionAndMissingAssetErrorsKeepTheirExistingPresentation() {
        let denied = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError,
                             userInfo: [NSFilePathErrorKey: "/example/document.mdlz"])
        let missingAsset = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError,
                                   userInfo: [NSFilePathErrorKey: "/example/cover.png"])
        XCTAssertNil(UnavailableDocument(error: denied))
        XCTAssertNil(UnavailableDocument(error: missingAsset))
    }
}
