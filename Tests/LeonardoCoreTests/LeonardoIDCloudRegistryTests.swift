import CryptoKit
import XCTest
@testable import LeonardoCore

final class LeonardoIDCloudRegistryTests: XCTestCase {
    actor Database: LeonardoIDPrivateRegistryDatabase {
        var record: LeonardoIDCloudRegistryRecord?
        var reads = 0
        var failReads = false
        var raceSave = false
        var secondRead: Data?
        func configure(bytes: Data? = nil, failReads: Bool = false, raceSave: Bool = false, secondRead: Data? = nil) {
            if let bytes { record = .init(bytes: bytes, version: Data([1])) }
            self.failReads = failReads; self.raceSave = raceSave; self.secondRead = secondRead
        }
        func fetch(recordName: String) throws -> LeonardoIDCloudRegistryRecord? {
            reads += 1
            if failReads { throw LeonardoIDCloudRegistryError.unavailable }
            if reads == 2, let secondRead { record = .init(bytes: secondRead, version: Data([2])) }
            return record
        }
        func save(recordName: String, bytes: Data, version: Data?) throws {
            if raceSave { record = record.map { .init(bytes: $0.bytes, version: Data([99])) } }
            guard version == record?.version else { throw LeonardoIDCloudRegistryError.conflict }
            record = LeonardoIDCloudRegistryRecord(bytes: bytes, version: Data(UUID().uuidString.utf8))
        }
    }

    func testFreshReadsAndConditionalPublication() async throws {
        let key = Curve25519.Signing.PrivateKey()
        let profile = Data(repeating: 42, count: 32)
        let database = Database()
        let source = try LeonardoIDCloudRegistry(profileFingerprint: profile, authorityPublicKey: key.publicKey.rawRepresentation, database: database)
        let initial = try LeonardoIDDeviceRegistry.sign(profileFingerprint: profile, revision: 1, devices: [], authorityKey: key)
        try await source.bootstrap(initial.wireBytes)
        for nonce in [Data([1]), Data([2])] {
            let response = try await source.fetchLatest(context: nonce)
            XCTAssertEqual(response.context, nonce)
            XCTAssertEqual(response.registryBytes, initial.wireBytes)
        }
        let next = try initial.enrolling(devicePublicKey: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation, authorityKey: key)
        try await source.publish(next.wireBytes, replacing: initial.payloadDigest)
        do {
            try await source.publish(next.wireBytes, replacing: initial.payloadDigest)
            XCTFail("Stale publication accepted")
        } catch LeonardoIDCloudRegistryError.conflict { }
        let reads = await database.reads
        XCTAssertEqual(reads, 5)
    }
    func testReadOnlyLostAcknowledgmentReconciliation() async throws {
        let key = Curve25519.Signing.PrivateKey()
        let profile = Data(repeating: 42, count: 32)
        let initial = try LeonardoIDDeviceRegistry.sign(profileFingerprint: profile, revision: 1, devices: [], authorityKey: key)
        let next = try initial.enrolling(devicePublicKey: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation, authorityKey: key)
        let db = Database()
        let source = try LeonardoIDCloudRegistry(profileFingerprint: profile, authorityPublicKey: key.publicKey.rawRepresentation, database: db)
        var state = try await source.reconcilePublication(initial.wireBytes, replacing: nil)
        XCTAssertEqual(state, .retryable)
        state = try await source.reconcilePublication(next.wireBytes, replacing: initial.payloadDigest)
        XCTAssertEqual(state, .conflicting)
        await db.configure(bytes: initial.wireBytes)
        do { _ = try await source.reconcilePublication(initial.wireBytes, replacing: initial.payloadDigest); XCTFail("Revision-one predecessor accepted") }
        catch LeonardoIDDeviceError.invalidRevision { }
        // Request never committed; exact predecessor is still current.
        await db.configure(bytes: initial.wireBytes)
        state = try await source.reconcilePublication(next.wireBytes, replacing: initial.payloadDigest)
        XCTAssertEqual(state, .retryable)
        // Request committed but its acknowledgment was lost.
        await db.configure(bytes: next.wireBytes)
        state = try await source.reconcilePublication(next.wireBytes, replacing: initial.payloadDigest)
        XCTAssertEqual(state, .confirmed)
        let competing = try initial.enrolling(devicePublicKey: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation, authorityKey: key)
        await db.configure(bytes: competing.wireBytes)
        state = try await source.reconcilePublication(next.wireBytes, replacing: initial.payloadDigest)
        XCTAssertEqual(state, .conflicting)
        let record = await db.record
        XCTAssertEqual(record?.bytes, competing.wireBytes)
        await db.configure(bytes: Data([0]))
        do { _ = try await source.reconcilePublication(next.wireBytes, replacing: initial.payloadDigest); XCTFail("Malformed server state accepted") }
        catch is LeonardoIDDeviceError { }
        await db.configure(failReads: true)
        do { _ = try await source.reconcilePublication(next.wireBytes, replacing: initial.payloadDigest); XCTFail("Unavailable state accepted") }
        catch LeonardoIDCloudRegistryError.unavailable { }
    }

