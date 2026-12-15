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
