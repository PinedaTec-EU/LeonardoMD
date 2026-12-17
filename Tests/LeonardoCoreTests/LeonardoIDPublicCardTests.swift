import CryptoKit
import Foundation
import XCTest
@testable import LeonardoCore

final class LeonardoIDPublicCardTests: XCTestCase {
    private func key() throws -> Curve25519.Signing.PrivateKey {
        try Curve25519.Signing.PrivateKey(rawRepresentation: Data(0..<32))
    }

    private func fixture() throws -> LeonardoIDPublicCard {
        try .sign(displayName: "Leonardo Test", contactEmail: "leo@example.com", using: key())
    }

    func testIndependentFixedVectorAndCanonicalPayloadRoundTrip() throws {
        // Node's independent Ed25519 fixture; CryptoKit may randomize signatures.
        let vectorHex = "4c494443415244010103a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8"
            + "000d4c656f6e6172646f2054657374000f6c656f406578616d706c652e636f6d"
            + "bc6682aa4d0745da374f6866918670865e11eecb1b31882e7cee39a88c2925b842e1f32007bcb113ee139c3702357d2ed17a02b3757046a7819e66c6971b9e07"
        let vectorCharacters = Array(vectorHex)
        let vector = try Data(stride(from: 0, to: vectorCharacters.count, by: 2).map {
            try XCTUnwrap(UInt8(String(vectorCharacters[$0..<($0 + 2)]), radix: 16))
        })
        let independent = try LeonardoIDPublicCard.verify(vector)
        XCTAssertEqual(independent.displayName, "Leonardo Test")
        XCTAssertEqual(independent.contactEmail, "leo@example.com")
        XCTAssertEqual(independent.wireBytes, vector)
        let card = try fixture()
        XCTAssertEqual(card.wireBytes.dropLast(64), vector.dropLast(64))
        XCTAssertEqual(card.wireBytes.dropLast(64), try fixture().wireBytes.dropLast(64))
        XCTAssertEqual(try LeonardoIDPublicCard.verify(card.wireBytes), card)
        XCTAssertEqual(card.wireBytes.count, 137)
        XCTAssertEqual(card.publicKey.hex,
                       "03a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8")
        XCTAssertEqual(card.keyFingerprint,
                       "56475aa75463474c0285df5dbf2bcab73da651358839e9b77481b2eab107708c")
        XCTAssertEqual(card.shortDisplayID, "LID-5647-5AA7-5463")
    }

    func testOptionalEmailUnicodeNameAndMaximumBounds() throws {
        let unicode = try LeonardoIDPublicCard.sign(displayName: "José 日本語", using: key())
        XCTAssertNil(try LeonardoIDPublicCard.verify(unicode.wireBytes).contactEmail)
        let email = String(repeating: "a", count: 64) + "@"
            + String(repeating: "b", count: 63) + "."
            + String(repeating: "c", count: 63) + "." + String(repeating: "d", count: 61)
        XCTAssertEqual(email.utf8.count, 254)
        let maximum = try LeonardoIDPublicCard.sign(
            displayName: String(repeating: "n", count: 128), contactEmail: email, using: key())
        XCTAssertEqual(maximum.wireBytes.count, LeonardoIDPublicCard.maximumWireBytes)
        XCTAssertEqual(try LeonardoIDPublicCard.verify(maximum.wireBytes), maximum)
    }

    func testEverySingleByteModificationAndEveryTruncationIsRejected() throws {
        let bytes = try fixture().wireBytes
        for offset in bytes.indices {
            var changed = bytes
            changed[offset] ^= 1
            XCTAssertThrowsError(try LeonardoIDPublicCard.verify(changed), "offset \(offset)")
        }
        for count in 0..<bytes.count {
            XCTAssertThrowsError(try LeonardoIDPublicCard.verify(Data(bytes.prefix(count))), "length \(count)")
        }
    }

    func testUnsupportedOversizedTrailingAndInvalidLengthCards() throws {
        let bytes = try fixture().wireBytes
        for (offset, expected) in [(7, LeonardoIDPublicCard.ValidationError.unsupportedVersion),
                                   (8, .unsupportedAlgorithm)] {
            var changed = bytes
            changed[offset] = 2
            XCTAssertThrowsError(try LeonardoIDPublicCard.verify(changed)) {
                XCTAssertEqual($0 as? LeonardoIDPublicCard.ValidationError, expected)
            }
        }
        XCTAssertThrowsError(try LeonardoIDPublicCard.verify(Data(repeating: 0, count: 492))) {
            XCTAssertEqual($0 as? LeonardoIDPublicCard.ValidationError, .oversized)
        }
        XCTAssertThrowsError(try LeonardoIDPublicCard.verify(bytes + Data([0])))
        var impossibleLength = bytes
        impossibleLength[41] = 255
        impossibleLength[42] = 255
        XCTAssertThrowsError(try LeonardoIDPublicCard.verify(impossibleLength))
    }

    func testInvalidMetadataCannotBeSigned() throws {
        for name in ["", " leading", "trailing ", "line\nbreak", "a\u{0}b", "a\u{202e}b",
                     "e\u{301}", String(repeating: "é", count: 65)] {
            XCTAssertThrowsError(try LeonardoIDPublicCard.sign(displayName: name, using: key()), name)
        }
        for email in ["", "a", "a@localhost", "a@@b.com", ".a@b.com", "a..b@c.com", "a@-b.com",
                      "a@b..com", "a@b.com\n", "é@b.com", "Name <a@b.com>",
                      String(repeating: "x", count: 65) + "@b.com"] {
            XCTAssertThrowsError(try LeonardoIDPublicCard.sign(
                displayName: "Name", contactEmail: email, using: key()), email)
        }
    }

    func testSignedInvalidUTF8AndNoncanonicalNameAreRejected() throws {
        let card = try fixture()
        var invalidUTF8 = Data(card.wireBytes.dropLast(64))
        invalidUTF8[43] = 255
        invalidUTF8.append(try key().signature(for: invalidUTF8))
        XCTAssertThrowsError(try LeonardoIDPublicCard.verify(invalidUTF8))

        var invalidName = Data(card.wireBytes.dropLast(64))
        invalidName[43] = 32
        invalidName.append(try key().signature(for: invalidName))
        XCTAssertThrowsError(try LeonardoIDPublicCard.verify(invalidName)) {
            XCTAssertEqual($0 as? LeonardoIDPublicCard.ValidationError, .invalidDisplayName)
        }
    }

    func testDifferentSignerAndProfileChangesHaveExplicitIdentitySemantics() throws {
        let original = try fixture()
        let renamed = try LeonardoIDPublicCard.sign(displayName: "Renamed", using: key())
        XCTAssertEqual(original.keyFingerprint, renamed.keyFingerprint)
        XCTAssertNotEqual(original.wireBytes, renamed.wireBytes)
        let otherKey = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(repeating: 42, count: 32))
        let other = try LeonardoIDPublicCard.sign(displayName: original.displayName, using: otherKey)
        XCTAssertNotEqual(original.keyFingerprint, other.keyFingerprint)
        var swapped = original.wireBytes
        swapped.replaceSubrange(9..<41, with: other.publicKey)
        XCTAssertThrowsError(try LeonardoIDPublicCard.verify(swapped)) {
            XCTAssertEqual($0 as? LeonardoIDPublicCard.ValidationError, .invalidSignature)
        }
    }
}

private extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
