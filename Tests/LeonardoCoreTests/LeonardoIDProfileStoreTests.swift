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
        XCTAssertEqual(Set(record.keys), ["kind", "publicCard", "keyReference", "originalCard", "transitions"])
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
        try Data(repeating: 0, count: 262_145).write(to: url)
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

    func testRecoveryExportsFreshSecretsAndRestoresExactCardWithoutSelecting() async throws {
        let sourceURL = location()
        let destinationURL = location()
        defer { clean(sourceURL); clean(destinationURL) }
        let source = LeonardoIDProfileStore(metadataURL: sourceURL, keys: TestProtectedKeys())
        let original = try await source.createProfile(kind: .professional, displayName: "Studio", contactEmail: "a@b.com")
        try await source.selectActive(profileID: original.id)
        let backup = try await source.exportRecovery(profileID: original.id)
        let another = try await source.exportRecovery(profileID: original.id)
        XCTAssertEqual(backup.recoveryCode.utf8.count, 64)
        XCTAssertTrue(backup.recoveryCode.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) })
        XCTAssertNotEqual(backup.recoveryCode, another.recoveryCode)
        XCTAssertNotEqual(backup.encryptedBytes, another.encryptedBytes)
        XCTAssertFalse(String(describing: backup).contains(backup.recoveryCode))
        XCTAssertFalse(String(reflecting: backup).contains(backup.recoveryCode))
        let destinationKeys = TestProtectedKeys()
        let destination = LeonardoIDProfileStore(metadataURL: destinationURL, keys: destinationKeys)
        let restored = try await destination.restoreRecovery(encryptedBytes: backup.encryptedBytes, recoveryCode: backup.recoveryCode)
        XCTAssertEqual(restored, original)
        XCTAssertEqual(restored.card.wireBytes, original.card.wireBytes)
        let snapshot = try await destination.snapshot()
        XCTAssertNil(snapshot.activeProfileID)
        XCTAssertEqual(destinationKeys.allValues.count, 1)
        let metadata = try Data(contentsOf: destinationURL)
        XCTAssertFalse(String(decoding: metadata, as: UTF8.self).contains(backup.recoveryCode))
    }

    func testIndependentNodeRecoveryFixture() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let profile = try await store.restoreRecovery(encryptedBytes: nodeBackup(), recoveryCode: String(repeating: "ab", count: 32))
        XCTAssertEqual(profile.kind, .professional)
        XCTAssertEqual(profile.card.displayName, "Leonardo Test")
        XCTAssertEqual(profile.card.contactEmail, "leo@example.com")
        XCTAssertEqual(profile.id, "56475aa75463474c0285df5dbf2bcab73da651358839e9b77481b2eab107708c")
        let exactCard = "4c494443415244010103a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8"
            + "000d4c656f6e6172646f2054657374000f6c656f406578616d706c652e636f6d"
            + "bc6682aa4d0745da374f6866918670865e11eecb1b31882e7cee39a88c2925b842e1f32007bcb113ee139c3702357d2ed17a02b3757046a7819e66c6971b9e07"
        XCTAssertEqual(profile.card.wireBytes.map { String(format: "%02x", $0) }.joined(), exactCard)
        XCTAssertEqual(keys.allValues, [Data(0..<32)])
    }

    func testRecoveryWrongCodesTamperingTruncationAndBoundsNeverMutate() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let bytes = try nodeBackup()
        for code in ["", "password", String(repeating: "AB", count: 32), String(repeating: "ac", count: 32)] {
            do {
                _ = try await store.restoreRecovery(encryptedBytes: bytes, recoveryCode: code)
                XCTFail("Invalid or wrong recovery code accepted")
            } catch { }
        }
        for offset in bytes.indices {
            var changed = bytes
            changed[offset] ^= 1
            do {
                _ = try await store.restoreRecovery(encryptedBytes: changed, recoveryCode: String(repeating: "ab", count: 32))
                XCTFail("Tampered backup accepted at \(offset)")
            } catch { }
        }
        for count in 0..<bytes.count {
            XCTAssertThrowsError(try LeonardoIDRecoveryCodec.open(Data(bytes.prefix(count)), recoveryCode: String(repeating: "ab", count: 32)))
        }
        XCTAssertThrowsError(try LeonardoIDRecoveryCodec.open(Data(repeating: 0, count: 561), recoveryCode: String(repeating: "ab", count: 32)))
        XCTAssertTrue(keys.allValues.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testRecoveryRepairsOnlyIdenticalMissingKeyPreservingSelection() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let unrelated = try await store.createProfile(kind: .personal, displayName: "Unrelated")
        try await store.selectActive(profileID: unrelated.id)
        let code = String(repeating: "ab", count: 32)
        let profile = try await store.restoreRecovery(encryptedBytes: nodeBackup(), recoveryCode: code)
        let reference = "leonardo-id-v1-" + profile.id
        let beforeConflict = try Data(contentsOf: url)
        do {
            _ = try await store.restoreRecovery(encryptedBytes: nodeBackup(), recoveryCode: code)
            XCTFail("Existing key must not be overwritten")
        } catch { XCTAssertEqual(error as? LeonardoIDRecoveryError, .conflict) }
        XCTAssertEqual(try Data(contentsOf: url), beforeConflict)
        try keys.removePrivateKey(reference: reference)
        let repaired = try await store.restoreRecovery(encryptedBytes: nodeBackup(), recoveryCode: code)
        XCTAssertEqual(repaired, profile)
        XCTAssertEqual(try Data(contentsOf: url), beforeConflict)
        let snapshot = try await store.snapshot()
        XCTAssertEqual(snapshot.activeProfileID, unrelated.id)
        XCTAssertEqual(snapshot.profiles.count, 2)
        try keys.removePrivateKey(reference: reference)
        let changedCard = try LeonardoIDPublicCard.sign(displayName: "Different name", using: Curve25519.Signing.PrivateKey(rawRepresentation: Data(0..<32)))
        let conflicting = try LeonardoIDRecoveryCodec.seal(kind: .professional, privateKey: Data(0..<32), card: changedCard)
        do {
            _ = try await store.restoreRecovery(encryptedBytes: conflicting.encryptedBytes, recoveryCode: conflicting.recoveryCode)
            XCTFail("Different card for existing fingerprint must not overwrite metadata")
        } catch { XCTAssertEqual(error as? LeonardoIDRecoveryError, .conflict) }
        XCTAssertNil(try keys.privateKey(reference: reference))
        XCTAssertEqual(try Data(contentsOf: url), beforeConflict)
    }

    func testAuthenticatedRecoveryWithInvalidKindOrMismatchedSeedIsRejected() throws {
        let recovered = try LeonardoIDRecoveryCodec.open(nodeBackup(), recoveryCode: String(repeating: "ab", count: 32))
        let encryptionKey = SymmetricKey(data: Data(repeating: 0xab, count: 32))
        let header = Data("LIDBACK".utf8) + Data([1])
        for (kind, seed) in [(UInt8(2), Data(0..<32)), (UInt8(1), Data(repeating: 42, count: 32))] {
            let plaintext = Data([kind]) + seed + recovered.card.wireBytes
            let sealed = try AES.GCM.seal(plaintext, using: encryptionKey, authenticating: header)
            let backup = header + (try XCTUnwrap(sealed.combined))
            XCTAssertThrowsError(try LeonardoIDRecoveryCodec.open(backup, recoveryCode: String(repeating: "ab", count: 32)))
        }
    }

    func testRecoveryPersistenceFailureRollsBackInsertedKey() async throws {
        let root = location()
        defer { clean(root) }
        try FileManager.default.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("blocking file".utf8).write(to: root)
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: root.appendingPathComponent("profiles.json"), keys: keys)
        do {
            _ = try await store.restoreRecovery(encryptedBytes: nodeBackup(), recoveryCode: String(repeating: "ab", count: 32))
            XCTFail("Expected persistence failure")
        } catch { }
        XCTAssertEqual(keys.insertCount, 1)
        XCTAssertTrue(keys.allValues.isEmpty)
    }

    func testPlannedRotationPersistsHistoryClearsOnlyRotatingSelectionAndRetainsKeys() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let original = try await store.createProfile(kind: .professional, displayName: "Studio", contactEmail: "a@b.com")
        let other = try await store.createProfile(kind: .personal, displayName: "Personal")
        try await store.selectActive(profileID: original.id)
        let first = try await store.rotateProfile(profileID: original.id)
        XCTAssertNotEqual(first.id, original.id)
        XCTAssertEqual(first.kind, original.kind)
        XCTAssertEqual(first.card.displayName, original.card.displayName)
        XCTAssertEqual(first.card.contactEmail, original.card.contactEmail)
        XCTAssertEqual(first.orderedCards, [original.card, first.card])
        XCTAssertEqual(first.historicalCards, [original.card])
        let afterFirst = try await store.snapshot()
        XCTAssertNil(afterFirst.activeProfileID)
        try await store.selectActive(profileID: other.id)
        let second = try await store.rotateProfile(profileID: first.id)
        let reopened = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        keys.clearReadReferences()
        let restored = try await reopened.snapshot()
        XCTAssertEqual(restored.profiles.first, second)
        XCTAssertEqual(second.orderedCards, [original.card, first.card, second.card])
        XCTAssertEqual(restored.activeProfileID, other.id)
        XCTAssertEqual(second.rotationHistory.transitions.count, 2)
        XCTAssertEqual(keys.allValues.count, 4)
        XCTAssertFalse(keys.readReferences.contains("leonardo-id-v1-" + original.id))
        XCTAssertFalse(keys.readReferences.contains("leonardo-id-v1-" + first.id))
    }

    func testHistoricalIdentityCannotBeSelectedExportedRotatedOrRecoveredEvenWithoutItsKey() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let old = try await store.createProfile(kind: .personal, displayName: "Name")
        let backup = try await store.exportRecovery(profileID: old.id)
        let rotated = try await store.rotateProfile(profileID: old.id)
        let before = try Data(contentsOf: url)
        await expect(.unknownProfile) { try await store.selectActive(profileID: old.id) }
        await expect(.unknownProfile) { _ = try await store.exportRecovery(profileID: old.id) }
        await expect(.unknownProfile) { _ = try await store.rotateProfile(profileID: old.id) }
        try keys.removePrivateKey(reference: "leonardo-id-v1-" + old.id)
        do {
            _ = try await store.restoreRecovery(encryptedBytes: backup.encryptedBytes, recoveryCode: backup.recoveryCode)
            XCTFail("Historical key must never be re-enabled")
        } catch { XCTAssertEqual(error as? LeonardoIDRecoveryError, .conflict) }
        XCTAssertEqual(try Data(contentsOf: url), before)
        let snapshot = try await store.snapshot()
        XCTAssertEqual(snapshot.profiles.first, rotated)
        XCTAssertEqual(keys.allValues.count, 1)
    }

    func testRotationFailureRollsBackNewKeyAndPreservesCurrentMetadataAndSelection() async throws {
        let url = location()
        defer { clean(url) }
        let saved = url.deletingLastPathComponent().appendingPathComponent("saved.json")
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let profile = try await store.createProfile(kind: .personal, displayName: "Name")
        try await store.selectActive(profileID: profile.id)
        let before = try Data(contentsOf: url)
        keys.onNextInsert {
            try? FileManager.default.moveItem(at: url, to: saved)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        }
        do {
            _ = try await store.rotateProfile(profileID: profile.id)
            XCTFail("Directory must block atomic metadata replacement")
        } catch { }
        XCTAssertEqual(keys.allValues.count, 1)
        XCTAssertEqual(try Data(contentsOf: saved), before)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: saved, to: url)
        let snapshot = try await store.snapshot()
        XCTAssertEqual(snapshot.activeProfile, profile)
        XCTAssertTrue(snapshot.profiles[0].historicalCards.isEmpty)
    }

    func testStrippedTamperedHistoryAndDuplicateHistoricalFingerprintAreRejected() async throws {
        let url = location()
        defer { clean(url) }
        let keys = TestProtectedKeys()
        let store = LeonardoIDProfileStore(metadataURL: url, keys: keys)
        let original = try await store.createProfile(kind: .personal, displayName: "Name")
        let initialObject = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let initialRecord = try XCTUnwrap((initialObject["profiles"] as? [[String: Any]])?.first)
        _ = try await store.rotateProfile(profileID: original.id)
        let originalBytes = try Data(contentsOf: url)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: originalBytes) as? [String: Any])
        let record = try XCTUnwrap((object["profiles"] as? [[String: Any]])?.first)
        var variants: [[String: Any]] = []
        var stripped = record
        stripped["transitions"] = []
        variants.append(stripped)
        var noAnchor = record
        noAnchor.removeValue(forKey: "originalCard")
        variants.append(noAnchor)
        var changed = record
        var transition = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap((record["transitions"] as? [String])?.first)))
        transition[transition.count - 1] ^= 1
        changed["transitions"] = [transition.base64EncodedString()]
        variants.append(changed)
        for variant in variants {
            var invalid = object
            invalid["profiles"] = [variant]
            try JSONSerialization.data(withJSONObject: invalid).write(to: url)
            do { _ = try await store.snapshot(); XCTFail("Invalid history accepted") } catch { }
        }
        var duplicates = object
        duplicates["profiles"] = [record, initialRecord]
        try JSONSerialization.data(withJSONObject: duplicates).write(to: url)
        await expect(.invalidMetadata) { _ = try await store.snapshot() }
        XCTAssertEqual(keys.allValues.count, 2)
    }

    func testRecoveryOfRotatedCurrentCardDoesNotClaimHistory() async throws {
        let sourceURL = location(), destinationURL = location()
        defer { clean(sourceURL); clean(destinationURL) }
        let source = LeonardoIDProfileStore(metadataURL: sourceURL, keys: TestProtectedKeys())
        let original = try await source.createProfile(kind: .personal, displayName: "Name")
        let rotated = try await source.rotateProfile(profileID: original.id)
        let backup = try await source.exportRecovery(profileID: rotated.id)
        let destination = LeonardoIDProfileStore(metadataURL: destinationURL, keys: TestProtectedKeys())
        let restored = try await destination.restoreRecovery(encryptedBytes: backup.encryptedBytes, recoveryCode: backup.recoveryCode)
        XCTAssertEqual(restored.card, rotated.card)
        XCTAssertEqual(restored.orderedCards, [rotated.card])
        XCTAssertTrue(restored.historicalCards.isEmpty)
    }

    private func nodeBackup() throws -> Data {
        try XCTUnwrap(Data(base64Encoded: "TElEQkFDSwEBAgMEBQYHCAkKCwxDOVCYx2tA6A/LO4Lw7xmE7AVWYSs5MkSSaxor/WkknKMMHCtG0IYW/8QvyMPeJui6hblYGgcMzXpyKv3pkv775pBey9MCzPkUaOFLGUmw4Bt04xG6leUATyvNsT6OR3EsBBKPmLU/pqxc5BcjD38SS90FRpv7VJyEoSYqwwLPnfg0LAS3ik4ZNgdy2HI0Lrm0/WSX/kjBLzrUPcn6AOO228P16//A94ZH0HJZiXPHhs0fr2RFhTdT6/8="))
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
    private var reads: [String] = []
    private var insertAction: (@Sendable () -> Void)?
    var allValues: [Data] { lock.withLock { Array(values.values) } }
    var insertCount: Int { lock.withLock { inserts } }
    var readReferences: [String] { lock.withLock { reads } }
    func clearReadReferences() { lock.withLock { reads.removeAll() } }
    func onNextInsert(_ action: @escaping @Sendable () -> Void) { lock.withLock { insertAction = action } }
    func setReadFailure(_ fail: Bool) { lock.withLock { failReads = fail } }
    func privateKey(reference: String) throws -> Data? {
        try lock.withLock {
            reads.append(reference)
            if failReads { throw Failure.locked }
            return values[reference]
        }
    }
    func insertPrivateKey(_ bytes: Data, reference: String) throws {
        try lock.withLock {
            guard values[reference] == nil else { throw Failure.duplicate }
            values[reference] = bytes
            inserts += 1
            let action = insertAction
            insertAction = nil
            action?()
        }
    }
    func removePrivateKey(reference: String) throws {
        lock.withLock { _ = values.removeValue(forKey: reference) }
    }
}
