import CryptoKit
import Foundation
import XCTest
@testable import LeonardoCore

@MainActor
final class LeonardoIDDeviceRegistryTests: XCTestCase {
    private func key(_ start: UInt8) throws -> Curve25519.Signing.PrivateKey {
        try Curve25519.Signing.PrivateKey(rawRepresentation: Data((0..<32).map { start + UInt8($0) }))
    }
    private func profile() throws -> Data { Data(SHA256.hash(data: try key(0).publicKey.rawRepresentation)) }
    private func registry(_ revision: UInt64, _ statuses: [(UInt8, LeonardoIDDeviceRegistry.Status)]) throws -> LeonardoIDDeviceRegistry {
        try .sign(profileFingerprint: profile(), revision: revision,
                  devices: statuses.map { .init(publicKey: try key($0.0).publicKey.rawRepresentation, status: $0.1) }, authorityKey: key(32))
    }
    private func location() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("LeonardoDevices-\(UUID().uuidString)/registry.bin")
    }
    private func store(_ url: URL) throws -> LeonardoIDDeviceRegistryStore {
        try .init(fileURL: url, profileFingerprint: profile(), authorityPublicKey: key(32).publicKey.rawRepresentation)
    }
    private func clean(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    func testIndependentNodeFixturesAndOfflineHistoricalVerification() async throws {
        let url = location()
        defer { clean(url) }
        let first = try XCTUnwrap(Data(base64Encoded: "TElEUkVHAQFWR1qnVGNHTAKF312/K8q3PaZRNYg56bd0gbLqsQdwjCmsuuFBvMrwsi4alNNNC8c2HlJtC/4SyJeUvJMilm3XAAAAAAAAAAEAASVDuS/xCVURR2rcg2nbbdyTNmWhGXjdoUBO4QZsqVWdAYacufCsrsxM7R3EC06YA0YyCC5ehKNaHNl3dlwiivp+GYM0IDfcjOR0asYjjwm2tsB//MulCpv2TleikO8YJQM="))
        let second = try XCTUnwrap(Data(base64Encoded: "TElEUkVHAQFWR1qnVGNHTAKF312/K8q3PaZRNYg56bd0gbLqsQdwjCmsuuFBvMrwsi4alNNNC8c2HlJtC/4SyJeUvJMilm3XAAAAAAAAAAIAAhdFU7RW3d/GkI7KscEB/mqyHiuqBhd5W31DpjSCmT/VASVDuS/xCVURR2rcg2nbbdyTNmWhGXjdoUBO4QZsqVWdAtl7fEgLGHDXg/cZhr87rV/UDz+tF8RzdFl+Ed5LM+v9Xp1n/E0KyFcHN3vnGBY6u3kvHlVEJkduMLA6hevJMAQ="))
        let actor = try store(url)
        let initial = try await actor.accept(first)
        XCTAssertEqual(initial.revision, 1)
        XCTAssertEqual(initial.devices.count, 1)
        XCTAssertEqual(initial.canonicalPayload, try registry(1, [(64, .active)]).canonicalPayload)
        let latest = try await actor.accept(second)
        XCTAssertEqual(latest.revision, 2)
        XCTAssertEqual(latest.devices.first(where: { $0.publicKey == initial.devices[0].publicKey })?.status, .revoked)
        let reopened = try store(url)
        let durable = try await reopened.historicalRegistry()
        XCTAssertEqual(durable, latest)
        let archived = try LeonardoIDDeviceRegistry.verify(first, profileFingerprint: profile(), authorityPublicKey: key(32).publicKey.rawRepresentation)
        XCTAssertEqual(archived, initial)
        XCTAssertEqual(SHA256.hash(data: second).map { String(format: "%02x", $0) }.joined(),
                       "cadccdc0f8c54ee5fec910abc86258763ee6308c69da3b854d6819f69d402761")
    }

    func testDurableRollbackForkAndTombstoneChecksCompareCanonicalPayload() async throws {
        let url = location()
        defer { clean(url) }
        let actor = try store(url)
        let first = try registry(1, [(64, .active)])
        _ = try await actor.accept(first.wireBytes)
        // A fresh valid signature over identical revision/payload is accepted.
        _ = try await actor.accept(registry(1, [(64, .active)]).wireBytes)
        await expect(.fork) { _ = try await actor.accept(self.registry(1, [(64, .revoked)]).wireBytes) }
        _ = try await actor.accept(registry(2, [(64, .revoked), (96, .active)]).wireBytes)
        let reopened = try store(url)
        await expect(.rollback) { _ = try await reopened.accept(first.wireBytes) }
        await expect(.reactivatedDevice) { _ = try await reopened.accept(self.registry(3, [(64, .active), (96, .active)]).wireBytes) }
        await expect(.droppedDevice) { _ = try await reopened.accept(self.registry(3, [(96, .active)]).wireBytes) }
        await expect(.droppedDevice) { _ = try await reopened.accept(self.registry(3, [(64, .revoked)]).wireBytes) }
        let durable = try await reopened.historicalRegistry()
        XCTAssertEqual(durable?.revision, 2)
    }

    func testMalformedModifiedOversizedWrongAnchorsAndRoleReuseAreRejected() throws {
        let valid = try registry(1, [(64, .active)])
        for offset in valid.wireBytes.indices {
            var changed = valid.wireBytes
            changed[offset] ^= 1
            XCTAssertThrowsError(try LeonardoIDDeviceRegistry.verify(changed, profileFingerprint: profile(), authorityPublicKey: key(32).publicKey.rawRepresentation))
        }
        for length in 0..<valid.wireBytes.count {
            XCTAssertThrowsError(try LeonardoIDDeviceRegistry.verify(Data(valid.wireBytes.prefix(length)), profileFingerprint: profile(), authorityPublicKey: key(32).publicKey.rawRepresentation))
        }
        XCTAssertThrowsError(try LeonardoIDDeviceRegistry.verify(Data(repeating: 0, count: 4_371), profileFingerprint: profile(), authorityPublicKey: key(32).publicKey.rawRepresentation))
        XCTAssertThrowsError(try LeonardoIDDeviceRegistry.verify(valid.wireBytes, profileFingerprint: Data(repeating: 0, count: 32), authorityPublicKey: key(32).publicKey.rawRepresentation))
        XCTAssertThrowsError(try LeonardoIDDeviceRegistry.verify(valid.wireBytes, profileFingerprint: profile(), authorityPublicKey: key(64).publicKey.rawRepresentation))
        XCTAssertThrowsError(try LeonardoIDDeviceRegistry.sign(profileFingerprint: profile(), revision: 1, devices: [], authorityKey: key(0)))
        XCTAssertThrowsError(try registry(1, [(0, .active)]))
        XCTAssertThrowsError(try registry(1, [(32, .active)]))
        XCTAssertThrowsError(try registry(1, [(64, .active), (64, .revoked)]))
        XCTAssertThrowsError(try registry(0, []))
    }

    func testEveryOperationFetchesFreshRosterAndOfflineNeverUsesCachedPermission() async throws {
        let url = location()
        defer { clean(url) }
        let actor = try store(url)
        let source = TestLatestRegistry(try registry(1, [(64, .active)]).wireBytes)
        let device = try TestProofDevice(key: key(64))
        let count = OperationCount()
        let digest = Data(SHA256.hash(data: Data("save exact document revision".utf8)))
        let first = try await actor.performOperation(operationDigest: digest, device: device, source: source) { count.increment() }
        let second = try await actor.performOperation(operationDigest: digest, device: device, source: source) { count.increment() }
        XCTAssertEqual(first, .performed)
        XCTAssertEqual(second, .performed)
        let requests = await source.contexts
        XCTAssertEqual(requests.count, 4)
        XCTAssertNotEqual(requests[0], requests[1])
        XCTAssertEqual(Set(requests).count, 4)
        XCTAssertEqual(requests[0].count, 168)
        XCTAssertEqual(count.value, 2)
        await source.setUnavailable()
        let offline = try await actor.performOperation(operationDigest: digest, device: device, source: source) { count.increment() }
        XCTAssertEqual(offline, .deferred)
        XCTAssertEqual(count.value, 2)
        let historical = try await actor.historicalRegistry()
        XCTAssertEqual(historical?.revision, 1)
    }

    func testRevokedUnknownBadProofAndWrongTransportContextNeverExecute() async throws {
        let url = location()
        defer { clean(url) }
        let actor = try store(url)
        let source = TestLatestRegistry(try registry(1, [(64, .revoked)]).wireBytes)
        let count = OperationCount()
        let digest = Data(repeating: 7, count: 32)
        let revoked = try await actor.performOperation(operationDigest: digest, device: TestProofDevice(key: key(64)), source: source) { count.increment() }
        let unknown = try await actor.performOperation(operationDigest: digest, device: TestProofDevice(key: key(96)), source: source) { count.increment() }
        XCTAssertEqual(revoked, .denied)
        XCTAssertEqual(unknown, .denied)
        await source.replace(try registry(2, [(64, .revoked), (96, .active)]).wireBytes)
        let bad = try TestProofDevice(key: key(96), fixedProof: Data(repeating: 0, count: 64))
        await expect(.invalidProof) {
            _ = try await actor.performOperation(operationDigest: digest, device: bad, source: source) { count.increment() }
        }
        await source.setWrongContext()
        let device = try TestProofDevice(key: key(96))
        await expect(.wrongContext) {
            _ = try await actor.performOperation(operationDigest: digest, device: device, source: source) { count.increment() }
        }
        XCTAssertEqual(count.value, 0)
    }

    func testRevocationDuringDeviceAwaitInvalidatesGatedOperation() async throws {
        let url = location()
        defer { clean(url) }
        let actor = try store(url)
        let active = try registry(1, [(64, .active)])
        let revoked = try registry(2, [(64, .revoked)])
        let source = TestLatestRegistry(active.wireBytes)
        let device = try TestProofDevice(key: key(64), beforeProof: { await source.replace(revoked.wireBytes) })
        let count = OperationCount()
        await expect(.staleOperation) {
            _ = try await actor.performOperation(operationDigest: Data(repeating: 1, count: 32), device: device, source: source) { count.increment() }
        }
        XCTAssertEqual(count.value, 0)
        let durable = try await actor.historicalRegistry()
        XCTAssertEqual(durable?.revision, 2)
    }

    func testDeviceProofBindsFreshNonceOperationAndRegistryDigest() async throws {
        let url = location()
        defer { clean(url) }
        let actor = try store(url)
        let source = TestLatestRegistry(try registry(1, [(64, .active)]).wireBytes)
        let proofs = ProofCapture()
        let device = try TestProofDevice(key: key(64), capture: proofs)
        let count = OperationCount()
        _ = try await actor.performOperation(operationDigest: Data(repeating: 1, count: 32), device: device, source: source) { count.increment() }
        let latestProof = await proofs.latest()
        let captured = try XCTUnwrap(latestProof)
        XCTAssertEqual(captured.payload.count, 200)
        let replay = try TestProofDevice(key: key(64), fixedProof: captured.signature)
        await expect(.invalidProof) {
            _ = try await actor.performOperation(operationDigest: Data(repeating: 2, count: 32), device: replay, source: source) { count.increment() }
        }
        XCTAssertEqual(count.value, 1)
    }

    func testProductiveEnrollmentRevocationCapacityAndRevisionOverflow() throws {
        let authority = try key(32)
        let empty = try registry(1, [])
        let enrolled = try empty.enrolling(devicePublicKey: key(64).publicKey.rawRepresentation, authorityKey: authority)
        XCTAssertEqual(enrolled.revision, 2)
        XCTAssertEqual(enrolled.devices.first?.status, .active)
        let revoked = try enrolled.revoking(devicePublicKey: key(64).publicKey.rawRepresentation, authorityKey: authority)
        XCTAssertEqual(revoked.revision, 3)
        XCTAssertEqual(revoked.devices.first?.status, .revoked)
        XCTAssertThrowsError(try revoked.enrolling(devicePublicKey: key(64).publicKey.rawRepresentation, authorityKey: authority)) {
            XCTAssertEqual($0 as? LeonardoIDDeviceError, .reactivatedDevice)
        }
        XCTAssertThrowsError(try revoked.revoking(devicePublicKey: key(96).publicKey.rawRepresentation, authorityKey: authority))
        XCTAssertThrowsError(try empty.enrolling(devicePublicKey: key(64).publicKey.rawRepresentation, authorityKey: key(96)))
        let exhausted = try registry(UInt64.max, [])
        XCTAssertThrowsError(try exhausted.enrolling(devicePublicKey: key(64).publicKey.rawRepresentation, authorityKey: authority)) {
            XCTAssertEqual($0 as? LeonardoIDDeviceError, .revisionExhausted)
        }
        let devices = try (1...128).map { seed in
            let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(repeating: UInt8(seed), count: 32))
            return LeonardoIDDeviceRegistry.Device(publicKey: key.publicKey.rawRepresentation, status: .active)
        }
        let full = try LeonardoIDDeviceRegistry.sign(profileFingerprint: profile(), revision: 1, devices: devices, authorityKey: authority)
        XCTAssertEqual(full.wireBytes.count, LeonardoIDDeviceRegistry.maximumWireBytes)
        XCTAssertEqual(try LeonardoIDDeviceRegistry.verify(full.wireBytes, profileFingerprint: profile(), authorityPublicKey: authority.publicKey.rawRepresentation), full)
        XCTAssertThrowsError(try full.enrolling(devicePublicKey: key(64).publicKey.rawRepresentation, authorityKey: authority))
    }

    func testCancellationDuringDeviceProofNeverRunsOperation() async throws {
        let url = location()
        defer { clean(url) }
        let actor = try store(url)
        let source = TestLatestRegistry(try registry(1, [(64, .active)]).wireBytes)
        let device = try TestProofDevice(key: key(64), beforeProof: { withUnsafeCurrentTask { $0?.cancel() } })
        let count = OperationCount()
        let task = Task {
            try await actor.performOperation(operationDigest: Data(repeating: 1, count: 32), device: device, source: source) { count.increment() }
        }
        do { _ = try await task.value; XCTFail("Expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(count.value, 0)
        let contexts = await source.contexts
        XCTAssertEqual(contexts.count, 1)
    }

    private func expect(_ expected: LeonardoIDDeviceError, operation: () async throws -> Void) async {
        do { try await operation(); XCTFail("Expected \(expected)") }
        catch { XCTAssertEqual(error as? LeonardoIDDeviceError, expected) }
    }
}

private actor TestLatestRegistry: LeonardoIDFreshRegistrySource {
    enum Failure: Error { case unavailable }
    private var bytes: Data
    private var unavailable = false
    private var wrongContext = false
    var contexts: [Data] = []
    init(_ bytes: Data) { self.bytes = bytes }
    func replace(_ bytes: Data) { self.bytes = bytes }
    func setUnavailable() { unavailable = true }
    func setWrongContext() { wrongContext = true }
    func fetchLatest(context: Data) throws -> LeonardoIDFreshRegistryResponse {
        contexts.append(context)
        if unavailable { throw Failure.unavailable }
        return .init(context: wrongContext ? Data() : context, registryBytes: bytes)
    }
}

private struct TestProofDevice: LeonardoIDDeviceProofSigner {
    private let key: Curve25519.Signing.PrivateKey
    private let fixedProof: Data?
    private let beforeProof: (@Sendable () async throws -> Void)?
    private let capture: ProofCapture?
    var publicKey: Data { key.publicKey.rawRepresentation }
    init(key: Curve25519.Signing.PrivateKey, fixedProof: Data? = nil,
         beforeProof: (@Sendable () async throws -> Void)? = nil, capture: ProofCapture? = nil) {
        self.key = key; self.fixedProof = fixedProof; self.beforeProof = beforeProof; self.capture = capture
    }
    func proof(for challenge: LeonardoIDDeviceOperationChallenge) async throws -> Data {
        try await beforeProof?()
        let signature = try fixedProof ?? key.signature(for: challenge.canonicalPayload)
        await capture?.record(payload: challenge.canonicalPayload, signature: signature)
        return signature
    }
}

private actor ProofCapture {
    private var value: (payload: Data, signature: Data)?
    func record(payload: Data, signature: Data) { value = (payload, signature) }
    func latest() -> (payload: Data, signature: Data)? { value }
}

private final class OperationCount: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
}
