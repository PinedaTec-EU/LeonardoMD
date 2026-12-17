import CryptoKit
import Foundation
import XCTest
@testable import LeonardoCore

final class LeonardoIDRoleCustodyTests: XCTestCase {
    private final class Keys: LeonardoIDProtectedKeyStorage, @unchecked Sendable {
        let lock = NSLock()
        var values: [String: Data] = [:]
        var locked = false
        var refuseRemoval = false
        func privateKey(reference: String) throws -> Data? {
            lock.lock(); defer { lock.unlock() }; if locked { throw LeonardoIDDeviceError.staleOperation }; return values[reference]
        }
        func insertPrivateKey(_ bytes: Data, reference: String) throws {
            lock.lock(); defer { lock.unlock() }
            guard values[reference] == nil else { throw LeonardoIDCustodyError.existingRegistry }
            values[reference] = bytes
        }
        func removePrivateKey(reference: String) throws {
            lock.lock(); defer { lock.unlock() }; if refuseRemoval { throw LeonardoIDDeviceError.staleOperation }; values.removeValue(forKey: reference)
        }
    }

    private struct FreshFile: LeonardoIDFreshRegistrySource {
        let url: URL
        func fetchLatest(context: Data) async throws -> LeonardoIDFreshRegistryResponse {
            LeonardoIDFreshRegistryResponse(context: context, registryBytes: try Data(contentsOf: url))
        }
    }

