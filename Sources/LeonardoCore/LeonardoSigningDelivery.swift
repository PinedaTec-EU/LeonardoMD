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
        guard request.session.state == .active, request.session.pendingPositionIDs.first == positionID,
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
        local: LeonardoGuidedSigningSession,
        document: LeonardoDocument,
        resources: [LeonardoSigningResource] = [],
        trustStore: LeonardoSigningTrustStore
    ) throws -> LeonardoGuidedSigningSession {
        let original = request.session
        let incoming = reply.session
        guard let location = local.documentLocation, local.id == id,
              local.state == .active, local.completionOrder == original.completionOrder,
              local.positions == original.positions,
              incoming.id == id, incoming.identityCommitmentSalt == original.identityCommitmentSalt,
              reply.sourceSHA256 == request.sourceSHA256,
              incoming.completionOrder == original.completionOrder + [positionID],
              incoming.positions[positionID]?.signature != nil,
              incoming.positions[positionID]?.assignment == original.positions[positionID]?.assignment else {
            throw Failure.wrongTurn
        }
        try request.validate(against: document, resources: resources, trustStore: trustStore)
        try reply.validate(against: document, resources: resources, trustStore: trustStore)
        return try reply.reboundSession(onto: local, documentLocation: location)
    }
}

extension LeonardoSigningDelivery {
    // Leave room for both encrypted fields and CloudKit metadata in one record.
    static let maximumPayload = 384 * 1024
    public var recordName: String { "turn-\(id.uuidString)-\(request.session.completionOrder.count)" }

    private struct Wire: Codable {
        let position: String
        let request: Data
    }

    func payload() throws -> Data {
        let encoded = try LeonardoSigningExchange.encoded(request)
        guard encoded.count <= Self.maximumPayload else { throw Failure.tooLarge }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(Wire(position: positionID, request: encoded))
        guard data.count <= Self.maximumPayload else { throw Failure.tooLarge }
        return data
    }

    static func decode(_ data: Data, recordName: String) throws -> Self {
        guard data.count <= maximumPayload else { throw Failure.tooLarge }
        let wire = try PropertyListDecoder().decode(Wire.self, from: data)
        let result = try Self(request: LeonardoSigningExchange.decoded(wire.request), positionID: wire.position)
        guard result.recordName == recordName else { throw Failure.malformed }
        return result
    }
}
