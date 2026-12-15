import Foundation

/// Implementations must make a latest authoritative transport read on EVERY
/// call, bypass caches, and echo the supplied context only for that read.
/// The transport is a trusted freshness boundary (for example a server-backed
/// CloudKit read), not proof supplied by the roster signature or an online owner.
public protocol LeonardoIDFreshRegistrySource: Sendable {
    func fetchLatest(context: Data) async throws -> LeonardoIDFreshRegistryResponse
}

public struct LeonardoIDFreshRegistryResponse: Sendable {
    public let context: Data
    public let registryBytes: Data
    public init(context: Data, registryBytes: Data) { self.context = context; self.registryBytes = registryBytes }
}

/// Implementations retain their device key privately; only operation-specific
/// signatures cross this boundary. The profile/authority key cannot act as a device.
public protocol LeonardoIDDeviceProofSigner: Sendable {
    var publicKey: Data { get }
    func proof(for challenge: LeonardoIDDeviceOperationChallenge) async throws -> Data
}

public struct LeonardoIDDeviceOperationChallenge: Sendable {
    public let canonicalPayload: Data
    init(context: Data, registryDigest: Data) {
        canonicalPayload = Data("LIDOPR".utf8) + Data([1, 1]) + context.dropFirst(8) + registryDigest
    }
}

public enum LeonardoIDDeviceOperationOutcome: Equatable, Sendable {
    case performed, deferred, denied
}

/// A completed operation's typed result, never a reusable permission object.
public enum LeonardoIDProtectedOperationResult<Value: Sendable>: Sendable {
    case performed(Value), deferred, denied
}
