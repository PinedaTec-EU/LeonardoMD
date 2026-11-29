import Foundation
import LeonardoCore
import XCTest
@testable import LeonardoApp

@MainActor
final class UnavailableDocumentTests: XCTestCase {
    func testMissingDocumentFromReadErrorPreservesOriginalPath() throws {
        let folder = FileManager.default.temporaryDirectory
        let url = folder.appendingPathComponent("José’s missing \(UUID().uuidString).mdlz")
        XCTAssertThrowsError(try LeonardoPackageTransport.open(url)) { error in
            let document = UnavailableDocument.from(error, sourceURL: url)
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
        let document = try XCTUnwrap(UnavailableDocument.from(error, sourceURL: url))
        XCTAssertEqual(document.url.path, url.path)
        XCTAssertNil(document.availableFolder)
    }

    func testPermissionAndUnrelatedPathsKeepTheirExistingPresentation() {
        let denied = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError,
                             userInfo: [NSFilePathErrorKey: "/example/document.mdlz"])
        let missingAsset = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError,
                                   userInfo: [NSFilePathErrorKey: "/example/cover.png"])
        let missingDestination = NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError,
                                         userInfo: [NSFilePathErrorKey: "/example/missing/copy.mdlz"])
        let source = URL(fileURLWithPath: "/example/document.mdlz")
        XCTAssertNil(UnavailableDocument.from(denied, sourceURL: source))
        XCTAssertNil(UnavailableDocument.from(missingAsset, sourceURL: source))
        XCTAssertNil(UnavailableDocument.from(missingDestination, sourceURL: source))
    }
}
