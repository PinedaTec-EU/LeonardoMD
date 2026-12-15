import CryptoKit
import Foundation

public enum LeonardoIDDeviceError: Error, Equatable, Sendable {
    case malformed, oversized, unsupportedVersion, unsupportedAlgorithm
    case wrongAnchor, roleKeyReuse, invalidSignature, invalidRevision, duplicateDevice
    case rollback, fork, droppedDevice, reactivatedDevice, staleOperation, invalidProof, wrongContext
    case unknownDevice, revisionExhausted
}

/// A public authority-signed roster, independently pinned to both a profile
/// fingerprint and a separate authority key. No private material is encoded.
public struct LeonardoIDDeviceRegistry: Equatable, Sendable {
    public enum Status: UInt8, Sendable { case active = 1, revoked = 2 }
    public struct Device: Equatable, Sendable {
        public let publicKey: Data
        public let status: Status
        public init(publicKey: Data, status: Status) { self.publicKey = publicKey; self.status = status }
    }
    public static let maximumDevices = 128
    public static let maximumWireBytes = 4_370
    public let profileFingerprint: Data
    public let authorityPublicKey: Data
    public let revision: UInt64
    public let devices: [Device]
    public let wireBytes: Data
    /// Signature bytes may vary; revision/fork comparisons use this canonical payload.
    public var canonicalPayload: Data { Data(wireBytes.dropLast(64)) }
    public var payloadDigest: Data { Data(SHA256.hash(data: canonicalPayload)) }

    /// Create-only enrollment; an existing key, including a revoked key, cannot be reused.
    public func enrolling(devicePublicKey: Data, authorityKey: Curve25519.Signing.PrivateKey) throws -> Self {
        guard !devices.contains(where: { $0.publicKey == devicePublicKey }) else {
            if devices.contains(where: { $0.publicKey == devicePublicKey && $0.status == .revoked }) {
                throw LeonardoIDDeviceError.reactivatedDevice
            }
            throw LeonardoIDDeviceError.duplicateDevice
        }
        return try next(devices: devices + [Device(publicKey: devicePublicKey, status: .active)], authorityKey: authorityKey)
    }

    /// Revocation retains the key forever as a tombstone; it never deletes a device entry.
    public func revoking(devicePublicKey: Data, authorityKey: Curve25519.Signing.PrivateKey) throws -> Self {
        guard devices.contains(where: { $0.publicKey == devicePublicKey }) else { throw LeonardoIDDeviceError.unknownDevice }
        let updated = devices.map { $0.publicKey == devicePublicKey ? Device(publicKey: $0.publicKey, status: .revoked) : $0 }
        return try next(devices: updated, authorityKey: authorityKey)
    }

    private func next(devices: [Device], authorityKey: Curve25519.Signing.PrivateKey) throws -> Self {
        guard authorityKey.publicKey.rawRepresentation == authorityPublicKey else { throw LeonardoIDDeviceError.wrongAnchor }
        guard revision < UInt64.max else { throw LeonardoIDDeviceError.revisionExhausted }
        return try Self.sign(profileFingerprint: profileFingerprint, revision: revision + 1, devices: devices, authorityKey: authorityKey)
    }

    private init(profileFingerprint: Data, authorityPublicKey: Data, revision: UInt64, devices: [Device], wireBytes: Data) {
        self.profileFingerprint = profileFingerprint; self.authorityPublicKey = authorityPublicKey
        self.revision = revision; self.devices = devices; self.wireBytes = wireBytes
    }

