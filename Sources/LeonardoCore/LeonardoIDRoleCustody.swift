import CryptoKit
import Foundation

public enum LeonardoIDCustodyError: Error, Equatable, Sendable {
    case missingKey, mismatchedKey, existingRegistry, rollbackFailed
}

/// Device and administration keys never enter profile recovery archives.
public struct LeonardoIDLocalDevice: LeonardoIDDeviceProofSigner {
    public let publicKey: Data
    private let profile: Data
    private let authority: Data
    private let custody: LeonardoIDRoleKey

    private init(publicKey: Data, profile: Data, authority: Data, custody: LeonardoIDRoleKey) {
        self.publicKey = publicKey; self.profile = profile; self.authority = authority; self.custody = custody
    }

    public static func create(reference: String, profileFingerprint: Data, authorityPublicKey: Data) throws -> Self {
        try create(reference: reference, profileFingerprint: profileFingerprint, authorityPublicKey: authorityPublicKey,
                   storage: LeonardoIDKeychainStorage(role: .device))
    }

    static func create(reference: String, profileFingerprint: Data, authorityPublicKey: Data,
                       storage: any LeonardoIDProtectedKeyStorage) throws -> Self {
        guard !reference.isEmpty else { throw LeonardoIDDeviceError.malformed }
        let key = Curve25519.Signing.PrivateKey()
        guard Data(SHA256.hash(data: authorityPublicKey)) != profileFingerprint else { throw LeonardoIDDeviceError.roleKeyReuse }
        try LeonardoIDDeviceRegistry.validateRoleKey(key.publicKey.rawRepresentation, profile: profileFingerprint, authority: authorityPublicKey)
        try storage.insertPrivateKey(key.rawRepresentation, reference: scoped(reference, profileFingerprint, authorityPublicKey))
        return Self(publicKey: key.publicKey.rawRepresentation, profile: profileFingerprint, authority: authorityPublicKey,
                    custody: LeonardoIDRoleKey(storage: storage, reference: scoped(reference, profileFingerprint, authorityPublicKey), publicKey: key.publicKey.rawRepresentation))
    }

    public init(reference: String, profileFingerprint: Data, authorityPublicKey: Data, expectedPublicKey: Data) throws {
        try self.init(reference: reference, profileFingerprint: profileFingerprint, authorityPublicKey: authorityPublicKey,
                      expectedPublicKey: expectedPublicKey, storage: LeonardoIDKeychainStorage(role: .device))
    }

    init(reference: String, profileFingerprint: Data, authorityPublicKey: Data, expectedPublicKey: Data,
         storage: any LeonardoIDProtectedKeyStorage) throws {
        guard !reference.isEmpty else { throw LeonardoIDDeviceError.malformed }
        guard Data(SHA256.hash(data: authorityPublicKey)) != profileFingerprint else { throw LeonardoIDDeviceError.roleKeyReuse }
        try LeonardoIDDeviceRegistry.validateRoleKey(expectedPublicKey, profile: profileFingerprint, authority: authorityPublicKey)
        custody = LeonardoIDRoleKey(storage: storage, reference: Self.scoped(reference, profileFingerprint, authorityPublicKey), publicKey: expectedPublicKey)
        _ = try custody.load()
        publicKey = expectedPublicKey; profile = profileFingerprint; authority = authorityPublicKey
    }

    private static func scoped(_ reference: String, _ profile: Data, _ authority: Data) -> String {
        "device/" + profile.base64EncodedString() + "/" + authority.base64EncodedString() + "/" + reference
    }

    public func proof(for challenge: LeonardoIDDeviceOperationChallenge) async throws -> Data {
        let bytes = challenge.canonicalPayload
        guard challenge.matches(profile: profile, authority: authority, device: publicKey) else {
            throw LeonardoIDDeviceError.wrongContext
        }
        return try custody.load().signature(for: bytes)
    }
}

struct LeonardoIDRoleKey: Sendable {
    let storage: any LeonardoIDProtectedKeyStorage
    let reference: String
    let publicKey: Data
    func load() throws -> Curve25519.Signing.PrivateKey {
        guard let bytes = try storage.privateKey(reference: reference) else { throw LeonardoIDCustodyError.missingKey }
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: bytes)
        guard key.publicKey.rawRepresentation == publicKey else { throw LeonardoIDCustodyError.mismatchedKey }
        return key
    }
}
