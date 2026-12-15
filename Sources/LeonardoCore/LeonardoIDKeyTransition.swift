import CryptoKit
import Foundation

/// Portable evidence that both keys approved an exact old-card → new-card
/// transition. This proves key possession, never civil identity or trust.
public struct LeonardoIDKeyTransition: Equatable, Sendable {
    public static let maximumWireBytes = 1_122
    public let oldCard: LeonardoIDPublicCard
    public let newCard: LeonardoIDPublicCard
    public let wireBytes: Data

    public enum ValidationError: Error, Equatable, Sendable {
        case oversized, malformed, unsupportedVersion, unsupportedAlgorithm
        case repeatedKey, mismatchedSigningKey, invalidSignature
        case excessiveChain, disconnectedChain
    }

    private init(oldCard: LeonardoIDPublicCard, newCard: LeonardoIDPublicCard, wireBytes: Data) {
        self.oldCard = oldCard
        self.newCard = newCard
        self.wireBytes = wireBytes
    }

    public static func sign(
        oldCard: LeonardoIDPublicCard, newCard: LeonardoIDPublicCard,
        oldPrivateKey: Curve25519.Signing.PrivateKey, newPrivateKey: Curve25519.Signing.PrivateKey
    ) throws -> Self {
        guard oldCard.publicKey != newCard.publicKey else { throw ValidationError.repeatedKey }
        guard oldPrivateKey.publicKey.rawRepresentation == oldCard.publicKey,
              newPrivateKey.publicKey.rawRepresentation == newCard.publicKey else {
            throw ValidationError.mismatchedSigningKey
        }
        var payload = header
        appendCard(oldCard, to: &payload)
        appendCard(newCard, to: &payload)
        let oldSignature = try oldPrivateKey.signature(for: payload)
        let newSignature = try newPrivateKey.signature(for: payload)
        return Self(oldCard: oldCard, newCard: newCard, wireBytes: payload + oldSignature + newSignature)
    }

    /// Bounds and validates both nested cards and both signatures before returning evidence.
    public static func verify(_ bytes: Data) throws -> Self {
        guard bytes.count <= maximumWireBytes else { throw ValidationError.oversized }
        var reader = Reader(bytes: Array(bytes))
        guard try reader.take(magic.count) == magic else { throw ValidationError.malformed }
        guard try reader.byte() == 1 else { throw ValidationError.unsupportedVersion }
        guard try reader.byte() == 1 else { throw ValidationError.unsupportedAlgorithm }
        let oldCard = try LeonardoIDPublicCard.verify(reader.card())
        let newCard = try LeonardoIDPublicCard.verify(reader.card())
        guard oldCard.publicKey != newCard.publicKey else { throw ValidationError.repeatedKey }
        let payload = Data(reader.bytes.prefix(reader.offset))
        let oldSignature = try reader.take(signatureBytes)
        let newSignature = try reader.take(signatureBytes)
        guard reader.offset == reader.bytes.count else { throw ValidationError.malformed }
        let oldKey = try Curve25519.Signing.PublicKey(rawRepresentation: oldCard.publicKey)
        let newKey = try Curve25519.Signing.PublicKey(rawRepresentation: newCard.publicKey)
        guard oldKey.isValidSignature(oldSignature, for: payload),
              newKey.isValidSignature(newSignature, for: payload) else { throw ValidationError.invalidSignature }
        return Self(oldCard: oldCard, newCard: newCard, wireBytes: bytes)
    }

    private static let magic = Data("LIDROT".utf8)
    private static let header = magic + Data([1, 1])
    private static let signatureBytes = 64

    private static func appendCard(_ card: LeonardoIDPublicCard, to payload: inout Data) {
        payload.append(UInt8(card.wireBytes.count >> 8))
        payload.append(UInt8(card.wireBytes.count & 0xff))
        payload.append(card.wireBytes)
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

        mutating func card() throws -> Data {
            let count = (Int(try byte()) << 8) | Int(try byte())
            guard count <= LeonardoIDPublicCard.maximumWireBytes else { throw ValidationError.malformed }
            return try take(count)
        }
    }
}

/// Ordered evidence pinned to an exact caller-selected original public card.
/// Historical cards remain available; verification does not select an identity,
/// enroll/revoke devices, authorize actions, or assign trust to any holder.
public struct LeonardoIDKeyRotationChain: Equatable, Sendable {
    public static let maximumTransitions = 32
    public let cards: [LeonardoIDPublicCard]
    public let transitions: [LeonardoIDKeyTransition]
    public var originalCard: LeonardoIDPublicCard { cards[0] }
    public var currentCard: LeonardoIDPublicCard { cards[cards.count - 1] }

    private init(cards: [LeonardoIDPublicCard], transitions: [LeonardoIDKeyTransition]) {
        self.cards = cards
        self.transitions = transitions
    }

    /// Empty evidence preserves just the pinned original. Unordered graphs,
    /// competing successors, gaps and cycles are rejected, never resolved.
    public static func verify(
        _ encodedTransitions: [Data], pinnedOriginalCard: LeonardoIDPublicCard
    ) throws -> Self {
        guard encodedTransitions.count <= maximumTransitions else {
            throw LeonardoIDKeyTransition.ValidationError.excessiveChain
        }
        // Check every element before parsing or allocating verified results.
        guard encodedTransitions.allSatisfy({ $0.count <= LeonardoIDKeyTransition.maximumWireBytes }) else {
            throw LeonardoIDKeyTransition.ValidationError.oversized
        }
        var cards = [pinnedOriginalCard]
        var transitions: [LeonardoIDKeyTransition] = []
        var seenKeys: Set<Data> = [pinnedOriginalCard.publicKey]
        var previous = pinnedOriginalCard
        for bytes in encodedTransitions {
            let transition = try LeonardoIDKeyTransition.verify(bytes)
            guard transition.oldCard.wireBytes == previous.wireBytes else {
                throw LeonardoIDKeyTransition.ValidationError.disconnectedChain
            }
            guard seenKeys.insert(transition.newCard.publicKey).inserted else {
                throw LeonardoIDKeyTransition.ValidationError.repeatedKey
            }
            cards.append(transition.newCard)
            transitions.append(transition)
            previous = transition.newCard
        }
        return Self(cards: cards, transitions: transitions)
    }
}