    func testRecoveryDoesNotRestoreRolesAndOperationsObserveRevocation() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let profiles = LeonardoIDProfileStore(metadataURL: directory.appendingPathComponent("profiles"), keys: Keys())
        let profile = try await profiles.createProfile(kind: .personal, displayName: "Test")
        let fingerprint = Data(SHA256.hash(data: profile.card.publicKey))
        let url = directory.appendingPathComponent("registry")
        let authorityKeys = Keys(), deviceKeys = Keys()
        let admin = try await LeonardoIDRegistryAuthority.create(reference: "admin", profileFingerprint: fingerprint, registryURL: url, storage: authorityKeys)
        let device = try LeonardoIDLocalDevice.create(reference: "device", profileFingerprint: fingerprint, authorityPublicKey: admin.publicKey, storage: deviceKeys)
        _ = try await admin.enroll(devicePublicKey: device.publicKey)
        let verifier = try LeonardoIDDeviceRegistryStore(fileURL: directory.appendingPathComponent("verifier"), profileFingerprint: fingerprint, authorityPublicKey: admin.publicKey)
        let first = try await verifier.performOperation(operationDigest: Data(repeating: 4, count: 32), device: device, source: FreshFile(url: url), operation: {})
        XCTAssertEqual(first, .performed)
        _ = try await admin.revoke(devicePublicKey: device.publicKey)
        let reopened = try LeonardoIDLocalDevice(reference: "device", profileFingerprint: fingerprint, authorityPublicKey: admin.publicKey, expectedPublicKey: device.publicKey, storage: deviceKeys)
        let denied = try await verifier.performOperation(operationDigest: Data(repeating: 4, count: 32), device: reopened, source: FreshFile(url: url), operation: { XCTFail("Revoked") })
        XCTAssertEqual(denied, .denied)
        let backup = try await profiles.exportRecovery(profileID: profile.id)
        let destinationKeys = Keys()
        let restoredProfiles = LeonardoIDProfileStore(metadataURL: directory.appendingPathComponent("restored"), keys: destinationKeys)
        _ = try await restoredProfiles.restoreRecovery(encryptedBytes: backup.encryptedBytes, recoveryCode: backup.recoveryCode)
        XCTAssertThrowsError(try LeonardoIDLocalDevice(reference: "device", profileFingerprint: fingerprint, authorityPublicKey: admin.publicKey, expectedPublicKey: device.publicKey, storage: destinationKeys))
        do {
            _ = try await LeonardoIDRegistryAuthority.open(reference: "admin", profileFingerprint: fingerprint, expectedPublicKey: admin.publicKey, registryURL: url, storage: destinationKeys)
            XCTFail("Recovery restored authority")
        } catch { XCTAssertEqual(error as? LeonardoIDCustodyError, .missingKey) }
    }

    func testCreateFailureAndFailClosedReopen() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let blocker = directory.appendingPathComponent("file")
        try Data().write(to: blocker)
        let keys = Keys()
        keys.values["unrelated"] = Data(repeating: 7, count: 32)
        let profile = Data(repeating: 1, count: 32)
        do {
            _ = try await LeonardoIDRegistryAuthority.create(reference: "admin", profileFingerprint: profile, registryURL: blocker.appendingPathComponent("registry"), storage: keys)
            XCTFail("Invalid location")
        } catch { XCTAssertEqual(keys.values.count, 1) }
        keys.refuseRemoval = true
        do {
            _ = try await LeonardoIDRegistryAuthority.create(reference: "admin", profileFingerprint: profile, registryURL: blocker.appendingPathComponent("registry"), storage: keys)
            XCTFail("Invalid location")
        } catch { XCTAssertEqual(error as? LeonardoIDCustodyError, .rollbackFailed) }
        let deviceKeys = Keys()
        let authority = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        let device = try LeonardoIDLocalDevice.create(reference: "device", profileFingerprint: profile, authorityPublicKey: authority, storage: deviceKeys)
        XCTAssertThrowsError(try LeonardoIDLocalDevice.create(reference: "device", profileFingerprint: profile, authorityPublicKey: authority, storage: deviceKeys))
        deviceKeys.locked = true
        XCTAssertThrowsError(try LeonardoIDLocalDevice(reference: "device", profileFingerprint: profile, authorityPublicKey: authority, expectedPublicKey: device.publicKey, storage: deviceKeys))
        deviceKeys.locked = false
        deviceKeys.values = deviceKeys.values.mapValues { _ in Curve25519.Signing.PrivateKey().rawRepresentation }
        XCTAssertThrowsError(try LeonardoIDLocalDevice(reference: "device", profileFingerprint: profile, authorityPublicKey: authority, expectedPublicKey: device.publicKey, storage: deviceKeys)) { error in
            XCTAssertEqual(error as? LeonardoIDCustodyError, .mismatchedKey)
        }
        XCTAssertThrowsError(try LeonardoIDLocalDevice.create(reference: "other", profileFingerprint: Data(SHA256.hash(data: authority)), authorityPublicKey: authority, storage: Keys()))
        let goodURL = directory.appendingPathComponent("good")
        let adminKeys = Keys()
        let admin = try await LeonardoIDRegistryAuthority.create(reference: "admin", profileFingerprint: profile, registryURL: goodURL, storage: adminKeys)
        try FileManager.default.removeItem(at: goodURL)
        do {
            _ = try await LeonardoIDRegistryAuthority.open(reference: "admin", profileFingerprint: profile, expectedPublicKey: admin.publicKey, registryURL: goodURL, storage: adminKeys)
            XCTFail("Missing registry")
        } catch { XCTAssertEqual(error as? LeonardoIDCustodyError, .missingKey) }
    }

    func testRevocationSurvivesReopeningAndIssuanceUsesLatestRoster() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("registry")
        let keys = Keys()
        let profile = Data(SHA256.hash(data: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation))
        let admin = try await LeonardoIDRegistryAuthority.create(reference: "admin", profileFingerprint: profile, registryURL: url, storage: keys)
        let device = try LeonardoIDLocalDevice.create(reference: "device", profileFingerprint: profile, authorityPublicKey: admin.publicKey, storage: keys)
        let reopened = try await LeonardoIDRegistryAuthority.open(reference: "admin", profileFingerprint: profile, expectedPublicKey: admin.publicKey, registryURL: url, storage: keys)
        _ = try await admin.enroll(devicePublicKey: device.publicKey)
        let revoked = try await reopened.revoke(devicePublicKey: device.publicKey)
        XCTAssertEqual(revoked.revision, 3)
        let again = try await LeonardoIDRegistryAuthority.open(reference: "admin", profileFingerprint: profile, expectedPublicKey: admin.publicKey, registryURL: url, storage: keys)
        do { _ = try await again.enroll(devicePublicKey: device.publicKey); XCTFail("Reactivation") }
        catch { XCTAssertEqual(error as? LeonardoIDDeviceError, .reactivatedDevice) }
        XCTAssertThrowsError(try LeonardoIDLocalDevice(reference: "device", profileFingerprint: Data(repeating: 9, count: 32), authorityPublicKey: admin.publicKey, expectedPublicKey: device.publicKey, storage: keys))
        XCTAssertThrowsError(try LeonardoIDLocalDevice(reference: "device", profileFingerprint: profile, authorityPublicKey: admin.publicKey, expectedPublicKey: device.publicKey, storage: Keys()))
    }

    func testDeviceRejectsOtherScopeAndSignsExpectedChallenge() async throws {
        let profile = Data(repeating: 1, count: 32)
        let authority = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        let device = try LeonardoIDLocalDevice.create(reference: "device", profileFingerprint: profile, authorityPublicKey: authority, storage: Keys())
        let context = Data("LIDFRE".utf8) + Data([1, 1]) + profile + authority + Data(repeating: 2, count: 64) + device.publicKey
        let challenge = LeonardoIDDeviceOperationChallenge(context: context, registryDigest: Data(repeating: 3, count: 32))
        let proof = try await device.proof(for: challenge)
        XCTAssertTrue(try Curve25519.Signing.PublicKey(rawRepresentation: device.publicKey).isValidSignature(proof, for: challenge.canonicalPayload))
        let bad = LeonardoIDDeviceOperationChallenge(context: Data(repeating: 0, count: 168), registryDigest: Data(repeating: 3, count: 32))
        do { _ = try await device.proof(for: bad); XCTFail("Wrong scope") }
        catch { XCTAssertEqual(error as? LeonardoIDDeviceError, .wrongContext) }
    }
}
