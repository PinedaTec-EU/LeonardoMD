import CryptoKit
import Foundation

/// Administration is bound to an existing local high-water store on reopen.
/// Preserve that store: external whole-file rollback remains outside its guarantee.
public struct LeonardoIDRegistryAuthority: Sendable {
    public let publicKey: Data
    private let profile: Data
    private let custody: LeonardoIDRoleKey
    private let registry: LeonardoIDDeviceRegistryStore

    public static func create(reference: String, profileFingerprint: Data, registryURL: URL) async throws -> Self {
        try await create(reference: reference, profileFingerprint: profileFingerprint, registryURL: registryURL,
                         storage: LeonardoIDKeychainStorage(role: .authority))
    }

    static func create(reference: String, profileFingerprint: Data, registryURL: URL,
                       storage: any LeonardoIDProtectedKeyStorage) async throws -> Self {
        guard !reference.isEmpty else { throw LeonardoIDDeviceError.malformed }
        let reference = "authority/" + profileFingerprint.base64EncodedString() + "/" + reference
        let key = Curve25519.Signing.PrivateKey()
        let publicKey = key.publicKey.rawRepresentation
        let store = try LeonardoIDDeviceRegistryStore(fileURL: registryURL, profileFingerprint: profileFingerprint, authorityPublicKey: publicKey)
        try storage.insertPrivateKey(key.rawRepresentation, reference: reference)
        do {
            _ = try await store.issue(profileFingerprint: profileFingerprint, authorityPublicKey: publicKey) { current in
                guard current == nil else { throw LeonardoIDCustodyError.existingRegistry }
                return try LeonardoIDDeviceRegistry.sign(profileFingerprint: profileFingerprint, revision: 1, devices: [], authorityKey: key)
            }
        } catch {
            do { try storage.removePrivateKey(reference: reference) }
            catch { throw LeonardoIDCustodyError.rollbackFailed }
            throw error
        }
        return Self(publicKey: publicKey, profile: profileFingerprint,
                    custody: LeonardoIDRoleKey(storage: storage, reference: reference, publicKey: publicKey), registry: store)
    }

    public static func open(reference: String, profileFingerprint: Data, expectedPublicKey: Data, registryURL: URL) async throws -> Self {
        try await open(reference: reference, profileFingerprint: profileFingerprint, expectedPublicKey: expectedPublicKey,
                       registryURL: registryURL, storage: LeonardoIDKeychainStorage(role: .authority))
    }

    static func open(reference: String, profileFingerprint: Data, expectedPublicKey: Data, registryURL: URL,
                     storage: any LeonardoIDProtectedKeyStorage) async throws -> Self {
        guard !reference.isEmpty else { throw LeonardoIDDeviceError.malformed }
        let reference = "authority/" + profileFingerprint.base64EncodedString() + "/" + reference
        let custody = LeonardoIDRoleKey(storage: storage, reference: reference, publicKey: expectedPublicKey)
        _ = try custody.load()
        let store = try LeonardoIDDeviceRegistryStore(fileURL: registryURL, profileFingerprint: profileFingerprint, authorityPublicKey: expectedPublicKey)
        guard try await store.historicalRegistry() != nil else { throw LeonardoIDCustodyError.missingKey }
        return Self(publicKey: expectedPublicKey, profile: profileFingerprint, custody: custody, registry: store)
    }

    public func enroll(devicePublicKey: Data) async throws -> LeonardoIDDeviceRegistry {
        try await update(devicePublicKey: devicePublicKey, revoke: false)
    }

    public func revoke(devicePublicKey: Data) async throws -> LeonardoIDDeviceRegistry {
        try await update(devicePublicKey: devicePublicKey, revoke: true)
    }

    private func update(devicePublicKey: Data, revoke: Bool) async throws -> LeonardoIDDeviceRegistry {
        let key = try custody.load()
        return try await registry.issue(profileFingerprint: profile, authorityPublicKey: publicKey) { current in
            guard let current else { throw LeonardoIDCustodyError.missingKey }
            return try revoke ? current.revoking(devicePublicKey: devicePublicKey, authorityKey: key)
                : current.enrolling(devicePublicKey: devicePublicKey, authorityKey: key)
        }
    }
}