    func testReconciliationCannotAuthorizeDroppingOrReactivatingTombstones() async throws {
        let key = Curve25519.Signing.PrivateKey()
        let profile = Data(repeating: 42, count: 32)
        let device = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        let current = try LeonardoIDDeviceRegistry.sign(profileFingerprint: profile, revision: 3,
            devices: [.init(publicKey: device, status: .revoked)], authorityKey: key)
        let db = Database()
        await db.configure(bytes: current.wireBytes)
        let source = try LeonardoIDCloudRegistry(profileFingerprint: profile, authorityPublicKey: key.publicKey.rawRepresentation, database: db)
        for devices in [[], [LeonardoIDDeviceRegistry.Device(publicKey: device, status: .active)]] {
            let intended = try LeonardoIDDeviceRegistry.sign(profileFingerprint: profile, revision: 4, devices: devices, authorityKey: key)
            do { _ = try await source.reconcilePublication(intended.wireBytes, replacing: current.payloadDigest); XCTFail("Unsafe retry accepted") }
            catch is LeonardoIDDeviceError { }
        }
        let record = await db.record
        XCTAssertEqual(record?.bytes, current.wireBytes)
    }

    func testReadFailuresAndUntrustedPayloads() async throws {
        let key = Curve25519.Signing.PrivateKey()
        let profile = Data(repeating: 42, count: 32)
        let db = Database()
        let source = try LeonardoIDCloudRegistry(profileFingerprint: profile, authorityPublicKey: key.publicKey.rawRepresentation, database: db)
        await db.configure(failReads: true)
        do { _ = try await source.fetchLatest(context: Data()); XCTFail("Read failure accepted") }
        catch LeonardoIDCloudRegistryError.unavailable { }
        await db.configure(bytes: Data([0]))
        do { _ = try await source.fetchLatest(context: Data()); XCTFail("Malformed bytes accepted") }
        catch is LeonardoIDDeviceError { }
        let foreign = try LeonardoIDDeviceRegistry.sign(profileFingerprint: Data(repeating: 43, count: 32), revision: 1, devices: [], authorityKey: key)
        await db.configure(bytes: foreign.wireBytes)
        do { _ = try await source.fetchLatest(context: Data()); XCTFail("Foreign pin accepted") }
        catch LeonardoIDDeviceError.wrongAnchor { }
    }

    func testConditionalSaveRaceIsNotRetried() async throws {
        let key = Curve25519.Signing.PrivateKey()
        let profile = Data(repeating: 42, count: 32)
        let current = try LeonardoIDDeviceRegistry.sign(profileFingerprint: profile, revision: 1, devices: [], authorityKey: key)
        let next = try current.enrolling(devicePublicKey: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation, authorityKey: key)
        let db = Database()
        await db.configure(bytes: current.wireBytes, raceSave: true)
        let source = try LeonardoIDCloudRegistry(profileFingerprint: profile, authorityPublicKey: key.publicKey.rawRepresentation, database: db)
        do { try await source.publish(next.wireBytes, replacing: current.payloadDigest); XCTFail("Race overwritten") }
        catch LeonardoIDCloudRegistryError.conflict { }
        let reads = await db.reads
        XCTAssertEqual(reads, 1)
        let record = await db.record
        XCTAssertEqual(record?.bytes, current.wireBytes)
    }

    func testRevocationOnFinalDirectReadPreventsOperation() async throws {
        let key = Curve25519.Signing.PrivateKey()
        let device = CloudProofDevice()
        let profile = Data(repeating: 42, count: 32)
        let current = try LeonardoIDDeviceRegistry.sign(profileFingerprint: profile, revision: 1, devices: [], authorityKey: key)
            .enrolling(devicePublicKey: device.publicKey, authorityKey: key)
        let revoked = try current.revoking(devicePublicKey: device.publicKey, authorityKey: key)
        let db = Database()
        await db.configure(bytes: current.wireBytes, secondRead: revoked.wireBytes)
        let source = try LeonardoIDCloudRegistry(profileFingerprint: profile, authorityPublicKey: key.publicKey.rawRepresentation, database: db)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try LeonardoIDDeviceRegistryStore(fileURL: folder.appendingPathComponent("registry"), profileFingerprint: profile, authorityPublicKey: key.publicKey.rawRepresentation)
        do {
            _ = try await store.performOperation(operationDigest: Data(repeating: 1, count: 32), device: device, source: source) { XCTFail("Revoked operation executed") }
            XCTFail("Revocation missed")
        } catch LeonardoIDDeviceError.staleOperation { }
        let reads = await db.reads
        XCTAssertEqual(reads, 2)
    }

}

private struct CloudProofDevice: LeonardoIDDeviceProofSigner {
    let key = Curve25519.Signing.PrivateKey()
    var publicKey: Data { key.publicKey.rawRepresentation }
    func proof(for challenge: LeonardoIDDeviceOperationChallenge) throws -> Data {
        try key.signature(for: challenge.canonicalPayload)
    }
}
