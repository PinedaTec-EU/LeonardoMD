import CryptoKit
import Foundation

/// Keep the recovery code separately from the encrypted bytes: together they
/// grant possession of the identity key. No password-derived encryption is used.
public struct LeonardoIDRecoveryBackup: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let encryptedBytes: Data
    public let recoveryCode: String
    public var description: String { "LeonardoIDRecoveryBackup(encryptedBytes: \(encryptedBytes.count), recoveryCode: <redacted>)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["encryptedByteCount": encryptedBytes.count, "recoveryCode": "<redacted>"])
    }
}

public enum LeonardoIDRecoveryError: Error, Equatable, Sendable {
    case invalidCode, malformedBackup, unsupportedVersion, authenticationFailed
    case mismatchedKey, conflict
}

/// Only this internal codec handles the plaintext private-key recovery payload.
enum LeonardoIDRecoveryCodec {
    static let maximumBackupBytes = 560
    private static let minimumBackupBytes = 179
    private static let magic = Data("LIDBACK".utf8)
    private static let header = magic + Data([1])
    private static let seedBytes = 32

    struct RecoveredProfile {
        let kind: LeonardoIDProfileKind
        let privateKey: Data
        let card: LeonardoIDPublicCard
    }

    static func seal(kind: LeonardoIDProfileKind, privateKey: Data, card: LeonardoIDPublicCard) throws -> LeonardoIDRecoveryBackup {
        try validate(privateKey: privateKey, card: card)
        let key = SymmetricKey(size: .bits256)
        let code = key.withUnsafeBytes { bytes in bytes.map { String(format: "%02x", $0) }.joined() }
        var plaintext = Data([kind == .personal ? 0 : 1])
        plaintext.append(privateKey)
        plaintext.append(card.wireBytes)
        let sealed = try AES.GCM.seal(plaintext, using: key, authenticating: header)
        guard let combined = sealed.combined else { throw LeonardoIDRecoveryError.malformedBackup }
        return LeonardoIDRecoveryBackup(encryptedBytes: header + combined, recoveryCode: code)
    }

    static func open(_ encryptedBytes: Data, recoveryCode: String) throws -> RecoveredProfile {
        guard (minimumBackupBytes...maximumBackupBytes).contains(encryptedBytes.count),
              encryptedBytes.prefix(magic.count) == magic else { throw LeonardoIDRecoveryError.malformedBackup }
        let bytes = Data(encryptedBytes)
        guard bytes[magic.count] == 1 else { throw LeonardoIDRecoveryError.unsupportedVersion }
        let key = try parseCode(recoveryCode)
        let plaintext: Data
        do {
            let sealed = try AES.GCM.SealedBox(combined: bytes.dropFirst(header.count))
            plaintext = try AES.GCM.open(sealed, using: key, authenticating: header)
        } catch { throw LeonardoIDRecoveryError.authenticationFailed }
        guard plaintext.count >= 1 + seedBytes,
              let kindByte = plaintext.first, kindByte <= 1 else { throw LeonardoIDRecoveryError.malformedBackup }
        let seed = Data(plaintext.dropFirst().prefix(seedBytes))
        let card = try LeonardoIDPublicCard.verify(Data(plaintext.dropFirst(1 + seedBytes)))
        try validate(privateKey: seed, card: card)
        return RecoveredProfile(kind: kindByte == 0 ? .personal : .professional, privateKey: seed, card: card)
    }

    private static func validate(privateKey: Data, card: LeonardoIDPublicCard) throws {
        guard let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: privateKey),
              key.publicKey.rawRepresentation == card.publicKey else { throw LeonardoIDRecoveryError.mismatchedKey }
    }

    private static func parseCode(_ code: String) throws -> SymmetricKey {
        let characters = Array(code.utf8.prefix(65))
        guard characters.count == 64,
              characters.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            throw LeonardoIDRecoveryError.invalidCode
        }
        func nibble(_ byte: UInt8) -> UInt8 { byte <= 57 ? byte - 48 : byte - 87 }
        let bytes = stride(from: 0, to: characters.count, by: 2).map {
            (nibble(characters[$0]) << 4) | nibble(characters[$0 + 1])
        }
        return SymmetricKey(data: Data(bytes))
    }
}
