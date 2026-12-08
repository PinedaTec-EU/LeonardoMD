import Foundation

public struct SharedProjectDescriptor: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let name: String
    public let scope: CorpusScope
    public let selection: CorpusSelection?
    public init(id: UUID, name: String, scope: CorpusScope, selection: CorpusSelection? = nil) {
        self.id = id; self.name = name; self.scope = scope; self.selection = selection
    }

    /// Project labels may change without changing the host's authorization.
    public func representsSameGrant(as other: SharedProjectDescriptor) -> Bool {
        id == other.id && scope == other.scope && selection == other.selection
    }
}

/// Request-scoped read capability. It is carried in an HTTP header rather
/// than the persisted pairing enum so an older peer can ignore the extension.
public enum DirectReadCapability: String, Sendable {
    case readOnlyLeonardoFormatsV1 = "mdlf-mdlr-readonly-v1"
    public static let packageHeaderName = "x-leonardo-package-capability"
    public static let readOnlyPackagesV1 = "mdlz-readonly-v1"
    public static let packageExtension = "mdlz"
    public static let headerName = "x-leonardo-read-capability"
    public static let legacyExcludedExtensions: Set<String> = ["mdlf", "mdlr", packageExtension]

    static func excludedExtensions(supportsLeonardoFormats: Bool, supportsPackages: Bool) -> Set<String> {
        var excluded = supportsLeonardoFormats ? [packageExtension] : legacyExcludedExtensions
        if supportsPackages { excluded.remove(packageExtension) }
        return excluded
    }

    public static func excludesLegacyFormat(_ path: String) -> Bool {
        legacyExcludedExtensions.contains((path as NSString).pathExtension.lowercased())
    }
}

public struct SharedProjectSource: Sendable {
    public let descriptor: SharedProjectDescriptor
    public let rootURL: URL?
    public let snapshot: @Sendable () async throws -> CorpusSnapshot
    public let snapshotExcludingExtensions: (@Sendable (Set<String>) async throws -> CorpusSnapshot)?
    public init(descriptor: SharedProjectDescriptor, rootURL: URL? = nil,
                snapshot: @escaping @Sendable () async throws -> CorpusSnapshot,
                snapshotExcludingExtensions: (@Sendable (Set<String>) async throws -> CorpusSnapshot)? = nil) {
        self.descriptor = descriptor
        self.rootURL = rootURL?.standardizedFileURL.resolvingSymlinksInPath()
        self.snapshot = snapshot
        self.snapshotExcludingExtensions = snapshotExcludingExtensions
    }
}

public struct PairingChallenge: Codable, Sendable {
    public let id: UUID
    public let comparisonCode: String
    public let expiresAt: Date
    public init(id: UUID, comparisonCode: String, expiresAt: Date) {
        self.id = id; self.comparisonCode = comparisonCode; self.expiresAt = expiresAt
    }
}

public struct DirectDeviceStatus: Codable, Sendable {
    public let access: DeviceAccess
    public let projects: [SharedProjectDescriptor]
    public let capabilities: Set<DirectCapability>
    public init(access: DeviceAccess, projects: [SharedProjectDescriptor],
                capabilities: Set<DirectCapability> = []) {
        self.access = access; self.projects = projects; self.capabilities = capabilities
    }
    private enum CodingKeys: String, CodingKey { case access, projects, capabilities }
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        access = try container.decode(DeviceAccess.self, forKey: .access)
        projects = try container.decode([SharedProjectDescriptor].self, forKey: .projects)
        capabilities = try container.decodeIfPresent(Set<DirectCapability>.self, forKey: .capabilities) ?? []
    }
}

/// Authenticated confirmation for a client capability refresh. This stays
/// separate from `DirectDeviceStatus.capabilities`, which describes the Mac
/// service and is already consumed by older V1 readers.
public struct DirectCapabilityRefreshReceipt: Codable, Sendable {
    public let acceptedCapabilities: Set<DirectCapability>?

