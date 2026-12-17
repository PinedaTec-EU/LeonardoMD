import CryptoKit
import Darwin
import Foundation

/// App-owned durable high-water mark. The caller must independently pin both
/// anchors. File deletion/whole-file rollback outside this store is not detected;
/// preserve its local state and independently protect the transport freshness boundary.
public actor LeonardoIDDeviceRegistryStore {
    private let fileURL: URL
    private let profile: Data
    private let authority: Data

    public init(fileURL: URL, profileFingerprint: Data, authorityPublicKey: Data) throws {
        guard profileFingerprint.count == 32, authorityPublicKey.count == 32 else { throw LeonardoIDDeviceError.malformed }
        guard Data(SHA256.hash(data: authorityPublicKey)) != profileFingerprint else { throw LeonardoIDDeviceError.roleKeyReuse }
        self.fileURL = fileURL; self.profile = profileFingerprint; self.authority = authorityPublicKey
    }

    /// Offline historical inspection only; it never grants permission for a new operation.
    public func historicalRegistry() throws -> LeonardoIDDeviceRegistry? {
        try ProcessFileLock.transaction(for: fileURL) { try load() }
    }

    @discardableResult
    public func accept(_ bytes: Data) throws -> LeonardoIDDeviceRegistry {
        let registry = try verify(bytes)
        return try ProcessFileLock.transaction(for: fileURL) { try advance(registry); return registry }
    }

    /// The digest must identify the caller's exact intended operation. The closure
    /// performs that operation synchronously under the final high-water lock.
    /// Neither a cached roster nor a previous result can authorize another call.
    public func performOperation(
        operationDigest: Data, device: any LeonardoIDDeviceProofSigner,
        source: any LeonardoIDFreshRegistrySource, operation: @Sendable () throws -> Void
    ) async throws -> LeonardoIDDeviceOperationOutcome {
        let result = try await performProtectedOperation(operationDigest: operationDigest, device: device, source: source, operation: operation)
        switch result {
        case .performed: return .performed
        case .deferred: return .deferred
        case .denied: return .denied
        }
    }

    public func performProtectedOperation<Value: Sendable>(
        operationDigest: Data, device: any LeonardoIDDeviceProofSigner,
        source: any LeonardoIDFreshRegistrySource, credentialBinding: LeonardoIDSigningBinding? = nil,
        operation: @Sendable () throws -> Value
    ) async throws -> LeonardoIDProtectedOperationResult<Value> {
        try Task.checkCancellation()
        guard operationDigest.count == 32 else { throw LeonardoIDDeviceError.malformed }
        let deviceKey = device.publicKey
        try LeonardoIDDeviceRegistry.validateRoleKey(deviceKey, profile: profile, authority: authority)
        if let binding = credentialBinding {
            guard binding.profileFingerprint == profile else { throw LeonardoIDDeviceError.wrongAnchor }
            try LeonardoIDDeviceRegistry.validateRoleKey(binding.credentialPublicKey, profile: profile, authority: authority)
            guard binding.credentialPublicKey != deviceKey else { throw LeonardoIDDeviceError.roleKeyReuse }
        }
        let context = freshContext(operationDigest: operationDigest, deviceKey: deviceKey)
        guard let registry = try await freshRegistry(context: context, source: source) else { return .deferred }
        if let binding = credentialBinding,
           registry.devices.contains(where: { $0.publicKey == binding.credentialPublicKey }) {
            throw LeonardoIDDeviceError.roleKeyReuse
        }
        guard registry.devices.first(where: { $0.publicKey == deviceKey })?.status == .active else { return .denied }
        let challenge = LeonardoIDDeviceOperationChallenge(context: context, registryDigest: registry.payloadDigest)
        let proof: Data
        do { proof = try await device.proof(for: challenge) }
        catch { try Task.checkCancellation(); return .deferred }
        try Task.checkCancellation()
        guard proof.count == 64,
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: deviceKey),
              key.isValidSignature(proof, for: challenge.canonicalPayload) else { throw LeonardoIDDeviceError.invalidProof }
        let finalContext = freshContext(operationDigest: operationDigest, deviceKey: deviceKey)
        guard let final = try await freshRegistry(context: finalContext, source: source) else { return .deferred }
        guard final.canonicalPayload == registry.canonicalPayload else { throw LeonardoIDDeviceError.staleOperation }
        return try ProcessFileLock.transaction(for: fileURL) {
            try Task.checkCancellation()
            guard let latest = try load(), latest.canonicalPayload == registry.canonicalPayload else {
                throw LeonardoIDDeviceError.staleOperation
            }
            try Task.checkCancellation()
            return .performed(try operation())
        }
    }

    /// Issuance reads and persists the current roster under the same cross-process
    /// lock. Callers cannot supply an obsolete snapshot to fork the authority.
    func issue(profileFingerprint: Data, authorityPublicKey: Data,
               transition: (LeonardoIDDeviceRegistry?) throws -> LeonardoIDDeviceRegistry) throws -> LeonardoIDDeviceRegistry {
        guard profileFingerprint == profile, authorityPublicKey == authority else { throw LeonardoIDDeviceError.wrongAnchor }
        return try ProcessFileLock.transaction(for: fileURL) {
            try Task.checkCancellation()
            let next = try transition(load())
            _ = try verify(next.wireBytes)
            try advance(next)
            return next
        }
    }

    private func freshContext(operationDigest: Data, deviceKey: Data) -> Data {
        let nonce = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        return Data("LIDFRE".utf8) + Data([1, 1]) + profile + authority + nonce + operationDigest + deviceKey
    }

    private func freshRegistry(context: Data, source: any LeonardoIDFreshRegistrySource) async throws -> LeonardoIDDeviceRegistry? {
        let response: LeonardoIDFreshRegistryResponse
        do { response = try await source.fetchLatest(context: context) }
        catch { try Task.checkCancellation(); return nil }
        try Task.checkCancellation()
        guard response.context == context else { throw LeonardoIDDeviceError.wrongContext }
        let registry = try verify(response.registryBytes)
        try ProcessFileLock.transaction(for: fileURL) { try advance(registry) }
        return registry
    }

    private func verify(_ bytes: Data) throws -> LeonardoIDDeviceRegistry {
        try LeonardoIDDeviceRegistry.verify(bytes, profileFingerprint: profile, authorityPublicKey: authority)
    }

    private func advance(_ incoming: LeonardoIDDeviceRegistry) throws {
        if let current = try load() {
            guard incoming.revision >= current.revision else { throw LeonardoIDDeviceError.rollback }
            if incoming.revision == current.revision {
                guard incoming.canonicalPayload == current.canonicalPayload else { throw LeonardoIDDeviceError.fork }
                return
            }
            for previous in current.devices {
                guard let next = incoming.devices.first(where: { $0.publicKey == previous.publicKey }) else {
                    throw LeonardoIDDeviceError.droppedDevice
                }
                guard previous.status != .revoked || next.status == .revoked else { throw LeonardoIDDeviceError.reactivatedDevice }
            }
        }
        try save(incoming.wireBytes)
    }

    private func load() throws -> LeonardoIDDeviceRegistry? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw LeonardoIDDeviceError.malformed }
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        let bytes = try handle.read(upToCount: LeonardoIDDeviceRegistry.maximumWireBytes + 1) ?? Data()
        return try verify(bytes)
    }

    private func save(_ bytes: Data) throws {
        let parent = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let temporary = parent.appendingPathComponent(".leonardo-device-\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try bytes.write(to: temporary, options: [.withoutOverwriting])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
        guard rename(temporary.path, fileURL.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
}
