import CryptoKit
import Foundation
import XCTest
@testable import LeonardoCore

@MainActor
final class LeonardoIDProfileStoreTests: XCTestCase {
    private func location() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("LeonardoID-\(UUID().uuidString)/nested/profiles.json")
    }

    private func clean(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent().deletingLastPathComponent())
    }

    func testMultipleProfilesExplicitSelectionAndRestore() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let empty = try await store.snapshot()
        XCTAssertTrue(empty.profiles.isEmpty)
        let personal = try await store.createProfile(kind: .personal, displayName: "Personal")
        let professional = try await store.createProfile(kind: .professional, displayName: "Studio")
        let secondJob = try await store.createProfile(kind: .professional, displayName: "Consulting")
        XCTAssertEqual(Set([personal.id, professional.id, secondJob.id]).count, 3)
        let beforeSelection = try await store.snapshot()
        XCTAssertNil(beforeSelection.activeProfileID)
        XCTAssertEqual(beforeSelection.profiles.map(\.kind), [.personal, .professional, .professional])
        try await store.selectActive(profileID: professional.id)
        let reopened = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let restored = try await reopened.snapshot()
        XCTAssertEqual(restored.activeProfile, professional)
        XCTAssertTrue(restored.profiles.allSatisfy { $0.keyAvailability == .available })
        try await reopened.selectActive(profileID: nil)
        let cleared = try await store.snapshot()
        XCTAssertNil(cleared.activeProfileID)
        XCTAssertEqual(cleared.profiles.count, 3)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }

    func testMetadataContainsOnlyPublicCardAndReferenceNotPrivateBytes() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let profile = try await store.createProfile(kind: .personal, displayName: "Name", contactEmail: "a@b.com")
        let metadata = try Data(contentsOf: url)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: metadata) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["version", "profiles"])
        let record = try XCTUnwrap((object["profiles"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(record.keys), ["kind", "publicCard", "keyReference"])
        XCTAssertEqual(record["keyReference"] as? String, "leonardo-id-v1-" + profile.id)
        XCTAssertEqual(record["publicCard"] as? String, profile.card.wireBytes.base64EncodedString())
        let text = try XCTUnwrap(String(data: metadata, encoding: .utf8))
        XCTAssertFalse(text.contains(try XCTUnwrap(keys.allValues.first).base64EncodedString()))
    }

    func testMissingOrMismatchedKeyNeverReplacesIdentityOrBlocksOtherProfiles() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let personal = try await store.createProfile(kind: .personal, displayName: "Personal")
        let work = try await store.createProfile(kind: .professional, displayName: "Work")
        try await store.selectActive(profileID: personal.id)
        let reference = "leonardo-id-v1-" + personal.id
        try keys.removePrivateKey(reference: reference)
        let missing = try await store.snapshot()
        XCTAssertEqual(missing.activeProfileID, personal.id)
        XCTAssertEqual(missing.activeProfile?.keyAvailability, .missing)
        await expect(.missingKey) { try await store.selectActive(profileID: personal.id) }
        try await store.selectActive(profileID: work.id)
        try keys.insertPrivateKey(Data(repeating: 42, count: 32), reference: reference)
        let mismatched = try await store.snapshot()
        XCTAssertEqual(mismatched.profiles.first?.keyAvailability, .mismatched)
        await expect(.mismatchedKey) { try await store.selectActive(profileID: personal.id) }
        let final = try await store.snapshot()
        XCTAssertEqual(final.activeProfileID, work.id)
        XCTAssertEqual(final.profiles.first?.id, personal.id)
    }

    func testLockedStoreUnknownSelectionAndInvalidMetadataFailClosed() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let profile = try await store.createProfile(kind: .personal, displayName: "Name")
        keys.setReadFailure(true)
        let locked = try await store.snapshot()
        XCTAssertEqual(locked.profiles.first?.keyAvailability, .unavailable)
        await expect(.unavailableKey) { try await store.selectActive(profileID: profile.id) }
        await expect(.unknownProfile) { try await store.selectActive(profileID: "unknown") }
        keys.setReadFailure(false)
        let original = try Data(contentsOf: url)
        var metadata = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
        metadata["activeProfileID"] = "missing"
        try JSONSerialization.data(withJSONObject: metadata).write(to: url)
        await expect(.invalidMetadata) { _ = try await store.snapshot() }
        metadata.removeValue(forKey: "activeProfileID")
        metadata["version"] = 2
        try JSONSerialization.data(withJSONObject: metadata).write(to: url)
        await expect(.unsupportedVersion) { _ = try await store.snapshot() }
        try Data(repeating: 0, count: 8_193).write(to: url)
        await expect(.oversizedMetadata) { _ = try await store.snapshot() }
        XCTAssertEqual(keys.allValues.count, 1)
    }

    func testFailedPersistenceRollsBackNewKeyAndInvalidNameCreatesNothing() async throws {
        let root = location()
        defer { clean(root) }
        try FileManager.default.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
        let blocked = root.appendingPathComponent("profiles.json")
        try Data("blocking file".utf8).write(to: root)
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: blocked, keys: keys)
        do {
            _ = try await store.createProfile(kind: .personal, displayName: "Name")
            XCTFail("Expected persistence failure")
        } catch { }
        XCTAssertTrue(keys.allValues.isEmpty)
        XCTAssertEqual(keys.insertCount, 1)
        let validStore = LeonardoIDProfileStore(metadataURL: root.deletingLastPathComponent().appendingPathComponent("valid.json"), keys: keys)
        do {
            _ = try await validStore.createProfile(kind: .personal, displayName: "")
            XCTFail("Expected validation failure")
        } catch { }
        XCTAssertTrue(keys.allValues.isEmpty)
        XCTAssertEqual(keys.insertCount, 1)
    }

    func testTwoStoreInstancesReloadBeforeSavingAndRejectDuplicateRecords() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let first = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let second = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let personal = try await first.createProfile(kind: .personal, displayName: "Name")
        _ = try await second.createProfile(kind: .professional, displayName: "Work")
        try await first.selectActive(profileID: personal.id)
        let snapshot = try await second.snapshot()
        XCTAssertEqual(snapshot.profiles.count, 2)
        XCTAssertEqual(snapshot.activeProfileID, personal.id)
        var metadata = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let records = try XCTUnwrap(metadata["profiles"] as? [[String: Any]])
        metadata["profiles"] = records + [records[0]]
        try JSONSerialization.data(withJSONObject: metadata).write(to: url)
        await expect(.invalidMetadata) { _ = try await second.snapshot() }
    }

    private func expect(_ expectedError: LeonardoIDProfileStore.StoreError, operation: () async throws -> Void) async {
        do { try await operation(); XCTFail("Expected \(expectedError)") }
        catch { XCTAssertEqual(error as? LeonardoIDProfileStore.StoreError, expectedError) }
    }
}

private final class TestProtectedKeys: LeonardoIDProtectedKeyStorage, @unchecked Sendable {
    enum Failure: Error { case duplicate, locked }
    private let lock = NSLock()
    private var values: [String: Data] = [:]
    private var failReads = false
    private var inserts = 0
    var allValues: [Data] { lock.withLock { Array(values.values) } }
    var insertCount: Int { lock.withLock { inserts } }
    func setReadFailure(_ fail: Bool) { lock.withLock { failReads = fail } }
    func privateKey(reference: String) throws -> Data? {
        try lock.withLock {
            if failReads { throw Failure.locked }
            return values[reference]
        }
    }
    func insertPrivateKey(_ bytes: Data, reference: String) throws {
        try lock.withLock {
            guard values[reference] == nil else { throw Failure.duplicate }
            values[reference] = bytes
            inserts += 1
        }
    }
    func removePrivateKey(reference: String) throws {
        lock.withLock { _ = values.removeValue(forKey: reference) }
    }
}
