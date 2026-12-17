import CryptoKit
import Foundation

/// A self-signed portable public identity. Verification proves possession of the
/// signing key, never the holder's identity, email ownership or authorization.
public struct LeonardoIDPublicCard: Equatable, Sendable {
    public static let maximumWireBytes = 491
    public static let maximumDisplayNameBytes = 128
    public static let maximumContactEmailBytes = 254

    public enum ValidationError: Error, Equatable, Sendable {
        case oversized, malformed, unsupportedVersion, unsupportedAlgorithm
        case invalidDisplayName, invalidContactEmail, invalidSignature
    }

    public let publicKey: Data
    public let displayName: String
    public let contactEmail: String?
    public let wireBytes: Data

    private init(publicKey: Data, displayName: String, contactEmail: String?, wireBytes: Data) {
        self.publicKey = publicKey
        self.displayName = displayName
        self.contactEmail = contactEmail
        self.wireBytes = wireBytes
    }

    /// Full, lowercase SHA-256 of the raw 32-byte Ed25519 public key.
    public var keyFingerprint: String {
        SHA256.hash(data: publicKey).map { String(format: "%02x", $0) }.joined()
    }

    /// Display only: a truncated fingerprint cannot authenticate or resolve a contact.
    public var shortDisplayID: String {
        let hex = Array(keyFingerprint.prefix(12).uppercased())
        return "LID-" + stride(from: 0, to: 12, by: 4)
            .map { String(hex[$0..<($0 + 4)]) }.joined(separator: "-")
    }

    /// Signs canonical v1 bytes. Key generation, storage and trust are caller concerns.
    public static func sign(
        displayName: String,
        contactEmail: String? = nil,
        using privateKey: Curve25519.Signing.PrivateKey
    ) throws -> Self {
        try validateName(displayName)
        try validateEmail(contactEmail)
        let key = privateKey.publicKey.rawRepresentation
        var bytes = magic
        bytes.append(version)
        bytes.append(algorithm)
        bytes.append(key)
        appendField(Data(displayName.utf8), to: &bytes)
        appendField(Data((contactEmail ?? "").utf8), to: &bytes)
        bytes.append(try privateKey.signature(for: bytes))
        return Self(publicKey: key, displayName: displayName, contactEmail: contactEmail, wireBytes: bytes)
    }

    /// Strictly decodes and verifies a bounded v1 card before exposing any fields.
    public static func verify(_ wireBytes: Data) throws -> Self {
        guard wireBytes.count <= maximumWireBytes else { throw ValidationError.oversized }
        var reader = Reader(bytes: Array(wireBytes))
        guard try reader.take(magic.count) == magic else { throw ValidationError.malformed }
        guard try reader.byte() == version else { throw ValidationError.unsupportedVersion }
        guard try reader.byte() == algorithm else { throw ValidationError.unsupportedAlgorithm }
        let key = try reader.take(publicKeyBytes)
        let nameBytes = try reader.field(maximum: maximumDisplayNameBytes)
        let emailBytes = try reader.field(maximum: maximumContactEmailBytes)
        let signedCount = reader.offset
        let signature = try reader.take(signatureBytes)
        guard reader.offset == wireBytes.count,
              let name = String(data: nameBytes, encoding: .utf8),
              let email = String(data: emailBytes, encoding: .utf8) else {
            throw ValidationError.malformed
        }
        try validateName(name)
        let contact = email.isEmpty ? nil : email
        try validateEmail(contact)
        guard let signingKey = try? Curve25519.Signing.PublicKey(rawRepresentation: key),
              signingKey.isValidSignature(signature, for: wireBytes.prefix(signedCount)) else {
            throw ValidationError.invalidSignature
        }
        return Self(publicKey: key, displayName: name, contactEmail: contact, wireBytes: wireBytes)
    }

    private static let magic = Data("LIDCARD".utf8)
    private static let version: UInt8 = 1
    private static let algorithm: UInt8 = 1
    private static let publicKeyBytes = 32
    private static let signatureBytes = 64

    private static func appendField(_ value: Data, to bytes: inout Data) {
        bytes.append(UInt8(value.count >> 8))
        bytes.append(UInt8(value.count & 0xff))
        bytes.append(value)
    }

    private static func validateName(_ name: String) throws {
        let forbidden = CharacterSet.controlCharacters.union(.illegalCharacters)
            .union(.newlines)
        guard (1...maximumDisplayNameBytes).contains(name.utf8.count),
              name.utf8.elementsEqual(name.precomposedStringWithCanonicalMapping.utf8),
              name == name.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.unicodeScalars.contains(where: {
                  forbidden.contains($0) || $0.properties.generalCategory == .format
              }) else { throw ValidationError.invalidDisplayName }
    }

    // Deliberately bounded ASCII addr-spec subset, not RFC mailbox/display-name parsing.
    private static func validateEmail(_ email: String?) throws {
        guard let email else { return }
        guard (3...maximumContactEmailBytes).contains(email.utf8.count),
              email.utf8.allSatisfy({ $0 < 128 }) else { throw ValidationError.invalidContactEmail }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...64).contains(parts[0].utf8.count),
              !parts[0].hasPrefix("."), !parts[0].hasSuffix("."), !parts[0].contains(".."),
              parts[0].utf8.allSatisfy({ isAlphaNumeric($0) || Array("._%+-".utf8).contains($0) }) else {
            throw ValidationError.invalidContactEmail
        }
        let labels = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ label in
            (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-"
                && label.utf8.allSatisfy { isAlphaNumeric($0) || $0 == 45 }
        }) else { throw ValidationError.invalidContactEmail }
    }

    private static func isAlphaNumeric(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
    }

    private struct Reader {
        let bytes: [UInt8]
        var offset = 0

        mutating func take(_ count: Int) throws -> Data {
            guard count <= bytes.count - offset else { throw ValidationError.malformed }
            defer { offset += count }
            return Data(bytes[offset..<(offset + count)])
        }

        mutating func byte() throws -> UInt8 {
            guard offset < bytes.count else { throw ValidationError.malformed }
            defer { offset += 1 }
            return bytes[offset]
        }

        mutating func field(maximum: Int) throws -> Data {
            let count = (Int(try byte()) << 8) | Int(try byte())
            guard count <= maximum else { throw ValidationError.malformed }
            return try take(count)
        }
    }
}
