import CryptoKit
import Foundation
import Darwin

/// Implementations must protect private bytes, atomically refuse duplicate inserts,
/// and never generate a replacement when a referenced key cannot be read.
protocol LeonardoIDProtectedKeyStorage: Sendable {
    func privateKey(reference: String) throws -> Data?
    func insertPrivateKey(_ bytes: Data, reference: String) throws
    func removePrivateKey(reference: String) throws
}

public enum LeonardoIDProfileKind: String, Codable, CaseIterable, Sendable {
    case personal, professional
}

public struct LeonardoIDLocalProfile: Equatable, Sendable {
    public enum KeyAvailability: Equatable, Sendable { case available, missing, mismatched, unavailable }
    public let kind: LeonardoIDProfileKind
    public let card: LeonardoIDPublicCard
    public let keyAvailability: KeyAvailability
    public let rotationHistory: LeonardoIDKeyRotationChain
    public var id: String { card.keyFingerprint }
    public var orderedCards: [LeonardoIDPublicCard] { rotationHistory.cards }
    public var historicalCards: [LeonardoIDPublicCard] { Array(orderedCards.dropLast()) }
}

public struct LeonardoIDProfileSnapshot: Equatable, Sendable {
    public let profiles: [LeonardoIDLocalProfile]
    public let activeProfileID: String?
    public var activeProfile: LeonardoIDLocalProfile? {
        profiles.first { $0.id == activeProfileID }
    }
}

