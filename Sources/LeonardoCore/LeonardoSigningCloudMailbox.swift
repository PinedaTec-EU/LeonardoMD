#if canImport(CloudKit)
import CloudKit
import Foundation

/// Private database only. No public links, cross-account sharing or automatic
/// trust. Pushes are invalidation hints. Hosts must refresh and check trust.
public actor LeonardoSigningCloudMailbox {
    private static let recordType = "LeonardoSigningTurnV1"
    private static let subscriptionID = "LeonardoSigningTurnChangesV1"
    private let database: CKDatabase

    public init(containerIdentifier: String) throws {
        guard containerIdentifier.hasPrefix("iCloud."), containerIdentifier.count > 7,
              !containerIdentifier.contains("*") else { throw LeonardoSigningDelivery.Failure.malformed }
        database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
    }

    public func subscribe() async throws {
        let subscription = CKQuerySubscription(
            recordType: Self.recordType, predicate: NSPredicate(value: true),
            subscriptionID: Self.subscriptionID,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate, .firesOnRecordDeletion]
        )
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try await database.save(subscription)
    }

    /// Discover unanswered records after launch, reconnect or a missed push.
    /// Results are untrusted candidates. Never notify or sign from this list alone.
    public func visitPending(
        senders: LeonardoSigningSenders,
        receive: @Sendable ([LeonardoSigningInvitation]) async throws -> Void
    ) async throws {
        let query = CKQuery(recordType: Self.recordType, predicate: NSPredicate(value: true))
        var page = try await database.records(matching: query, resultsLimit: 16)
        var seen = Set<CKRecord.ID>()
        while true {
            try Task.checkCancellation()
            var pending: [LeonardoSigningInvitation] = []
            for (id, result) in page.matchResults {
                let record = try result.get()
                guard seen.insert(id).inserted, record.encryptedValues["reply"] == nil else { continue }
                // Quarantine malformed or untrusted rows without hiding valid siblings.
                guard let bytes = record.encryptedValues["request"] as? Data,
                      let invitation = try? LeonardoSigningInvitation.open(
                          bytes, recordName: id.recordName, senders: senders
                      ) else { continue }
                pending.append(invitation)
            }
            if !pending.isEmpty { try await receive(pending) }
            guard let cursor = page.queryCursor else { return }
            page = try await database.records(continuingMatchFrom: cursor, resultsLimit: 16)
        }
    }

    public func send(_ invitation: LeonardoSigningInvitation) async throws {
        let record = CKRecord(recordType: Self.recordType, recordID: recordID(invitation))
        record.encryptedValues["request"] = invitation.bytes as NSData
        try await save(record)
    }

    /// The change tag read here prevents two devices from completing a turn.
    public func answer(_ invitation: LeonardoSigningInvitation, reply: LeonardoSigningExchange, senders: LeonardoSigningSenders,
                       local: LeonardoGuidedSigningSession, document: LeonardoDocument,
                       resources: [LeonardoSigningResource] = [], trustStore: LeonardoSigningTrustStore) async throws {
        guard senders.allows(invitation.senderKey) else { throw LeonardoSigningError.invalidSignature }
        _ = try invitation.delivery.verifiedReply(reply, local: local, document: document, resources: resources, trustStore: trustStore)
        let bytes = try LeonardoSigningExchange.encoded(reply)
        let record = try await fetch(invitation)
        guard record.encryptedValues["reply"] == nil else { throw LeonardoSigningDelivery.Failure.alreadyAnswered }
        guard bytes.count <= LeonardoSigningDelivery.maximumPayload else { throw LeonardoSigningDelivery.Failure.tooLarge }
        record.encryptedValues["reply"] = bytes as NSData
        try await save(record)
    }

    public func received(_ invitation: LeonardoSigningInvitation, local: LeonardoGuidedSigningSession,
                         document: LeonardoDocument, resources: [LeonardoSigningResource] = [],
                         trustStore: LeonardoSigningTrustStore) async throws -> LeonardoGuidedSigningSession? {
        let record = try await fetch(invitation)
        guard let value = record.encryptedValues["reply"] else { return nil }
        guard let bytes = value as? Data, bytes.count <= LeonardoSigningDelivery.maximumPayload else {
            throw LeonardoSigningDelivery.Failure.malformed
        }
        return try invitation.delivery.verifiedReply(LeonardoSigningExchange.decoded(bytes), local: local, document: document, resources: resources, trustStore: trustStore)
    }

    private func recordID(_ invitation: LeonardoSigningInvitation) -> CKRecord.ID {
        CKRecord.ID(recordName: invitation.delivery.recordName)
    }

    private func fetch(_ invitation: LeonardoSigningInvitation) async throws -> CKRecord {
        let record = try await database.record(for: recordID(invitation))
        guard record.recordType == Self.recordType,
              let data = record.encryptedValues["request"] as? Data,
              data == invitation.bytes else {
            throw LeonardoSigningDelivery.Failure.malformed
        }
        return record
    }

    private func save(_ record: CKRecord) async throws {
        try Task.checkCancellation()
        let result = try await database.modifyRecords(saving: [record], deleting: [],
                                                       savePolicy: .ifServerRecordUnchanged, atomically: true)
        guard let outcome = result.saveResults[record.recordID] else { throw LeonardoSigningDelivery.Failure.malformed }
        _ = try outcome.get()
    }
}
#endif
