import CryptoKit
import Foundation
import XCTest
@testable import LeonardoCore

@MainActor
final class LeonardoIDGuidedSigningTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private func key(_ byte: UInt8) throws -> Curve25519.Signing.PrivateKey {
        try .init(rawRepresentation: Data(repeating: byte, count: 32))
    }
    private func fingerprint() throws -> Data { Data(SHA256.hash(data: try key(1).publicKey.rawRepresentation)) }
    private func registry(_ status: LeonardoIDDeviceRegistry.Status = .active, revision: UInt64 = 1,
                          credentialDevice: Data? = nil) throws -> LeonardoIDDeviceRegistry {
        var devices: [LeonardoIDDeviceRegistry.Device] = [.init(publicKey: try key(3).publicKey.rawRepresentation, status: status)]
        if let credentialDevice { devices.append(.init(publicKey: credentialDevice, status: .active)) }
        return try .sign(profileFingerprint: fingerprint(), revision: revision, devices: devices, authorityKey: key(2))
    }
    private func location() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("LeonardoIDSigning-\(UUID().uuidString)/registry.bin")
    }
    private func clean(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    private func fixture(credentialKey: Curve25519.Signing.PrivateKey? = nil) throws -> IDSigningFixture {
        let pair = LeonardoSigningKeyPair(credentialID: "test-credential", privateKey: try credentialKey ?? key(4))
        let profile = LeonardoSignerProfile(displayName: "Test signer", identity: .init(fullName: "Test signer", documentType: .other, documentNumber: "TEST-1"))
        let document = LeonardoDocument(body: "Reviewed signature {{field:signature}}", metadata: .init(
            formatVersion: LeonardoFormat.signingVersion,
            document: .init(id: "gated-signing-test", title: "Gated form", kind: .form, revision: 1,
                            signing: .init(positions: [.init(id: "signer", label: "Signer")])),
            fields: ["signature": .init(type: .rubric, signerPosition: "signer")]))
        var session = try LeonardoGuidedSigningSession(document: document, at: now)
        let authorization = try LeonardoSigningAuthorization(positionID: "signer", profileID: profile.id, credentialID: pair.credential.id,
                                                             confirmedAt: now, explicitlyConfirmed: true)
        try session.assign(positionID: "signer", profile: profile, credential: pair.credential, authorization: authorization, at: now)
        _ = try session.begin(positionID: "signer", document: document)
        let rubric = LeonardoRubric(strokes: [.init(color: "#000000", width: 2, style: .solid,
                                                   points: [.init(x: 1, y: 1), .init(x: 2, y: 2)])])
        try session.confirmLocation(positionID: "signer", fieldID: "signature", document: document, contextRead: true, rubric: rubric, at: now)
        return IDSigningFixture(session: session, document: document, pair: pair, profileID: profile.id,
                                trust: try LeonardoSigningTrustRegistry(credentials: [pair.credential]))
    }
    private func policy(_ fixture: IDSigningFixture, url: URL, source: any LeonardoIDFreshRegistrySource,
                        device: (any LeonardoIDDeviceProofSigner)? = nil,
                        profile: Data? = nil, signerID: UUID? = nil, credential: Data? = nil) throws -> LeonardoIDGuidedSigningPolicy {
        try .init(binding: .init(profileFingerprint: profile ?? fingerprint(), signerProfileID: signerID ?? fixture.profileID,
                                credentialPublicKey: credential ?? fixture.pair.credential.publicKey),
                  registryStore: .init(fileURL: url, profileFingerprint: fingerprint(), authorityPublicKey: key(2).publicKey.rawRepresentation),
                  device: device ?? IDSigningDevice(key: key(3)), source: source)
    }
    private func sign(_ fixture: IDSigningFixture, policy: LeonardoIDGuidedSigningPolicy) async throws -> LeonardoIDProtectedOperationResult<LeonardoIDGuidedSigningSuccess> {
        try await fixture.session.signWithLeonardoIDDevicePolicy(positionID: "signer", keyPair: fixture.pair, document: fixture.document,
                                                                trustStore: fixture.trust, at: now, policy: policy)
    }

    func testFreshGateSignsExactLegacyProofAndReturnsVerifiableUpdatedSession() async throws {
        let fixture = try fixture()
        let url = location()
        defer { clean(url) }
        let source = IDSigningSource(try registry().wireBytes)
        let device = try IDSigningDevice(key: key(3))
        let result = try await sign(fixture, policy: policy(fixture, url: url, source: source, device: device))
        guard case .performed(let signed) = result else { return XCTFail("Expected actual signing") }
        XCTAssertTrue(signed.session.isComplete)
        XCTAssertEqual(signed.session.positions["signer"]?.signature, signed.signature)
        XCTAssertEqual(LeonardoSignatureVerifier.verify(signed.signature, document: fixture.document, trustStore: fixture.trust), .valid)
        XCTAssertEqual(signed.session.signatureVerification(document: fixture.document, trustStore: fixture.trust)["signer"], .valid)
        var legacy = fixture.session
        let offline = try legacy.sign(positionID: "signer", keyPair: fixture.pair, document: fixture.document, trustStore: fixture.trust, at: now)
        XCTAssertEqual(try LeonardoSignatureVerifier.canonicalData(signed.signature.proof), try LeonardoSignatureVerifier.canonicalData(offline.proof))
        let expected = Data(SHA256.hash(data: Data("LIDSGN".utf8) + Data([1, 1]) + fixture.pair.credential.publicKey
                                      + (try LeonardoSignatureVerifier.canonicalData(signed.signature.proof))))
        let contexts = await source.contexts
        XCTAssertEqual(contexts.count, 2)
        XCTAssertTrue(contexts.allSatisfy { Data($0[104..<136]) == expected })
        XCTAssertEqual(device.publicKeyReadCount, 1)
        XCTAssertNil(fixture.session.positions["signer"]?.signature)
        XCTAssertTrue(fixture.session.completionOrder.isEmpty)
        XCTAssertEqual(signed.session.positions["signer"]?.assignment?.identityStatus, .declared)
    }

    func testWrongIdentitySignerOrCredentialBindingNeverSigns() async throws {
        let fixture = try fixture()
        let url = location()
        defer { clean(url) }
        let source = IDSigningSource(try registry().wireBytes)
        let cases = [try policy(fixture, url: url, source: source, profile: Data(repeating: 0, count: 32)),
                     try policy(fixture, url: url, source: source, signerID: UUID()),
                     try policy(fixture, url: url, source: source, credential: key(5).publicKey.rawRepresentation)]
        for policy in cases {
            do { _ = try await sign(fixture, policy: policy); XCTFail("Mismatched binding accepted") } catch { }
        }
        let contexts = await source.contexts
        XCTAssertTrue(contexts.isEmpty)
        XCTAssertNil(fixture.session.positions["signer"]?.signature)
    }

    func testSigningCredentialCannotReuseAuthorityDeviceProfileOrOtherRosterDeviceKey() async throws {
        for seed in UInt8(1)...UInt8(3) {
            let fixture = try fixture(credentialKey: key(seed))
            let url = location()
            defer { clean(url) }
            let source = IDSigningSource(try registry().wireBytes)
            do { _ = try await sign(fixture, policy: policy(fixture, url: url, source: source)); XCTFail("Role key reused") }
            catch { XCTAssertEqual(error as? LeonardoIDDeviceError, .roleKeyReuse) }
            XCTAssertNil(fixture.session.positions["signer"]?.signature)
        }
        let fixture = try fixture()
        let url = location()
        defer { clean(url) }
        let source = IDSigningSource(try registry(credentialDevice: fixture.pair.credential.publicKey).wireBytes)
        do { _ = try await sign(fixture, policy: policy(fixture, url: url, source: source)); XCTFail("Other device key reused") }
        catch { XCTAssertEqual(error as? LeonardoIDDeviceError, .roleKeyReuse) }
        XCTAssertNil(fixture.session.positions["signer"]?.signature)
    }

    func testRevokedOfflineAndSecondReadConnectivityLossLeaveOriginalUnsigned() async throws {
        let fixture = try fixture()
        for mode in 0..<3 {
            let url = location()
            defer { clean(url) }
            let source = IDSigningSource(try registry(mode == 0 ? .revoked : .active).wireBytes, successfulReads: mode == 1 ? 0 : (mode == 2 ? 1 : nil))
            let policy = try policy(fixture, url: url, source: source)
            let result = try await sign(fixture, policy: policy)
            switch result {
            case .performed: XCTFail("Signing must not occur")
            case .denied: XCTAssertEqual(mode, 0)
            case .deferred: XCTAssertNotEqual(mode, 0)
            }
            XCTAssertNil(fixture.session.positions["signer"]?.signature)
            XCTAssertTrue(fixture.session.completionOrder.isEmpty)
            XCTAssertEqual(fixture.session.positions["signer"]?.state, .readyToSign)
        }
    }

    func testCancellationAndRevocationDuringDeviceProofNeverSign() async throws {
        let fixture = try fixture()
        for cancelling in [true, false] {
            let url = location()
            defer { clean(url) }
            let source = IDSigningSource(try registry().wireBytes)
            let revoked = try registry(.revoked, revision: 2)
            let device = try IDSigningDevice(key: key(3), beforeProof: {
                if cancelling { withUnsafeCurrentTask { $0?.cancel() } }
                else { await source.replace(revoked.wireBytes) }
            })
            let policy = try policy(fixture, url: url, source: source, device: device)
            let at = now
            let task = Task {
                try await fixture.session.signWithLeonardoIDDevicePolicy(positionID: "signer", keyPair: fixture.pair,
                    document: fixture.document, trustStore: fixture.trust, at: at, policy: policy)
            }
            do { _ = try await task.value; XCTFail("Interrupted signing succeeded") }
            catch {
                if cancelling { XCTAssertTrue(error is CancellationError) }
                else { XCTAssertEqual(error as? LeonardoIDDeviceError, .staleOperation) }
            }
            XCTAssertNil(fixture.session.positions["signer"]?.signature)
            XCTAssertTrue(fixture.session.completionOrder.isEmpty)
        }
    }
}

