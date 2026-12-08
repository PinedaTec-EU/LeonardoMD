import XCTest
@testable import LeonardoCore

final class LeonardoProjectFileVisibilityTests: XCTestCase {
    func testSupportedDocumentExtensionsIncludePackagesOnBothSurfaces() {
        let sharedExtensions = ["md", "markdown", "txt", "mdlf", "mdlr", "MDLZ"]

        for fileExtension in sharedExtensions {
            XCTAssertTrue(LeonardoProjectFileVisibility.isSupportedDocumentExtension(fileExtension, on: .macOS))
            XCTAssertTrue(LeonardoProjectFileVisibility.isSupportedDocumentExtension(fileExtension, on: .littleLeonardo))
        }
    }

    func testNonDocumentFilesAreHiddenByDefaultAndIncludedWhenEnabled() {
        let paths = ["diagram.png", "metadata.json", "archive.zip"]
        let surfaces: [LeonardoProjectFileVisibility.Surface] = [.macOS, .littleLeonardo]

        for surface in surfaces {
            for path in paths {
                XCTAssertFalse(LeonardoProjectFileVisibility.shouldShowFile(
                    at: path,
                    showNonDocumentFiles: false,
                    on: surface
                ), "Unexpectedly showed \(path) on \(surface)")
                XCTAssertTrue(LeonardoProjectFileVisibility.shouldShowFile(
                    at: path,
                    showNonDocumentFiles: true,
                    on: surface
                ), "Did not show \(path) after opt-in on \(surface)")
            }
        }
    }
}
