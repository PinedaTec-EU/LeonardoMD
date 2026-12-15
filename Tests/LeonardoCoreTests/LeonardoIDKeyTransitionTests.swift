import CryptoKit
import Foundation
import XCTest
@testable import LeonardoCore

final class LeonardoIDKeyTransitionTests: XCTestCase {
    private struct Identity {
        let key: Curve25519.Signing.PrivateKey
        let card: LeonardoIDPublicCard
    }

    private func identity(_ seed: UInt8, name: String = "Test") throws -> Identity {
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(repeating: seed, count: 32))
        return Identity(key: key, card: try .sign(displayName: name, using: key))
    }

    private func transition(_ old: Identity, _ new: Identity) throws -> LeonardoIDKeyTransition {
        try .sign(oldCard: old.card, newCard: new.card, oldPrivateKey: old.key, newPrivateKey: new.key)
    }

    func testIndependentNodeFixtureWithExactPinnedOriginal() throws {
        let bytes = try XCTUnwrap(Data(base64Encoded: "TElEUk9UAQEAiUxJRENBUkQBAQOhB7/zzhC+HXDdGOdLwJln5NYwm6UNXx3chmQSVTG4AA1MZW9uYXJkbyBUZXN0AA9sZW9AZXhhbXBsZS5jb228ZoKqTQdF2jdPaGaRhnCGXhHuyxsxiC587jmojCkluELh8yAHvLET7hOcNwI1fS7RegKzdXBGp4GeZsaXG54HAIlMSURDQVJEAQEprLrhQbzK8LIuGpTTTQvHNh5SbQv+EsiXlLyTIpZt1wANTGVvbmFyZG8gVGVzdAAPbGVvQGV4YW1wbGUuY29t9dSsCjiOg4xcVs2fW+RKy6yo6sAqYzVzmpyM/3h394z/Sdfp3PNYRqnc3TvENN0/MtUexoi1pCH6VKwQFK39DxPXRcwVSEBi7rH4woJTpxqOXVOcUexWQ4kF4Y7bjB2mcxu5v9PSb+py5wzQNzbyiL0VYL49Go37XUJUFk1uLQFRyqr2xbe7oOSxrRFPZRVhiSz1Opgxv2fTmmTpfJPTgI50AUce3Y8mLt+C5JtmDrCvHcFJLVq4XWZY51WwNCYP"))
        let cardHex = "4c494443415244010103a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8"
            + "000d4c656f6e6172646f2054657374000f6c656f406578616d706c652e636f6d"
            + "bc6682aa4d0745da374f6866918670865e11eecb1b31882e7cee39a88c2925b842e1f32007bcb113ee139c3702357d2ed17a02b3757046a7819e66c6971b9e07"
        let characters = Array(cardHex)
        let cardBytes = try Data(stride(from: 0, to: characters.count, by: 2).map {
            try XCTUnwrap(UInt8(String(characters[$0..<($0 + 2)]), radix: 16))
        })
        let pinned = try LeonardoIDPublicCard.verify(cardBytes)
        let result = try LeonardoIDKeyRotationChain.verify([bytes], pinnedOriginalCard: pinned)
        XCTAssertEqual(bytes.count, 414)
        XCTAssertEqual(SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
                       "af71d2b170a7ee0f5bb0e0d7153561e31aa8af7b9a57f6d55d72ec1ca8874515")
        XCTAssertEqual(result.originalCard.wireBytes, cardBytes)
        XCTAssertEqual(result.originalCard.keyFingerprint, "56475aa75463474c0285df5dbf2bcab73da651358839e9b77481b2eab107708c")
        XCTAssertNotEqual(result.currentCard.publicKey, pinned.publicKey)
        XCTAssertEqual(result.currentCard.displayName, pinned.displayName)
        XCTAssertEqual(result.transitions.first?.wireBytes, bytes)
    }

    func testMultiHopRoundTripPreservesAllHistoricalCards() throws {
        let a = try identity(1), b = try identity(2), c = try identity(3)
        let ab = try transition(a, b), bc = try transition(b, c)
        XCTAssertEqual(try LeonardoIDKeyTransition.verify(ab.wireBytes), ab)
        let chain = try LeonardoIDKeyRotationChain.verify([ab.wireBytes, bc.wireBytes], pinnedOriginalCard: a.card)
        XCTAssertEqual(chain.cards, [a.card, b.card, c.card])
        XCTAssertEqual(chain.transitions, [ab, bc])
        XCTAssertEqual(chain.originalCard, a.card)
        XCTAssertEqual(chain.currentCard, c.card)
        let empty = try LeonardoIDKeyRotationChain.verify([], pinnedOriginalCard: a.card)
        XCTAssertEqual(empty.cards, [a.card])
        XCTAssertEqual(empty.currentCard, a.card)
    }

    func testEveryByteModificationAndTruncationIsRejected() throws {
        let bytes = try transition(identity(1), identity(2)).wireBytes
        for offset in bytes.indices {
            var changed = bytes
            changed[offset] ^= 1
            XCTAssertThrowsError(try LeonardoIDKeyTransition.verify(changed), "offset \(offset)")
        }
        for length in 0..<bytes.count {
            XCTAssertThrowsError(try LeonardoIDKeyTransition.verify(Data(bytes.prefix(length))), "length \(length)")
        }
        XCTAssertThrowsError(try LeonardoIDKeyTransition.verify(bytes + Data([0])))
        XCTAssertThrowsError(try LeonardoIDKeyTransition.verify(Data(repeating: 0, count: 1_123)))
        var impossibleLength = bytes
        impossibleLength[8] = 255
        impossibleLength[9] = 255
        XCTAssertThrowsError(try LeonardoIDKeyTransition.verify(impossibleLength))
    }

    func testUnsupportedHeadersAndEitherMissingSignatureAreRejected() throws {
        let bytes = try transition(identity(1), identity(2)).wireBytes
        for (offset, expected) in [(6, LeonardoIDKeyTransition.ValidationError.unsupportedVersion),
                                   (7, .unsupportedAlgorithm)] {
            var changed = bytes
            changed[offset] = 2
            XCTAssertThrowsError(try LeonardoIDKeyTransition.verify(changed)) {
                XCTAssertEqual($0 as? LeonardoIDKeyTransition.ValidationError, expected)
            }
        }
        for range in [(bytes.count - 128)..<(bytes.count - 64), (bytes.count - 64)..<bytes.count] {
            var changed = bytes
            changed.replaceSubrange(range, with: Data(repeating: 0, count: 64))
            XCTAssertThrowsError(try LeonardoIDKeyTransition.verify(changed)) {
                XCTAssertEqual($0 as? LeonardoIDKeyTransition.ValidationError, .invalidSignature)
            }
        }
    }

    func testWrongSigningKeysAndSameKeyTransitionAreRejected() throws {
        let a = try identity(1), b = try identity(2), c = try identity(3)
        XCTAssertThrowsError(try LeonardoIDKeyTransition.sign(oldCard: a.card, newCard: b.card, oldPrivateKey: c.key, newPrivateKey: b.key))
        XCTAssertThrowsError(try LeonardoIDKeyTransition.sign(oldCard: a.card, newCard: b.card, oldPrivateKey: a.key, newPrivateKey: c.key))
        let renamed = try LeonardoIDPublicCard.sign(displayName: "Renamed", using: a.key)
        XCTAssertThrowsError(try LeonardoIDKeyTransition.sign(oldCard: a.card, newCard: renamed, oldPrivateKey: a.key, newPrivateKey: a.key)) {
            XCTAssertEqual($0 as? LeonardoIDKeyTransition.ValidationError, .repeatedKey)
        }
        var repeatedPayload = Data("LIDROT".utf8) + Data([1, 1])
        for card in [a.card, renamed] {
            repeatedPayload.append(contentsOf: [UInt8(card.wireBytes.count >> 8), UInt8(card.wireBytes.count & 255)])
            repeatedPayload.append(card.wireBytes)
        }
        let signature = try a.key.signature(for: repeatedPayload)
        XCTAssertThrowsError(try LeonardoIDKeyTransition.verify(repeatedPayload + signature + signature)) {
            XCTAssertEqual($0 as? LeonardoIDKeyTransition.ValidationError, .repeatedKey)
        }
    }

    func testForksGapsCyclesOrderAndChangedCardsAreRejected() throws {
        let a = try identity(1), b = try identity(2), c = try identity(3), d = try identity(4)
        let ab = try transition(a, b), ac = try transition(a, c)
        let ba = try transition(b, a), bc = try transition(b, c), cd = try transition(c, d)
        for wires in [[ab.wireBytes, ac.wireBytes], [ab.wireBytes, cd.wireBytes],
                      [bc.wireBytes, ab.wireBytes], [ab.wireBytes, ab.wireBytes]] {
            XCTAssertThrowsError(try LeonardoIDKeyRotationChain.verify(wires, pinnedOriginalCard: a.card))
        }
        XCTAssertThrowsError(try LeonardoIDKeyRotationChain.verify([ab.wireBytes, ba.wireBytes], pinnedOriginalCard: a.card)) {
            XCTAssertEqual($0 as? LeonardoIDKeyTransition.ValidationError, .repeatedKey)
        }
        let changedRoot = try LeonardoIDPublicCard.sign(displayName: "Changed root", using: a.key)
        XCTAssertThrowsError(try LeonardoIDKeyRotationChain.verify([ab.wireBytes], pinnedOriginalCard: changedRoot))
        let changedB = Identity(key: b.key, card: try .sign(displayName: "Changed intermediate", using: b.key))
        let changedBC = try transition(changedB, c)
        XCTAssertThrowsError(try LeonardoIDKeyRotationChain.verify([ab.wireBytes, changedBC.wireBytes], pinnedOriginalCard: a.card))
    }

    func testMaximumCardAndChainBounds() throws {
        let a = try identity(1), b = try identity(2)
        let email = String(repeating: "a", count: 64) + "@" + String(repeating: "b", count: 63)
            + "." + String(repeating: "c", count: 63) + "." + String(repeating: "d", count: 61)
        let old = try LeonardoIDPublicCard.sign(displayName: String(repeating: "x", count: 128), contactEmail: email, using: a.key)
        let new = try LeonardoIDPublicCard.sign(displayName: String(repeating: "y", count: 128), contactEmail: email, using: b.key)
        let largest = try LeonardoIDKeyTransition.sign(oldCard: old, newCard: new, oldPrivateKey: a.key, newPrivateKey: b.key)
        XCTAssertEqual(largest.wireBytes.count, LeonardoIDKeyTransition.maximumWireBytes)
        XCTAssertEqual(try LeonardoIDKeyTransition.verify(largest.wireBytes), largest)
        XCTAssertThrowsError(try LeonardoIDKeyRotationChain.verify([Data(repeating: 0, count: 1_123)], pinnedOriginalCard: a.card)) {
            XCTAssertEqual($0 as? LeonardoIDKeyTransition.ValidationError, .oversized)
        }
        var prior = a
        var wires: [Data] = []
        for seed in UInt8(2)...UInt8(33) {
            let next = try identity(seed)
            wires.append(try transition(prior, next).wireBytes)
            prior = next
        }
        let full = try LeonardoIDKeyRotationChain.verify(wires, pinnedOriginalCard: a.card)
        XCTAssertEqual(full.transitions.count, LeonardoIDKeyRotationChain.maximumTransitions)
        XCTAssertEqual(full.cards.count, 33)
        wires.append(largest.wireBytes)
        XCTAssertThrowsError(try LeonardoIDKeyRotationChain.verify(wires, pinnedOriginalCard: a.card)) {
            XCTAssertEqual($0 as? LeonardoIDKeyTransition.ValidationError, .excessiveChain)
        }
    }
}
