import CryptoKit
import Foundation

/// Private-account transport. A nil version means create-only; existing records
/// must be saved with the exact server version returned by the direct read.
public protocol LeonardoIDPrivateRegistryDatabase: Sendable {
    func fetch(recordName: String) async throws -> LeonardoIDCloudRegistryRecord?
    func save(recordName: String, bytes: Data, version: Data?) async throws
}

public struct LeonardoIDCloudRegistryRecord: Sendable {
    public let bytes: Data
    public let version: Data
    public init(bytes: Data, version: Data) { self.bytes = bytes; self.version = version }
}

public enum LeonardoIDCloudPublicationState: Equatable, Sendable {
    case confirmed, retryable, conflicting
}

public enum LeonardoIDCloudRegistryError: Error { case missing, alreadyExists, conflict, unavailable }

/// The account is the current signed-in iCloud account. This is not a sharing or
/// cross-account discovery API. Signatures establish identity, not freshness.
public struct LeonardoIDCloudRegistry: LeonardoIDFreshRegistrySource {
    public let recordName: String
    private let profile: Data
    private let authority: Data
    private let database: any LeonardoIDPrivateRegistryDatabase

    public init(profileFingerprint: Data, authorityPublicKey: Data,
                database: any LeonardoIDPrivateRegistryDatabase) throws {
        guard profileFingerprint.count == 32, authorityPublicKey.count == 32 else { throw LeonardoIDDeviceError.malformed }
        guard Data(SHA256.hash(data: authorityPublicKey)) != profileFingerprint else { throw LeonardoIDDeviceError.roleKeyReuse }
        profile = profileFingerprint; authority = authorityPublicKey; self.database = database
        recordName = "LeonardoIDRegistry-v1-" + SHA256.hash(data: profileFingerprint + authorityPublicKey).map { String(format: "%02x", $0) }.joined()
    }

    public func fetchLatest(context: Data) async throws -> LeonardoIDFreshRegistryResponse {
        guard let record = try await database.fetch(recordName: recordName) else { throw LeonardoIDCloudRegistryError.missing }
        let registry = try verify(record.bytes)
        return LeonardoIDFreshRegistryResponse(context: context, registryBytes: registry.wireBytes)
    }

    public func bootstrap(_ bytes: Data) async throws {
        let next = try verify(bytes)
        try validateBootstrap(next)
        guard try await database.fetch(recordName: recordName) == nil else { throw LeonardoIDCloudRegistryError.alreadyExists }
        try await database.save(recordName: recordName, bytes: bytes, version: nil)
    }

    /// No merge or retry: the authority must explicitly reconcile a conflict.
    public func publish(_ bytes: Data, replacing expectedPayloadDigest: Data) async throws {
        let next = try verify(bytes)
        guard let record = try await database.fetch(recordName: recordName) else { throw LeonardoIDCloudRegistryError.missing }
        let current = try verify(record.bytes)
        guard current.payloadDigest == expectedPayloadDigest else { throw LeonardoIDCloudRegistryError.conflict }
        try validateTransition(from: current, to: next)
        try await database.save(recordName: recordName, bytes: bytes, version: record.version)
    }

    /// Read-only recovery after a lost response. Retryable describes this read,
    /// not a reusable permission: an explicit publish must fetch and compare again.
    public func reconcilePublication(_ bytes: Data, replacing expectedPayloadDigest: Data?) async throws -> LeonardoIDCloudPublicationState {
        let next = try verify(bytes)
        if let expectedPayloadDigest {
            guard expectedPayloadDigest.count == 32 else { throw LeonardoIDDeviceError.malformed }
            guard next.revision > 1 else { throw LeonardoIDDeviceError.invalidRevision }
        } else {
            try validateBootstrap(next)
        }
        guard let record = try await database.fetch(recordName: recordName) else {
            return expectedPayloadDigest == nil ? .retryable : .conflicting
        }
        let current = try verify(record.bytes)
        if current.canonicalPayload == next.canonicalPayload { return .confirmed }
        guard let expectedPayloadDigest, current.payloadDigest == expectedPayloadDigest else { return .conflicting }
        try validateTransition(from: current, to: next)
        return .retryable
    }

    private func validateBootstrap(_ next: LeonardoIDDeviceRegistry) throws {
        guard next.revision == 1, next.devices.isEmpty else { throw LeonardoIDDeviceError.invalidRevision }
    }

    private func validateTransition(from current: LeonardoIDDeviceRegistry, to next: LeonardoIDDeviceRegistry) throws {
        guard current.revision < UInt64.max, next.revision == current.revision + 1 else { throw LeonardoIDDeviceError.invalidRevision }
        for previous in current.devices {
            guard let updated = next.devices.first(where: { $0.publicKey == previous.publicKey }) else { throw LeonardoIDDeviceError.droppedDevice }
            guard previous.status != .revoked || updated.status == .revoked else { throw LeonardoIDDeviceError.reactivatedDevice }
        }
    }

    private func verify(_ bytes: Data) throws -> LeonardoIDDeviceRegistry {
        try LeonardoIDDeviceRegistry.verify(bytes, profileFingerprint: profile, authorityPublicKey: authority)
    }
}