/// Local profile custody and explicit encrypted recovery. This is not a device
/// revocation, directory, trust or multi-device authorization implementation.
/// The metadata URL must be in application-owned local storage, never a document.
public actor LeonardoIDProfileStore {
    public enum StoreError: Error, Equatable, Sendable {
        case invalidMetadata, unsupportedVersion, oversizedMetadata
        case unknownProfile, missingKey, mismatchedKey, unavailableKey
        case persistenceFailedKeyRetained(reference: String)
    }

    private let metadataURL: URL
    private let keys: any LeonardoIDProtectedKeyStorage
    private static let maximumMetadataBytes = 262_144
    private static let keyPrefix = "leonardo-id-v1-"

    public init(metadataURL: URL) {
        self.metadataURL = metadataURL
        self.keys = LeonardoIDKeychainStorage()
    }

    init(metadataURL: URL, keys: any LeonardoIDProtectedKeyStorage) {
        self.metadataURL = metadataURL
        self.keys = keys
    }

    public func snapshot() throws -> LeonardoIDProfileSnapshot {
        try ProcessFileLock.transaction(for: metadataURL) {
            try validated(load())
        }
    }

    /// Creation never changes active selection. Call selectActive explicitly.
    @discardableResult
    public func createProfile(
        kind: LeonardoIDProfileKind, displayName: String, contactEmail: String? = nil
    ) throws -> LeonardoIDLocalProfile {
        try ProcessFileLock.transaction(for: metadataURL) {
            var state = try load()
            _ = try validated(state)
            let key = Curve25519.Signing.PrivateKey()
            let card = try LeonardoIDPublicCard.sign(
                displayName: displayName, contactEmail: contactEmail, using: key)
            let reference = Self.keyPrefix + card.keyFingerprint
            let record = Record(kind: kind, publicCard: card.wireBytes, keyReference: reference,
                                originalCard: card.wireBytes, transitions: [])
            state.profiles.append(record)
            try insertKeyAndSave(key.rawRepresentation, reference: reference, state: state)
            return try profile(from: record)
        }
    }

    /// nil explicitly clears the active profile; a missing/locked key never switches identities.
    public func selectActive(profileID: String?) throws {
        try ProcessFileLock.transaction(for: metadataURL) {
            var state = try load()
            let current = try validated(state)
            if let profileID {
                guard let target = current.profiles.first(where: { $0.id == profileID }) else {
                    throw StoreError.unknownProfile
                }
                switch target.keyAvailability {
                case .available: break
                case .missing: throw StoreError.missingKey
                case .mismatched: throw StoreError.mismatchedKey
                case .unavailable: throw StoreError.unavailableKey
                }
            }
            state.activeProfileID = profileID
            try save(state)
        }
    }

    /// Generates a separate random recovery code for every export. The caller
    /// must keep the code separately from the encrypted backup.
    public func exportRecovery(profileID: String) throws -> LeonardoIDRecoveryBackup {
        try ProcessFileLock.transaction(for: metadataURL) {
            let state = try load()
            let snapshot = try validated(state)
            guard let profile = snapshot.profiles.first(where: { $0.id == profileID }) else {
                throw StoreError.unknownProfile
            }
            guard let privateKey = try keys.privateKey(reference: Self.keyPrefix + profile.id) else {
                throw StoreError.missingKey
            }
            return try LeonardoIDRecoveryCodec.seal(kind: profile.kind, privateKey: privateKey, card: profile.card)
        }
    }

    /// Adds a distinct profile or repairs an identical record's missing key.
    /// Existing keys and active selection are never replaced or inferred.
    @discardableResult
    public func restoreRecovery(encryptedBytes: Data, recoveryCode: String) throws -> LeonardoIDLocalProfile {
        let recovered = try LeonardoIDRecoveryCodec.open(encryptedBytes, recoveryCode: recoveryCode)
        return try ProcessFileLock.transaction(for: metadataURL) {
            var state = try load()
            let snapshot = try validated(state)
            guard !snapshot.profiles.contains(where: { profile in
                profile.historicalCards.contains(where: { $0.keyFingerprint == recovered.card.keyFingerprint })
            }) else { throw LeonardoIDRecoveryError.conflict }
            let reference = Self.keyPrefix + recovered.card.keyFingerprint
            if let existing = state.profiles.first(where: { $0.keyReference == reference }) {
                guard existing.kind == recovered.kind, existing.publicCard == recovered.card.wireBytes else {
                    throw LeonardoIDRecoveryError.conflict
                }
            } else {
                state.profiles.append(Record(kind: recovered.kind, publicCard: recovered.card.wireBytes,
                                             keyReference: reference, originalCard: recovered.card.wireBytes, transitions: []))
            }
            guard try keys.privateKey(reference: reference) == nil else { throw LeonardoIDRecoveryError.conflict }
            try insertKeyAndSave(recovered.privateKey, reference: reference, state: state)
            guard let record = state.profiles.first(where: { $0.keyReference == reference }) else {
                throw StoreError.invalidMetadata
            }
            return try profile(from: record)
        }
    }

    /// Explicit planned rotation retains public evidence and protected historical
    /// keys without using them again. A rotated active profile becomes unselected.
    @discardableResult
    public func rotateProfile(profileID: String) throws -> LeonardoIDLocalProfile {
        try ProcessFileLock.transaction(for: metadataURL) {
            var state = try load()
            let snapshot = try validated(state)
            guard let current = snapshot.profiles.first(where: { $0.id == profileID }),
                  let index = state.profiles.firstIndex(where: { $0.keyReference == Self.keyPrefix + profileID }) else {
                throw StoreError.unknownProfile
            }
            guard current.rotationHistory.transitions.count < LeonardoIDKeyRotationChain.maximumTransitions else {
                throw LeonardoIDKeyTransition.ValidationError.excessiveChain
            }
            guard let oldBytes = try keys.privateKey(reference: Self.keyPrefix + profileID) else { throw StoreError.missingKey }
            guard let oldKey = try? Curve25519.Signing.PrivateKey(rawRepresentation: oldBytes),
                  oldKey.publicKey.rawRepresentation == current.card.publicKey else { throw StoreError.mismatchedKey }
            let newKey = Curve25519.Signing.PrivateKey()
            let card = try LeonardoIDPublicCard.sign(displayName: current.card.displayName,
                                                     contactEmail: current.card.contactEmail, using: newKey)
            let transition = try LeonardoIDKeyTransition.sign(oldCard: current.card, newCard: card,
                                                              oldPrivateKey: oldKey, newPrivateKey: newKey)
            let previous = state.profiles[index]
            let record = Record(kind: previous.kind, publicCard: card.wireBytes,
                                keyReference: Self.keyPrefix + card.keyFingerprint, originalCard: previous.originalCard,
                                transitions: previous.transitions + [transition.wireBytes])
            state.profiles[index] = record
            if state.activeProfileID == profileID { state.activeProfileID = nil }
            try insertKeyAndSave(newKey.rawRepresentation, reference: record.keyReference, state: state)
            return try profile(from: record)
        }
    }

    private struct State: Codable {
        var version = 1
        var profiles: [Record] = []
        var activeProfileID: String?
    }

    private struct Record: Codable {
        let kind: LeonardoIDProfileKind
        let publicCard: Data
        let keyReference: String
        let originalCard: Data
        let transitions: [Data]
    }

    private func insertKeyAndSave(_ privateKey: Data, reference: String, state: State) throws {
        _ = try validated(state)
        try keys.insertPrivateKey(privateKey, reference: reference)
        do { try save(state) }
        catch {
            do { try keys.removePrivateKey(reference: reference) }
            catch { throw StoreError.persistenceFailedKeyRetained(reference: reference) }
            throw error
        }
    }

    private func validated(_ state: State) throws -> LeonardoIDProfileSnapshot {
        guard state.version == 1 else { throw StoreError.unsupportedVersion }
        var profiles: [LeonardoIDLocalProfile] = []
        var allKeys: Set<Data> = []
        for record in state.profiles {
            let profile = try profile(from: record)
            for card in profile.orderedCards {
                guard allKeys.insert(card.publicKey).inserted else { throw StoreError.invalidMetadata }
            }
            profiles.append(profile)
        }
        guard state.activeProfileID == nil || profiles.contains(where: { $0.id == state.activeProfileID }) else {
            throw StoreError.invalidMetadata
        }
        return LeonardoIDProfileSnapshot(profiles: profiles, activeProfileID: state.activeProfileID)
    }

    private func profile(from record: Record) throws -> LeonardoIDLocalProfile {
        let card = try LeonardoIDPublicCard.verify(record.publicCard)
        let original = try LeonardoIDPublicCard.verify(record.originalCard)
        let history = try LeonardoIDKeyRotationChain.verify(record.transitions, pinnedOriginalCard: original)
        guard history.currentCard.wireBytes == card.wireBytes,
              record.keyReference == Self.keyPrefix + card.keyFingerprint else { throw StoreError.invalidMetadata }
        return LeonardoIDLocalProfile(kind: record.kind, card: card,
                                      keyAvailability: availability(reference: record.keyReference, card: card), rotationHistory: history)
    }

    private func availability(reference: String, card: LeonardoIDPublicCard) -> LeonardoIDLocalProfile.KeyAvailability {
        do {
            guard let raw = try keys.privateKey(reference: reference) else { return .missing }
            guard let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw),
                  key.publicKey.rawRepresentation == card.publicKey else { return .mismatched }
            return .available
        } catch { return .unavailable }
    }

    private func load() throws -> State {
        guard FileManager.default.fileExists(atPath: metadataURL.path) else { return State() }
        let values = try metadataURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw StoreError.invalidMetadata }
        let handle = try FileHandle(forReadingFrom: metadataURL)
        defer { try? handle.close() }
        let bytes = try handle.read(upToCount: Self.maximumMetadataBytes + 1) ?? Data()
        guard bytes.count <= Self.maximumMetadataBytes else { throw StoreError.oversizedMetadata }
        return try JSONDecoder().decode(State.self, from: bytes)
    }

    private func save(_ state: State) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(state)
        guard bytes.count <= Self.maximumMetadataBytes else { throw StoreError.oversizedMetadata }
        try FileManager.default.createDirectory(
            at: metadataURL.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let temporary = metadataURL.deletingLastPathComponent()
            .appendingPathComponent(".leonardo-id-\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try bytes.write(to: temporary, options: [.withoutOverwriting])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
        guard rename(temporary.path, metadataURL.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}