private struct IDSigningFixture: Sendable {
    let session: LeonardoGuidedSigningSession
    let document: LeonardoDocument
    let pair: LeonardoSigningKeyPair
    let profileID: UUID
    let trust: LeonardoSigningTrustRegistry
}

private actor IDSigningSource: LeonardoIDFreshRegistrySource {
    enum Failure: Error { case offline }
    private var bytes: Data
    private let successfulReads: Int?
    var contexts: [Data] = []
    init(_ bytes: Data, successfulReads: Int? = nil) { self.bytes = bytes; self.successfulReads = successfulReads }
    func replace(_ bytes: Data) { self.bytes = bytes }
    func fetchLatest(context: Data) throws -> LeonardoIDFreshRegistryResponse {
        contexts.append(context)
        if let successfulReads, contexts.count > successfulReads { throw Failure.offline }
        return .init(context: context, registryBytes: bytes)
    }
}

private final class IDSigningDevice: LeonardoIDDeviceProofSigner, @unchecked Sendable {
    private let key: Curve25519.Signing.PrivateKey
    private let beforeProof: (@Sendable () async -> Void)?
    private let lock = NSLock()
    private var reads = 0
    var publicKey: Data { lock.withLock { reads += 1; return key.publicKey.rawRepresentation } }
    var publicKeyReadCount: Int { lock.withLock { reads } }
    init(key: Curve25519.Signing.PrivateKey, beforeProof: (@Sendable () async -> Void)? = nil) {
        self.key = key; self.beforeProof = beforeProof
    }
    func proof(for challenge: LeonardoIDDeviceOperationChallenge) async throws -> Data {
        await beforeProof?()
        return try key.signature(for: challenge.canonicalPayload)
    }
}
