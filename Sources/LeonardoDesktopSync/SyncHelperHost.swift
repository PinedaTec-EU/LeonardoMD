#if os(macOS)
import Foundation
import OSLog
import LeonardoCore
import LeonardoSync
import LeonardoSyncTransport

/// The helper exclusively owns the source transport, identity and consent store.
/// Configuration comes from the app's canonical file, never an arbitrary IPC path.
public protocol SyncHelperPreferencesAccess: Sendable {
    func loadGlobalPreferences(at fileURL: URL) async throws -> GlobalPreferences
}

extension ConfigurationStore: SyncHelperPreferencesAccess {}

public actor SyncHelperHost {
    private let buildIdentity: SyncHelperBuildIdentity?
    private let preferencesURL: URL
    private let configurations: any SyncHelperPreferencesAccess
    private let runtime: DesktopDirectRuntime
    private let applications: SyncHelperApplicationLease
    private var sharing: RunningDirectService?
    private var failure: String?
    private var configuring = false
    private var configurationWaiters: [CheckedContinuation<Void, Never>] = []
    private var lastSettings: MobileSyncPreferences?
    private var lastHost: String?
    private let logger = Logger(subsystem: "eu.pinedatec.LeonardoMD", category: "sync-helper")

    public init(preferencesURL: URL = SyncHelperContract.preferencesURL,
                configurations: any SyncHelperPreferencesAccess = ConfigurationStore(), runtime: DesktopDirectRuntime? = nil,
                buildIdentity: SyncHelperBuildIdentity? = nil) {
        self.buildIdentity = buildIdentity
        self.preferencesURL = preferencesURL; self.configurations = configurations
        applications = SyncHelperApplicationLease(root: preferencesURL.deletingLastPathComponent().appendingPathComponent("MobileSync/LocalApplications"))
        self.runtime = runtime ?? DesktopDirectRuntime(
            root: preferencesURL.deletingLastPathComponent().appendingPathComponent("MobileSync"),
            credentials: SecureCredentialStore(service: "eu.pinedatec.LeonardoMD.sync.tls"), now: { Date() })
    }

    public func reload() async throws {
        await acquireConfiguration()
        defer { releaseConfiguration() }
        try Task.checkCancellation()
        do {
            let settings = try await configurations.loadGlobalPreferences(at: preferencesURL).mobileSync
            // Reconcile failed/unavailable interfaces on subsequent ticks, including wake.
            let selectedHost = settings.host ?? LocalNetworkInterfaces.addresses(allowPrivateOverlay: settings.privateOverlayEnabled).first
            let sourceHealthy = await runtime.isServing
            if settings == lastSettings, selectedHost == lastHost,
               !settings.helperEnabled || !settings.enabled || sourceHealthy { return }
            try await stopRuntime(); sharing = nil
            lastSettings = nil
            if settings.helperEnabled && settings.enabled {
                let host = selectedHost
                guard let host else { throw TransportError.invalidEndpoint }
                let projects = try settings.projects.map { project in
                    let selection = try CorpusSelection(folders: project.folders, documents: project.documents,
                                                  excludedFolders: project.excludedFolders,
                                                  readOnlyFolders: project.readOnlyFolders)
                    let descriptor = SharedProjectDescriptor(id: project.id, name: project.name,
                        scope: try CorpusScope(folder: ""), selection: selection)
                    let reader = ProjectCorpusReader()
                    return SharedProjectSource(descriptor: descriptor, rootURL: project.rootURL,
                        snapshot: { try await reader.snapshot(root: project.rootURL, selection: selection) },
                        snapshotExcludingExtensions: { excluded in
                            try await reader.snapshot(root: project.rootURL, selection: selection,
                                excludingExtensions: excluded)
                        })
                }
                sharing = try await runtime.start(host: host, port: settings.port, projects: projects,
                    allowPrivateOverlay: settings.privateOverlayEnabled)
            }
            lastSettings = settings; lastHost = selectedHost; failure = nil
            logger.info("sync_configuration_applied sharing=\(settings.enabled, privacy: .public)")
        } catch {
            sharing = nil; lastSettings = nil; failure = error.localizedDescription
            try? await stopRuntime()
            logger.error("sync_configuration_failed")
            throw error
        }
    }

    // Every caller re-reads consent after acquiring the barrier. Sharing an old
    // reload result could let a queued command miss a newly persisted denial.
    // Queue cancellation is cooperative: it is observed after the current owner
    // releases the barrier. A suspended predecessor also keeps cancelled waiters
    // suspended; they skip settings reads and release their turn once resumed.
    private func acquireConfiguration() async {
        if configuring {
            await withCheckedContinuation { configurationWaiters.append($0) }
        } else { configuring = true }
    }

    private func releaseConfiguration() {
        if configurationWaiters.isEmpty { configuring = false }
        else { configurationWaiters.removeFirst().resume() }
    }

    public func perform(_ command: SyncHelperCommand) async throws -> Data {
        switch command {
        case .transferProgress: break
        default: try await reload()
        }
        switch command {
        case .status, .reload:
            return try encode(SyncHelperStatus(enabled: lastSettings?.helperEnabled == true, sharing: sharing,
                error: failure, buildIdentity: buildIdentity, supportsTransferProgress: true))
        case .transferProgress:
            return try await encode(SyncTransfers.shared.current)
        case .stopSharing:
            try await runtime.stop(); sharing = nil; lastSettings = nil
            return try encode(true)
        case .consent: return try await encode(runtime.consentState())
        case .invitation: return try await encode(runtime.createInvitation())
        case .incoming: return try await encode(runtime.incomingProposals())
        case .approve(let id, let code, let projects):
            try await runtime.approve(requestID: id, code: code, projectIDs: projects)
        case .reject(let id): try await runtime.reject(requestID: id)
        case .revoke(let id): try await runtime.revoke(deviceID: id)
        case .createRubricRequest(let deviceID, let requestID, let requesterName, let labelHint):
            return try await encode(runtime.createRubricRequest(deviceID: deviceID, requestID: requestID,
                                                               requesterName: requesterName, labelHint: labelHint))
        case .cancelRubricRequest(let requestID):
            return try await encode(runtime.cancelRubricRequest(requestID: requestID))
        case .rubricStatus(let requestID):
            return try await encode(runtime.rubricStatus(requestID: requestID))
        case .review(let id, let upload):
            let review = try await runtime.reviewIncomingProposal(deviceID: id, upload: upload)
            return try encode(SyncHelperReview(proposal: review.proposal, source: review.source, view: review.view))
        case .apply(let value):
            let view = value.view ?? DesktopPeerUploadView(grantSelection: value.proposal.selection,
                selection: value.proposal.selection, supportsLeonardoFormats: false)
            let review = try DesktopPeerProposalReview(proposal: value.proposal, source: value.reviewedSource, view: view)
            return try await applications.apply(value.id) {
                try await encode(runtime.applyIncomingProposal(deviceID: value.deviceID, upload: value.upload,
                    review: review, decisions: value.decisions, projectRoot: value.projectRoot,
                    currentSource: value.currentSource, currentDisk: value.currentDisk))
            }
        }
        return try encode(true)
    }

    /// Let an already approved filesystem transaction finish before stopping
    /// transport. The app unregisters only after this barrier acknowledges denial.
    private func stopRuntime() async throws {
        while true {
            do { try await runtime.stop(); return }
            catch DesktopRuntimeError.busy { try await Task.sleep(for: .milliseconds(20)) }
        }
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data { try JSONEncoder().encode(value) }
}
#endif
