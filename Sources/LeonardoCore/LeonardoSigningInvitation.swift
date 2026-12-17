import CryptoKit
import Foundation

/// Only separately trusted sending keys may trigger a signing alert.
/// Possession of a signing credential or an iCloud account is insufficient.
public struct LeonardoSigningSenders: Sendable {
    private let trusted: Set<Data>
    private let blocked: Set<Data>

    public init(trusted: Set<Data>, blocked: Set<Data>) {
        self.trusted = trusted
        self.blocked = blocked
    }

    func allows(_ key: Data) -> Bool {
        key.count == 32 && !blocked.contains(key) && trusted.contains(key)
    }
}

/// Preserve the original signed bytes when comparing a CloudKit record before
/// answering. A re-encoded JSON exchange need not be byte-for-byte identical.
public struct LeonardoSigningInvitation: Sendable {
    public let delivery: LeonardoSigningDelivery
    public let senderKey: Data
    /// Store only in protected local storage. Contains the document and its resources.
    public let bytes: Data

    private struct Wire: Codable {
        let key: Data
        let payload: Data
        let signature: Data
    }

    private static let domain = Data("Leonardo.SigningInvitation.v1\u{0}".utf8)

    public init(delivery: LeonardoSigningDelivery, sender: LeonardoSigningKeyPair) throws {
        let payload = try delivery.payload()
        let key = sender.credential.publicKey
        let signature = sender.sign(Self.domain + key + payload)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let encoded = try encoder.encode(Wire(key: key, payload: payload, signature: signature))
        guard encoded.count <= LeonardoSigningDelivery.maximumPayload else {
            throw LeonardoSigningDelivery.Failure.tooLarge
        }
        self.delivery = delivery
        self.senderKey = key
        self.bytes = encoded
    }

    private init(delivery: LeonardoSigningDelivery, key: Data, bytes: Data) {
        self.delivery = delivery
        self.senderKey = key
        self.bytes = bytes
    }

    public static func open(_ bytes: Data, recordName: String, senders: LeonardoSigningSenders) throws -> Self? {
        guard bytes.count <= LeonardoSigningDelivery.maximumPayload else {
            throw LeonardoSigningDelivery.Failure.tooLarge
        }
        let wire = try PropertyListDecoder().decode(Wire.self, from: bytes)
        guard senders.allows(wire.key) else { return nil }
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: wire.key)
        guard key.isValidSignature(wire.signature, for: domain + wire.key + wire.payload) else {
            throw LeonardoSigningError.invalidSignature
        }
        return try Self(delivery: .decode(wire.payload, recordName: recordName), key: wire.key, bytes: bytes)
    }
}