    public static func sign(profileFingerprint: Data, revision: UInt64, devices: [Device],
                            authorityKey: Curve25519.Signing.PrivateKey) throws -> Self {
        guard devices.count <= maximumDevices else { throw LeonardoIDDeviceError.oversized }
        let sorted = devices.sorted { $0.publicKey.lexicographicallyPrecedes($1.publicKey) }
        let authority = authorityKey.publicKey.rawRepresentation
        try validate(profile: profileFingerprint, authority: authority, revision: revision, devices: sorted)
        var payload = Data("LIDREG".utf8) + Data([1, 1]) + profileFingerprint + authority
        for shift in stride(from: 56, through: 0, by: -8) { payload.append(UInt8((revision >> shift) & 255)) }
        payload.append(contentsOf: [UInt8(sorted.count >> 8), UInt8(sorted.count & 255)])
        for device in sorted { payload.append(device.publicKey); payload.append(device.status.rawValue) }
        let signature = try authorityKey.signature(for: payload)
        return Self(profileFingerprint: profileFingerprint, authorityPublicKey: authority,
                    revision: revision, devices: sorted, wireBytes: payload + signature)
    }

    public static func verify(_ bytes: Data, profileFingerprint: Data, authorityPublicKey: Data) throws -> Self {
        guard bytes.count <= maximumWireBytes else { throw LeonardoIDDeviceError.oversized }
        var reader = Reader(bytes: Array(bytes))
        guard try reader.take(6) == Data("LIDREG".utf8) else { throw LeonardoIDDeviceError.malformed }
        guard try reader.byte() == 1 else { throw LeonardoIDDeviceError.unsupportedVersion }
        guard try reader.byte() == 1 else { throw LeonardoIDDeviceError.unsupportedAlgorithm }
        let profile = try reader.take(32), authority = try reader.take(32)
        guard profile == profileFingerprint, authority == authorityPublicKey else { throw LeonardoIDDeviceError.wrongAnchor }
        var revision: UInt64 = 0
        for _ in 0..<8 { revision = (revision << 8) | UInt64(try reader.byte()) }
        let count = (Int(try reader.byte()) << 8) | Int(try reader.byte())
        guard count <= maximumDevices else { throw LeonardoIDDeviceError.oversized }
        var devices: [Device] = []
        for _ in 0..<count {
            let key = try reader.take(32)
            guard let status = Status(rawValue: try reader.byte()) else { throw LeonardoIDDeviceError.malformed }
            devices.append(Device(publicKey: key, status: status))
        }
        try validate(profile: profile, authority: authority, revision: revision, devices: devices)
        let payload = Data(reader.bytes.prefix(reader.offset))
        let signature = try reader.take(64)
        guard reader.offset == reader.bytes.count else { throw LeonardoIDDeviceError.malformed }
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: authority),
              key.isValidSignature(signature, for: payload) else { throw LeonardoIDDeviceError.invalidSignature }
        return Self(profileFingerprint: profile, authorityPublicKey: authority, revision: revision, devices: devices, wireBytes: bytes)
    }

    static func validateRoleKey(_ key: Data, profile: Data, authority: Data) throws {
        guard key.count == 32, profile.count == 32, authority.count == 32 else { throw LeonardoIDDeviceError.malformed }
        guard key != authority, Data(SHA256.hash(data: key)) != profile else { throw LeonardoIDDeviceError.roleKeyReuse }
    }

    private static func validate(profile: Data, authority: Data, revision: UInt64, devices: [Device]) throws {
        guard profile.count == 32, authority.count == 32 else { throw LeonardoIDDeviceError.malformed }
        guard Data(SHA256.hash(data: authority)) != profile else { throw LeonardoIDDeviceError.roleKeyReuse }
        guard revision > 0 else { throw LeonardoIDDeviceError.invalidRevision }
        var previous: Data?
        for device in devices {
            try validateRoleKey(device.publicKey, profile: profile, authority: authority)
            if let previous, !previous.lexicographicallyPrecedes(device.publicKey) { throw LeonardoIDDeviceError.duplicateDevice }
            previous = device.publicKey
        }
    }

    private struct Reader {
        let bytes: [UInt8]
        var offset = 0
        mutating func take(_ count: Int) throws -> Data {
            guard count <= bytes.count - offset else { throw LeonardoIDDeviceError.malformed }
            defer { offset += count }
            return Data(bytes[offset..<(offset + count)])
        }
        mutating func byte() throws -> UInt8 {
            guard offset < bytes.count else { throw LeonardoIDDeviceError.malformed }
            defer { offset += 1 }
            return bytes[offset]
        }
    }
}
