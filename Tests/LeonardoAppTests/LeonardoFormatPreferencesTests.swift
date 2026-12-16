import Foundation
import Observation
import XCTest
@testable import LeonardoApp

@MainActor
final class LeonardoFormatPreferencesTests: XCTestCase {
    func testPackageChangesInvalidateOtherSessions() {
        let first = AppSession()
        let second = AppSession()
        let originalPackage = first.packageOpenPreference
        defer {
            first.packageOpenPreference = originalPackage
        }

        for value in LeonardoPackageOpenPreference.allCases {
            let changed = expectation(description: "Package choice reaches another session")
            withObservationTracking {
                _ = second.packageOpenPreference
            } onChange: {
                changed.fulfill()
            }
            first.packageOpenPreference = value
            wait(for: [changed], timeout: 1)
            XCTAssertEqual(second.packageOpenPreference, value)
        }
    }

    func testSettingsPersistAndRetainExistingDefaults() throws {
        let suite = "LeonardoFormatPreferencesTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = LeonardoFormatPreferences(defaults: defaults)
        XCTAssertEqual(settings.packageOpenPreference, .package)

        settings.packageOpenPreference = .extracted
        let reopened = LeonardoFormatPreferences(defaults: defaults)
        XCTAssertEqual(reopened.packageOpenPreference, .extracted)
        defaults.set("unknown", forKey: LeonardoPackageOpenPreference.defaultsKey)
        XCTAssertEqual(reopened.packageOpenPreference, .package)
    }
}
