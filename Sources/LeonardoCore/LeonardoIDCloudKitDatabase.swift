#if canImport(CloudKit)
import CloudKit
import Foundation

extension LeonardoIDCloudRegistry {
    /// Use a host-configured container shared by the owner's signed apps.
    public init(profileFingerprint: Data, authorityPublicKey: Data, containerIdentifier: String) throws {
        guard !containerIdentifier.isEmpty else { throw LeonardoIDDeviceError.malformed }
        try self.init(profileFingerprint: profileFingerprint, authorityPublicKey: authorityPublicKey,
                      database: LeonardoIDCloudKitDatabase(containerIdentifier: containerIdentifier))
    }
}

/// Uses only the container's private database and direct record fetches. System
/// fields carry CloudKit's change tag; saves always use ifServerRecordUnchanged.
private actor LeonardoIDCloudKitDatabase: LeonardoIDPrivateRegistryDatabase {
    private let container: CKContainer
    init(containerIdentifier: String) { container = CKContainer(identifier: containerIdentifier) }

    func fetch(recordName: String) async throws -> LeonardoIDCloudRegistryRecord? {
        guard try await container.accountStatus() == .available else { throw LeonardoIDCloudRegistryError.unavailable }
        do {
            let record = try await container.privateCloudDatabase.record(for: CKRecord.ID(recordName: recordName))
            guard record.recordType == "LeonardoIDRegistry", let bytes = record["registry"] as? Data,
                  bytes.count <= LeonardoIDDeviceRegistry.maximumWireBytes else { throw LeonardoIDDeviceError.malformed }
            let coder = NSKeyedArchiver(requiringSecureCoding: true)
            record.encodeSystemFields(with: coder)
            coder.finishEncoding()
            return LeonardoIDCloudRegistryRecord(bytes: bytes, version: coder.encodedData)
        } catch let error as CKError where error.code == .unknownItem { return nil }
    }

    func save(recordName: String, bytes: Data, version: Data?) async throws {
        guard try await container.accountStatus() == .available else { throw LeonardoIDCloudRegistryError.unavailable }
        let record: CKRecord
        if let version {
            let coder = try NSKeyedUnarchiver(forReadingFrom: version)
            coder.requiresSecureCoding = true
            defer { coder.finishDecoding() }
            guard let restored = CKRecord(coder: coder), restored.recordID == CKRecord.ID(recordName: recordName), restored.recordChangeTag != nil,
                  restored.recordType == "LeonardoIDRegistry" else { throw LeonardoIDDeviceError.malformed }
            record = restored
        } else {
            record = CKRecord(recordType: "LeonardoIDRegistry", recordID: CKRecord.ID(recordName: recordName))
        }
        record["registry"] = bytes as CKRecordValue
        try Task.checkCancellation()
        do {
            let result = try await container.privateCloudDatabase.modifyRecords(
                saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true
            )
            guard let saved = result.saveResults[record.recordID] else { throw LeonardoIDCloudRegistryError.unavailable }
            _ = try saved.get()
        } catch let error as CKError where error.code == .serverRecordChanged {
            throw LeonardoIDCloudRegistryError.conflict
        }
    }
}
#endif