    public init(acceptedCapabilities: Set<DirectCapability>? = nil) {
        self.acceptedCapabilities = acceptedCapabilities
    }
}

/// Optional, forward-compatible capability update. Older clients can ignore
/// this endpoint and continue reading; unknown future fields decode safely.
public struct DirectCapabilityUpdate: Codable, Sendable {
    public let rubricExchangeV1: Bool?

    public init(rubricExchangeV1: Bool? = nil) {
        self.rubricExchangeV1 = rubricExchangeV1
    }
}

public enum DirectAuthorityError: Error, Sendable { case busy }

/// Single owner for consent state; a persisted mutation becomes visible atomically.
public actor DirectSyncAuthority {
    var registry: PairingRegistry
    let projects: [UUID: SharedProjectSource]
    private let fingerprint: Data
    private let persist: @Sendable (PairingRegistry) async throws -> Void
    var changing = false
    var sourceEpoch = UUID()
    let uploads: (any DesktopPeerUploadStore)?
    let receipts: (any DesktopPeerReceiptStore)?
    private let rubrics: (any RubricExchangeStore)?
    private let formCompletion: (any RemoteFormCompletionHosting)?
    public let sourceDeviceID: UUID

    public init(registry: PairingRegistry, projects: [SharedProjectSource], serverFingerprint: Data,
                persist: @escaping @Sendable (PairingRegistry) async throws -> Void,
                uploads: (any DesktopPeerUploadStore)? = nil,
                receipts: (any DesktopPeerReceiptStore)? = nil,
                rubrics: (any RubricExchangeStore)? = nil,
                formCompletion: (any RemoteFormCompletionHosting)? = nil) throws {
        guard serverFingerprint.count == 32, Set(projects.map { $0.descriptor.id }).count == projects.count else {
            throw PairingError.invalidProject
        }
        self.registry = registry
        self.projects = Dictionary(uniqueKeysWithValues: projects.map { ($0.descriptor.id, $0) })
        self.fingerprint = serverFingerprint
        self.persist = persist
        self.uploads = uploads
        self.receipts = receipts
        self.rubrics = rubrics
        self.formCompletion = formCompletion
        self.sourceDeviceID = Self.sourceID(for: serverFingerprint)
    }

    public func consentState() -> PairingRegistry { registry }

    public func setEnabled(_ enabled: Bool) async throws {
        try await mutate { $0.setEnabled(enabled) }
    }

    public func createInvitation(now: Date) async throws -> PairingInvitation {
        try await mutate { try $0.createInvitation(now: now) }
    }

    public func beginPairing(deviceName: String, credential: String, invitation: PairingInvitation?, now: Date,
                             kind: PairingClientKind = .readOnly,
                             capabilities: Set<DirectCapability> = []) async throws -> PairingChallenge {
        let request = try await mutate {
            try $0.requestPairing(deviceName: deviceName, credential: credential, invitation: invitation,
                                  serverFingerprint: fingerprint, now: now, kind: kind, capabilities: capabilities)
        }
        return PairingChallenge(id: request.id, comparisonCode: request.comparisonCode, expiresAt: request.expiresAt)
    }

    public func approve(requestID: UUID, code: String, projectIDs: Set<UUID>, now: Date) async throws {
        guard projectIDs.allSatisfy({ projects[$0] != nil }) else { throw PairingError.invalidProject }
        _ = try await mutate { try $0.approve(requestID: requestID, comparisonCode: code, projects: projectIDs, now: now) }
    }

    public func reconciliationDescriptor(deviceID: UUID, credential: String, projectID: UUID) throws -> SharedProjectDescriptor {
        guard !changing else { throw DirectAuthorityError.busy }
        try registry.authorizeReconciliation(deviceID: deviceID, credential: credential, projectID: projectID)
        guard let source = projects[projectID] else { throw PairingError.invalidProject }
        return source.descriptor
    }

    public func reject(requestID: UUID) async throws { try await mutate { $0.reject(requestID: requestID) } }

    public func revoke(deviceID: UUID) async throws { try await mutate { try $0.revoke(deviceID: deviceID) } }

    public func status(deviceID: UUID, credential: String, now: Date,
                       supportsLeonardoFormats: Bool = false, supportsPackages: Bool = false) throws -> DirectDeviceStatus {
        guard !changing else { throw DirectAuthorityError.busy }
        let access = try registry.pairingStatus(requestID: deviceID, credential: credential, now: now)
        let granted = access == .authorized ? registry.devices.first(where: { $0.id == deviceID })?.projects ?? [] : []
        let excluded = DirectReadCapability.excludedExtensions(
            supportsLeonardoFormats: supportsLeonardoFormats, supportsPackages: supportsPackages)
        let descriptors = granted.compactMap { projects[$0]?.descriptor }.compactMap {
            Self.legacyCompatibleDescriptor($0, excluding: excluded)
        }
        return DirectDeviceStatus(access: access,
            projects: descriptors.sorted { $0.name < $1.name },
            capabilities: rubrics == nil ? [] : [.rubricExchangeV1])
    }

    /// Authenticated feature refresh for an already-linked read-only client.
    /// The update is persisted atomically and cannot alter its identity or
    /// document grants. A nil field is a compatibility no-op.
    public func updateCapabilities(deviceID: UUID, credential: String,
                                   update: DirectCapabilityUpdate, now: Date) async throws -> DirectCapabilityRefreshReceipt {
        guard update.rubricExchangeV1 != nil else {
            _ = try status(deviceID: deviceID, credential: credential, now: now)
            return DirectCapabilityRefreshReceipt()
        }
        let device = try await mutate { registry in
            let capabilities: Set<DirectCapability> = update.rubricExchangeV1 == true ? [.rubricExchangeV1] : []
            let device = try registry.updateCapabilities(deviceID: deviceID, credential: credential,
                                                          capabilities: capabilities)
            // Authenticate against the transaction copy first. An unavailable
            // handler must never commit a newly accepted feature advertisement.
            guard !capabilities.contains(.rubricExchangeV1) || rubrics != nil else {
                throw RubricExchangeError.unsupported
            }
            return device
        }
        _ = try status(deviceID: deviceID, credential: credential, now: now)
        return DirectCapabilityRefreshReceipt(acceptedCapabilities: device.capabilities)
    }

    /// Creates a single-device request owned by this Mac. The target must be an
    /// authorized read-only client; no group-wide library access is implied.
    public func createRubricRequest(targetDeviceID: UUID, requesterName: String,
                                    labelHint: String? = nil, requestID: UUID = UUID(), now: Date) async throws -> RubricRequest {
        return try await withRubricExchange { rubrics in
            guard let device = registry.devices.first(where: { $0.id == targetDeviceID }),
                  !device.revoked, device.kind == .readOnly else { throw PairingError.invalidCredential }
            guard device.capabilities.contains(.rubricExchangeV1) else { throw RubricExchangeError.unsupported }
            // The Mac persists the request ID before crossing XPC. If the
            // create reply is lost, retrying with that ID must recover the
            // original durable request instead of creating a second prompt.
            let cleanName = requesterName.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanHint = labelHint?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let existing = try await rubrics.request(id: requestID, now: now) {
                guard existing.targetDeviceID == targetDeviceID,
                      existing.requesterID == sourceDeviceID,
                      existing.requesterName == cleanName,
                      existing.labelHint == cleanHint,
                      existing.capability == .rubricExchangeV1 else {
                    throw RubricExchangeError.conflict
                }
                return existing
            }
            let request = try RubricRequest(id: requestID, targetDeviceID: targetDeviceID, requesterID: sourceDeviceID,
                                            requesterName: requesterName, labelHint: labelHint,
                                            createdAt: now)
            try await rubrics.create(request)
            return request
        }
    }

    public func cancelRubricRequest(requestID: UUID, now: Date) async throws -> RubricRequest {
        try await withRubricExchange { rubrics in
            try await rubrics.cancel(requestID: requestID, requesterID: sourceDeviceID, now: now)
        }
    }

    /// Returns the exact response for a request created by this Mac. Responses
    /// remain durable until the exchange store's retention policy removes them.
    public func rubricResponse(requestID: UUID, now: Date) async throws -> RubricResponse? {
        try await withRubricExchange { rubrics in
            try await rubrics.response(requestID: requestID, requesterID: sourceDeviceID, now: now)
        }
    }

    /// Reads the durable request and response together so the owner can
    /// recover after a lost XPC reply without creating a second request.
    public func rubricStatus(requestID: UUID, now: Date) async throws -> RubricExchangeStatus {
        try await withRubricExchange { rubrics in
            guard let request = try await rubrics.request(id: requestID, now: now) else {
                throw RubricExchangeError.notFound
            }
            let response = try await rubrics.response(requestID: requestID, requesterID: sourceDeviceID, now: now)
            return RubricExchangeStatus(request: request, response: response)
        }
    }

    public func rubricRequests(deviceID: UUID, credential: String, now: Date) async throws -> [RubricRequest] {
        try await withRubricExchange { rubrics in
            try checkRubricReadOnlyAccess(deviceID: deviceID, credential: credential)
            return try await rubrics.requests(for: deviceID, now: now)
        }
    }

    public func acceptRubricRequest(deviceID: UUID, credential: String,
                                    requestID: UUID, now: Date) async throws -> RubricRequest {
        try await withRubricExchange { rubrics in
            try checkRubricReadOnlyAccess(deviceID: deviceID, credential: credential)
            return try await rubrics.transition(requestID: requestID, targetDeviceID: deviceID, to: .accepted, now: now)
        }
    }

    public func rejectRubricRequest(deviceID: UUID, credential: String,
                                    requestID: UUID, now: Date) async throws -> RubricRequest {
        try await withRubricExchange { rubrics in
            try checkRubricReadOnlyAccess(deviceID: deviceID, credential: credential)
            return try await rubrics.transition(requestID: requestID, targetDeviceID: deviceID, to: .rejected, now: now)
        }
    }

    public func submitRubricResponse(deviceID: UUID, credential: String,
                                     response: RubricResponse, now: Date) async throws -> RubricResponse {
        try await withRubricExchange { rubrics in
            try checkRubricReadOnlyAccess(deviceID: deviceID, credential: credential)
            guard response.targetDeviceID == deviceID, response.requesterID == sourceDeviceID else {
                throw RubricExchangeError.invalidPayload
            }
            return try await rubrics.submit(response, now: now)
        }
    }

    /// Snapshot diagnostics require the same authorization as content, including read-only recipients.
    public func snapshotDescriptor(deviceID: UUID, credential: String, projectID: UUID) throws -> SharedProjectDescriptor {
        try checkAccess(deviceID: deviceID, credential: credential, projectID: projectID)
        guard let project = projects[projectID] else { throw PairingError.invalidProject }
        return project.descriptor
    }

    public func snapshot(deviceID: UUID, credential: String, projectID: UUID,
                        supportsLeonardoFormats: Bool = false) async throws -> CorpusSnapshot {
        try checkAccess(deviceID: deviceID, credential: credential, projectID: projectID)
        guard let project = projects[projectID] else { throw PairingError.invalidProject }
        let epoch = sourceEpoch
        let snapshot: CorpusSnapshot
        let excluded = DirectReadCapability.excludedExtensions(
            supportsLeonardoFormats: supportsLeonardoFormats, supportsPackages: false)
        if let filteredSnapshot = project.snapshotExcludingExtensions {
            snapshot = try await filteredSnapshot(excluded)
        } else {
            snapshot = try await project.snapshot()
        }
        // Revocation/disable can happen while disk reads or main-actor buffer collection suspend.
        try checkAccess(deviceID: deviceID, credential: credential, projectID: projectID)
        guard sourceEpoch == epoch else { throw DirectAuthorityError.busy }
        try snapshot.validate(scope: project.descriptor.scope, limits: CorpusLimits())
        try project.descriptor.selection?.validate(snapshot)
        let compatibleFiles = snapshot.files.filter {
            !excluded.contains(($0.path as NSString).pathExtension.lowercased())
        }
        guard compatibleFiles.count != snapshot.files.count else { return snapshot }
        let compatible = CorpusSnapshot(revision: CorpusRevision.make(files: compatibleFiles), files: compatibleFiles)
        try compatible.validate(scope: project.descriptor.scope, limits: CorpusLimits())
        try project.descriptor.selection?.validate(compatible)
        return compatible
    }

    public func catalogue(deviceID: UUID, credential: String, projectID: UUID,
                          supportsLeonardoFormats: Bool = false, supportsPackages: Bool = false) async throws -> RemoteProjectCatalogue {
        try checkAccess(deviceID: deviceID, credential: credential, projectID: projectID)
        guard let source = projects[projectID] else { throw PairingError.invalidProject }
        let epoch = sourceEpoch
        let excluded = DirectReadCapability.excludedExtensions(
            supportsLeonardoFormats: supportsLeonardoFormats, supportsPackages: supportsPackages)
        let catalogue: RemoteProjectCatalogue
        if let root = source.rootURL {
            let selection = try source.descriptor.selection ?? CorpusSelection(folders: [source.descriptor.scope.folder], documents: [])
            catalogue = try await ProjectCorpusReader().catalogue(root: root, selection: selection,
                excludingExtensions: excluded)
        } else {
            catalogue = try await RemoteProjectCatalogue(snapshot: source.snapshot())
        }
        try checkAccess(deviceID: deviceID, credential: credential, projectID: projectID)
        guard epoch == sourceEpoch else { throw DirectAuthorityError.busy }
        let compatible = RemoteProjectCatalogue(
            files: catalogue.files.filter { !excluded.contains(($0.path as NSString).pathExtension.lowercased()) },
            directories: catalogue.directories)
        try compatible.validate(descriptor: source.descriptor)
        return compatible
    }

    public func file(deviceID: UUID, credential: String, projectID: UUID,
                     request: RemoteFileRequest,
                     supportsLeonardoFormats: Bool = false, supportsPackages: Bool = false) async throws -> CorpusFile {
        try checkAccess(deviceID: deviceID, credential: credential, projectID: projectID)
        let excluded = DirectReadCapability.excludedExtensions(
            supportsLeonardoFormats: supportsLeonardoFormats, supportsPackages: supportsPackages)
        guard !excluded.contains((request.path as NSString).pathExtension.lowercased()) else { throw SyncError.excludedFile }
        guard let source = projects[projectID] else { throw PairingError.invalidProject }
        try source.descriptor.scope.validate(request.path)
        try source.descriptor.selection?.validate(request.path)
        let epoch = sourceEpoch
        let snapshot: CorpusSnapshot
        if let root = source.rootURL {
            snapshot = try await ProjectCorpusReader().snapshot(root: root,
                selection: CorpusSelection(folders: [], documents: [request.path]), excludingExtensions: excluded)
        } else { snapshot = try await source.snapshot() }
        try checkAccess(deviceID: deviceID, credential: credential, projectID: projectID)
        guard epoch == sourceEpoch else { throw DirectAuthorityError.busy }
        guard let file = snapshot.files.first(where: { $0.path == request.path }),
              RemoteFileEntry(file: file).revision == request.revision else { throw SyncError.publicationPending }
        return file
    }

    public func completeForm(deviceID: UUID, credential: String, projectID: UUID,
                             command: RemoteFormCompletionCommand) throws -> RemoteFormCompletionReceipt {
        // Form completion is an iOS/read-only capability. Desktop peers may
        // access other granted project routes, but they must not reserve or
        // submit a shared form through this endpoint.
        try checkReadOnlyAccess(deviceID: deviceID, credential: credential)
        try checkAccess(deviceID: deviceID, credential: credential, projectID: projectID)
        guard let formCompletion else { throw RemoteFormCompletionError.unsupported }
        guard let source = projects[projectID], source.rootURL != nil else { throw PairingError.invalidProject }
        try source.descriptor.scope.validate(command.path)
        if command.action == .acquire || command.action == .finish {
            try source.descriptor.selection?.validateWrite(command.path)
        } else {
            try source.descriptor.selection?.validate(command.path)
        }
        guard Self.isLeonardoFormatPath(command.path), !command.revision.isEmpty,
              command.revision.utf8.count <= 128,
              (command.action == .finish) == (command.values != nil) else {
            throw RemoteFormCompletionError.invalidCommand
        }
        return try formCompletion.handle(command, deviceID: deviceID, source: source)
    }

    private func checkAccess(deviceID: UUID, credential: String, projectID: UUID) throws {
        guard !changing else { throw DirectAuthorityError.busy }
        guard try registry.access(deviceID: deviceID, credential: credential, projectID: projectID) == .authorized else {
            throw SyncError.revoked
        }
    }

    private static func isLeonardoFormatPath(_ path: String) -> Bool {
        ["mdlf", "mdlr"].contains((path as NSString).pathExtension.lowercased())
    }

    static func legacyCompatibleDescriptor(
        _ descriptor: SharedProjectDescriptor, excluding extensions: Set<String> = DirectReadCapability.legacyExcludedExtensions
    ) -> SharedProjectDescriptor? {
        guard let selection = descriptor.selection else { return descriptor }
        let documents = selection.documents.filter { !extensions.contains(($0 as NSString).pathExtension.lowercased()) }
        guard documents.count != selection.documents.count else {
            return SharedProjectDescriptor(id: descriptor.id, name: descriptor.name,
                scope: descriptor.scope, selection: selection)
        }
        guard !selection.folders.isEmpty || !documents.isEmpty,
              let compatibleSelection = try? CorpusSelection(folders: selection.folders, documents: documents,
                excludedFolders: selection.excludedFolders, readOnlyFolders: selection.readOnlyFolders) else {
            return nil
        }
        return SharedProjectDescriptor(id: descriptor.id, name: descriptor.name,
            scope: descriptor.scope, selection: compatibleSelection)
    }

    private func checkReadOnlyAccess(deviceID: UUID, credential: String) throws {
        let access = try registry.access(deviceID: deviceID, credential: credential)
        guard access == .authorized else { throw SyncError.revoked }
        guard registry.devices.first(where: { $0.id == deviceID })?.kind == .readOnly else { throw SyncError.readOnly }
    }

    private func checkRubricReadOnlyAccess(deviceID: UUID, credential: String) throws {
        try checkReadOnlyAccess(deviceID: deviceID, credential: credential)
        guard registry.devices.first(where: { $0.id == deviceID })?.capabilities.contains(.rubricExchangeV1) == true else {
            throw RubricExchangeError.unsupported
        }
    }

    /// Rubric exchange operations cross an actor boundary into durable storage.
    /// Hold the same authority gate used by consent mutations for the complete
    /// operation so a revoke/disable cannot interleave after authentication but
    /// before the store commits an accept or response.
    private func withRubricExchange<Result: Sendable>(
        _ operation: (any RubricExchangeStore) async throws -> Result
    ) async throws -> Result {
        guard !changing, let rubrics else { throw RubricExchangeError.unsupported }
        changing = true
        defer { changing = false }
        return try await operation(rubrics)
    }

    public static func requesterID(for fingerprint: Data) -> UUID {
        let bytes = Array(fingerprint.prefix(16)) + Array(repeating: 0, count: max(0, 16 - fingerprint.count))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private static func sourceID(for fingerprint: Data) -> UUID { requesterID(for: fingerprint) }

    private func mutate<Result: Sendable>(_ operation: (inout PairingRegistry) throws -> Result) async throws -> Result {
        guard !changing else { throw DirectAuthorityError.busy }
        changing = true
        defer { changing = false }
        var updated = registry
        let result = try operation(&updated)
        try await persist(updated)
        registry = updated
        return result
    }
}
