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
        guard next.revision == 1, next.devices.isEmpty else { throw LeonardoIDDeviceError.invalidRevision }
        guard try await database.fetch(recordName: recordName) == nil else { throw LeonardoIDCloudRegistryError.alreadyExists }
        try await database.save(recordName: recordName, bytes: bytes, version: nil)
    }

    /// No merge or retry: the authority must explicitly reconcile a conflict.
    public func publish(_ bytes: Data, replacing expectedPayloadDigest: Data) async throws {
        let next = try verify(bytes)
        guard let record = try await database.fetch(recordName: recordName) else { throw LeonardoIDCloudRegistryError.missing }
        let current = try verify(record.bytes)
        guard current.payloadDigest == expectedPayloadDigest else { throw LeonardoIDCloudRegistryError.conflict }
        guard current.revision < UInt64.max, next.revision == current.revision + 1 else { throw LeonardoIDDeviceError.invalidRevision }
        for previous in current.devices {
            guard let updated = next.devices.first(where: { $0.publicKey == previous.publicKey }) else { throw LeonardoIDDeviceError.droppedDevice }
            guard previous.status != .revoked || updated.status == .revoked else { throw LeonardoIDDeviceError.reactivatedDevice }
        }
        try await database.save(recordName: recordName, bytes: bytes, version: record.version)
    }

    private func verify(_ bytes: Data) throws -> LeonardoIDDeviceRegistry {
        try LeonardoIDDeviceRegistry.verify(bytes, profileFingerprint: profile, authorityPublicKey: authority)
    }
}
