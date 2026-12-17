import Foundation

/// A single outstanding turn. Keep the original locally. Neither CloudKit nor
/// an incoming envelope is an authority for the document or credential.
public struct LeonardoSigningDelivery: Sendable {
    public enum Failure: Error, Equatable {
        case wrongTurn, tooLarge, alreadyAnswered, malformed
    }

    public let request: LeonardoSigningExchange
    public let positionID: String
    public var id: UUID { request.session.id }

    public init(request: LeonardoSigningExchange, positionID: String) throws {
        guard request.session.state == .active,
              let position = request.session.positions[positionID],
              position.assignment != nil, position.signature == nil else {
            throw Failure.wrongTurn
        }
        self.request = request
        self.positionID = positionID
    }

    /// Apply only one new proof. A caller must still commit against the
    /// unchanged local session and independently enforce device authorization.
    public func verifiedReply(
        _ reply: LeonardoSigningExchange,
        trustStore: LeonardoSigningTrustStore
    ) throws -> LeonardoGuidedSigningSession {
        let original = request.session
        let incoming = reply.session
        guard incoming.id == id, incoming.identityCommitmentSalt == original.identityCommitmentSalt,
              reply.sourceSHA256 == request.sourceSHA256,
              incoming.completionOrder == original.completionOrder + [positionID],
              incoming.positions[positionID]?.signature != nil,
              incoming.positions[positionID]?.assignment == original.positions[positionID]?.assignment else {
            throw Failure.wrongTurn
        }
        let document = try request.document()
        let resources = try request.signingResources()
        try request.validate(against: document, resources: resources, trustStore: trustStore)
        try reply.validate(against: document, resources: resources, trustStore: trustStore)
        return try reply.reboundSession(onto: original, documentLocation: nil)
    }
}
