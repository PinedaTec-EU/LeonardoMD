import CryptoKit
import Foundation

/// An explicit trusted caller mapping, not a relationship inferred from a name,
/// signature, document or roster. Establish this binding outside editable documents.
public struct LeonardoIDSigningBinding: Sendable {
    public let profileFingerprint: Data
    public let signerProfileID: UUID
    public let credentialPublicKey: Data
    public init(profileFingerprint: Data, signerProfileID: UUID, credentialPublicKey: Data) throws {
        guard profileFingerprint.count == 32, credentialPublicKey.count == 32 else { throw LeonardoIDDeviceError.malformed }
        self.profileFingerprint = profileFingerprint; self.signerProfileID = signerProfileID
        self.credentialPublicKey = credentialPublicKey
    }
}

public struct LeonardoIDGuidedSigningSuccess: Sendable {
    public let session: LeonardoGuidedSigningSession
    public let signature: LeonardoDetachedSignature
}

public enum LeonardoIDGuidedSigningError: Error, Equatable, Sendable { case bindingMismatch }

public struct LeonardoIDGuidedSigningPolicy: Sendable {
    public let binding: LeonardoIDSigningBinding
    public let registryStore: LeonardoIDDeviceRegistryStore
    public let device: any LeonardoIDDeviceProofSigner
    public let source: any LeonardoIDFreshRegistrySource
    public init(binding: LeonardoIDSigningBinding, registryStore: LeonardoIDDeviceRegistryStore,
                device: any LeonardoIDDeviceProofSigner, source: any LeonardoIDFreshRegistrySource) {
        self.binding = binding; self.registryStore = registryStore; self.device = device; self.source = source
    }
}

extension LeonardoGuidedSigningSession {
    /// Opt-in integration. The original value remains unchanged on every outcome.
    /// A signed session is returned only after two fresh reads and device proof;
    /// the pre-existing offline sign API retains its independent behavior.
    public func signWithLeonardoIDDevicePolicy(
        positionID: String, keyPair: LeonardoSigningKeyPair, document: LeonardoDocument,
        resources: [LeonardoSigningResource] = [], trustStore: LeonardoSigningTrustStore, at: Date,
        policy: LeonardoIDGuidedSigningPolicy
    ) async throws -> LeonardoIDProtectedOperationResult<LeonardoIDGuidedSigningSuccess> {
        try Task.checkCancellation()
        let binding = policy.binding
        guard binding.credentialPublicKey == keyPair.credential.publicKey else { throw LeonardoIDGuidedSigningError.bindingMismatch }
        var candidate = self
        let prepared = try candidate.prepareSigningProof(positionID: positionID, keyPair: keyPair, document: document,
                                                          resources: resources, trustStore: trustStore, at: at)
        guard prepared.proof.profileID == binding.signerProfileID else { throw LeonardoIDGuidedSigningError.bindingMismatch }
        let payload = Data("LIDSGN".utf8) + Data([1, 1]) + keyPair.credential.publicKey
            + (try LeonardoSignatureVerifier.canonicalData(prepared.proof))
        return try await policy.registryStore.performProtectedOperation(
            operationDigest: Data(SHA256.hash(data: payload)), device: policy.device, source: policy.source, credentialBinding: binding
        ) {
            let signed = try prepared.sign(using: keyPair)
            return LeonardoIDGuidedSigningSuccess(session: signed.session, signature: signed.signature)
        }
    }
}
