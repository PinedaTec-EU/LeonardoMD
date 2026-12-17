import Foundation
import Observation
import OSLog
import ServiceManagement
import LeonardoCore
import LeonardoSync
import LeonardoDesktopSync

@MainActor @Observable
final class SyncHelperController {
    enum State { case notInstalled, disabled, approvalRequired, starting, running, failed }
    private(set) var diagnostics = SyncHelperDiagnostics()
    private(set) var state = State.disabled
    private(set) var enabled = false
    private(set) var busy = false
    private(set) var checking = false
    private var activeRefreshes = 0
    private var activePeerPreflights = 0
    private var activeStopOperations = 0
    private var pendingStopWaiters: [CheckedContinuation<Void, Never>] = []
    private var enabledPreferenceWriteInProgress = false
    private var enabledPreferenceWriteWaiters: [CheckedContinuation<Void, Never>] = []
    private var stateBeforeRefresh = State.disabled
    private var errorBeforeRefresh: String?
    private var sharingBeforeRefresh: RunningDirectService?
    private(set) var hasPresentedStatus = false
    private(set) var upgrading = false
    private(set) var sharing: RunningDirectService?
    private(set) var supportsRubricExchange = false
    private(set) var supportsTransferProgress = false
    var error: String?
    let installation: SyncHelperInstallation
    private let service: any SyncHelperRegistration
    private let client: any SyncHelperControlAccess
    private let configurations: ConfigurationStore
    private let persistEnabledPreference: @Sendable (Bool, URL) async throws -> Void
    private let hasExecutable: @Sendable () -> Bool
    private let verifyPackage: @Sendable () throws -> Void
    private let logger = Logger(subsystem: "eu.pinedatec.LeonardoMD", category: "sync-helper-control")
    private var revision = 0
    private var lifecycleRevision = 0
    private var presentationRevision = 0
    private var lastSuccessfulRefreshRevision = 0
    private var lastFailureRevision = 0
    private var lastAuthorizedHealthRevision = 0
    private let expectedBuildIdentity: SyncHelperBuildIdentity?
    private static let upgradeRetryInterval: TimeInterval = 30
    static let errorRecoveryInterval: TimeInterval = 30
    private let startup: SyncHelperStartupPolicy
    private let now: @MainActor () -> Date
    private var nextUpgradeAttempt = Date.distantPast
    private let preferencesURL: URL
    private let loadPeerPreferences: @Sendable () async throws -> MobileSyncPreferences
    init(preferencesURL: URL = AppSession.preferencesURL,
         configurations: ConfigurationStore = .shared,
         service: any SyncHelperRegistration = SystemSyncHelperRegistration(),
         client: any SyncHelperControlAccess = SyncHelperClient(),
         expectedBuildIdentity: SyncHelperBuildIdentity? = SyncHelperBuildIdentity(bundleURL: Bundle.main.bundleURL),
         now: @escaping @MainActor () -> Date = Date.init,
         startup: SyncHelperStartupPolicy = .init(),
         loadPeerPreferences: (@Sendable () async throws -> MobileSyncPreferences)? = nil,
         persistEnabledPreference: (@Sendable (Bool, URL) async throws -> Void)? = nil,
         hasExecutable: @escaping @Sendable () -> Bool = {
             FileManager.default.isExecutableFile(atPath: Bundle.main.bundleURL
                 .appendingPathComponent("Contents/MacOS/" + SyncHelperContract.executableName).path)
         }, verifyPackage: @escaping @Sendable () throws -> Void = {
             let bundle = Bundle.main.bundleURL
             _ = try SyncHelperSigning.requirement(for: bundle.appendingPathComponent("Contents/MacOS/" + SyncHelperContract.executableName),
                 identifier: SyncHelperContract.serviceName, matching: bundle)
         }) {
        self.startup = startup
        self.now = now
        self.expectedBuildIdentity = expectedBuildIdentity
        self.preferencesURL = preferencesURL; self.configurations = configurations
        self.persistEnabledPreference = persistEnabledPreference ?? { enabled, url in
            try await configurations.setSyncHelperEnabled(enabled, at: url)
        }
        self.loadPeerPreferences = loadPeerPreferences ?? {
            try await configurations.loadGlobalPreferences(at: preferencesURL).mobileSync
        }
        self.service = service; self.client = client; self.hasExecutable = hasExecutable; self.verifyPackage = verifyPackage
        installation = SyncHelperInstallation(preferencesURL: preferencesURL, configurations: configurations,
            service: service, client: client, expectedBuildIdentity: expectedBuildIdentity,
            verifyPackage: verifyPackage)
    }

    var online: Bool {
        state == .running && !installation.blocksOperations && lastAuthorizedHealthRevision > lastFailureRevision
    }
    var checkingStatus: Bool { checking || activePeerPreflights > 0 || busy }
    var needsAutomaticRecovery: Bool {
        state == .failed || state == .starting || (enabled && !hasPresentedStatus) ||
            (enabled && state == .running && lastAuthorizedHealthRevision <= lastFailureRevision)
    }
    var displayedState: State { stateBeforeRefresh }
    var displayedError: String? { errorBeforeRefresh }
    var displayedSharing: RunningDirectService? { sharingBeforeRefresh }
    var showsApprovalAction: Bool { displayedState == .approvalRequired }
    var statusText: String { displayedState.diagnosticLabel }

    func observeTransferProgress(_ update: @escaping @MainActor @Sendable (SyncTransferProgress?) -> Void) async {
        guard online, supportsTransferProgress else { return }
        await client.observeTransferProgress(update)
    }

    func refresh() async {
        guard !busy, !installation.blocksOperations else { return }
        activeRefreshes += 1
        checking = true
        presentationRevision += 1
        let presentation = presentationRevision
        defer {
            if presentation == presentationRevision && !Task.isCancelled {
                diagnostics.lastCheck = now()
                presentCurrentState()
            }
            activeRefreshes -= 1
            checking = activeRefreshes > 0
        }
        await refreshOnce()
        // An update may briefly invalidate the first authenticated connection.
        // Retry health without treating an unknown live process as disposable.
        for _ in 0..<startup.attempts where state == .failed {
            guard presentation == presentationRevision else { return }
            do { try await startup.pause() } catch { return }
            guard presentation == presentationRevision, !Task.isCancelled, !busy, !installation.blocksOperations else { return }
            await refreshOnce()
        }
        guard presentation == presentationRevision else { return }
        await confirmStartupReadiness()
    }

    private func refreshOnce() async {
        guard !busy, !installation.blocksOperations else { return }
        revision += 1
        let expected = revision
        let expectedLifecycle = lifecycleRevision
        await refreshOnceBody(expected: expected, expectedLifecycle: expectedLifecycle)
        if expected == revision, !Task.isCancelled, state != .running { lastFailureRevision = expected }
    }

    private func presentCurrentState() {
        // Internal lifecycle work can pause peer actions before a fresh health
        // result arrives. Keep the last confirmed presentation until it settles.
        if state == .starting && hasPresentedStatus { return }
        if state == .failed { lastFailureRevision = revision }
        diagnostics.record(state: state, hasError: error != nil, at: now())
        hasPresentedStatus = true
        stateBeforeRefresh = state
        errorBeforeRefresh = error
        sharingBeforeRefresh = sharing
    }

    private func refreshOnceBody(expected: Int, expectedLifecycle: Int) async {
        do {
            let settings = try await configurations.loadGlobalPreferences(at: preferencesURL)
            guard expected == revision else { return }
            enabled = settings.mobileSync.helperEnabled || settings.mobileSync.helperUpgradeToken != nil
            guard hasExecutable() else {
                error = nil; state = .notInstalled; sharing = nil; supportsRubricExchange = false; return
            }
            guard enabled else {
                if service.status == .enabled {
                    try await unregisterAfterStop(expectedRevision: expected, expectedLifecycle: expectedLifecycle)
                }
                guard expected == revision, expectedLifecycle == lifecycleRevision else { return }
                error = nil; state = .disabled; sharing = nil; supportsRubricExchange = false
                return
            }
            switch service.status {
            case .requiresApproval: error = nil; state = .approvalRequired; sharing = nil; supportsRubricExchange = false
            case .enabled:
                let status = try await client.status()
                observeHealth(status, revision: expected, requiresIdentity: false)
                if Task.isCancelled {
                    let incompatible = expectedBuildIdentity.map { expected in
                        status.buildIdentity.map { $0.needsReplacement(by: expected) } ?? true
                    } ?? false
                    if (!status.enabled || incompatible), expected == revision, expectedLifecycle == lifecycleRevision {
                        if !reconcileRegistration() {
                            state = .failed; sharing = nil; supportsRubricExchange = false
                            error = L10n.text("Offline · sync helper unavailable")
                            presentCurrentState()
                        }
                    }
                    return
                }
                if expectedLifecycle == lifecycleRevision && reconcileRegistration() { return }
                guard expected == revision else { return }
                if let expectedBuildIdentity,
                   settings.mobileSync.helperUpgradeToken != nil ||
                    (status.buildIdentity?.needsReplacement(by: expectedBuildIdentity) ?? true) {
                    await reconcileUpgrade(pending: settings.mobileSync.helperUpgradeToken,
                                           current: status.buildIdentity)
                    return
                }
                error = nil
                applyStatus(status)
                if status.enabled {
                    authorizeHealth(revision: expected)
                    lastSuccessfulRefreshRevision = expected
                }
            case .notFound, .notRegistered:
                if expectedBuildIdentity != nil {
                    await reconcileUpgrade(pending: settings.mobileSync.helperUpgradeToken, current: nil)
                } else { error = nil; state = .failed; sharing = nil; supportsRubricExchange = false }
            @unknown default: error = nil; state = .failed; sharing = nil; supportsRubricExchange = false
            }
        } catch {
            if !(error is CancellationError) { observeHealthFailure(revision: expected) }
            if expectedLifecycle == lifecycleRevision && !(error is CancellationError) && reconcileRegistration() { return }
            guard expected == revision, !(error is CancellationError) else { return }
            state = .failed; sharing = nil; supportsRubricExchange = false; self.error = L10n.text(error.localizedDescription)
            if Task.isCancelled { presentCurrentState() }
        }
    }

    func setEnabled(_ enabled: Bool) async {
        guard !InstanceRuntime.isAdditional, !enabled || !installation.blocksOperations else { return }
        if busy {
            // An explicit denial cancels the durable upgrade token even while
            // another lifecycle operation is suspended. Queue the write after
            // any in-flight intent and keep ownership of stopping the helper.
            guard !enabled else { return }
            lifecycleRevision += 1
            revision += 1
            presentationRevision += 1
            let presentation = presentationRevision
            self.enabled = false
            state = .disabled
            error = nil
            stateBeforeRefresh = .disabled
            errorBeforeRefresh = nil
            sharingBeforeRefresh = nil
            sharing = nil
            supportsRubricExchange = false
            busy = true
            do {
                try await persistEnabledPreferenceInOrder(false)
                guard presentation == presentationRevision else { return }
                try await unregisterAfterStop()
                guard presentation == presentationRevision else { return }
            } catch {
                guard presentation == presentationRevision else { return }
                state = .failed
                self.error = L10n.text(error.localizedDescription)
                presentCurrentState()
            }
            guard presentation == presentationRevision else { return }
            busy = false
            upgrading = false
            presentCurrentState()
            hasPresentedStatus = true
            return
        }
        if !enabled { stateBeforeRefresh = .disabled; errorBeforeRefresh = nil; sharingBeforeRefresh = nil }
        if enabled && !self.enabled { hasPresentedStatus = false }
        lifecycleRevision += 1; revision += 1; presentationRevision += 1 // Invalidate prior health and presentation.
        let presentation = presentationRevision
        defer {
            if presentation == presentationRevision && !Task.isCancelled { presentCurrentState(); hasPresentedStatus = true }
        }
        nextUpgradeAttempt = .distantPast
        let reconcileExisting = enabled && service.status == .enabled && expectedBuildIdentity != nil
        busy = true; error = nil
        logger.info("sync_helper_enable_requested enabled=\(enabled, privacy: .public)")
        do {
            if enabled {
                guard hasExecutable() else { throw SyncHelperFailure(L10n.text("Sync helper is not installed")) }
                try verifyPackage()
            }
            try await persistEnabledPreferenceInOrder(enabled)
            guard presentation == presentationRevision else {
                return
            }
            self.enabled = enabled; sharing = nil
            if enabled {
                state = .starting
                await waitForPendingStopOperations()
                guard presentation == presentationRevision else {
                    return
                }
                if service.status != .enabled { try service.register() }
                if service.status == .requiresApproval { state = .approvalRequired }
            } else {
                state = .disabled
                // Persist denial before shutdown. Even failed unregistration cannot
                // restore sharing on the helper's next configuration read/restart.
                try await unregisterAfterStop()
                guard presentation == presentationRevision else { return }
            }
        } catch {
            guard presentation == presentationRevision else {
                return
            }
            state = .failed; self.error = L10n.text(error.localizedDescription)
            logger.error("sync_helper_lifecycle_failed")
        }
        busy = false
        if reconcileExisting, self.enabled, state == .starting {
            await refresh()
        } else {
            await confirmStartupReadiness()
        }
    }

    private func reconcileUpgrade(pending: UUID?, current: SyncHelperBuildIdentity?) async {
        guard let expectedBuildIdentity, !busy, !InstanceRuntime.isAdditional else { return }
        state = .starting; sharing = nil; supportsRubricExchange = false
        let currentTime = now()
        guard currentTime >= nextUpgradeAttempt else { return }
        nextUpgradeAttempt = currentTime.addingTimeInterval(Self.upgradeRetryInterval)
        lifecycleRevision += 1; revision += 1
        let expected = revision
        let expectedLifecycle = lifecycleRevision
        busy = true; upgrading = true
        defer {
            // A user-initiated disable can take ownership while this renewal is
            // suspended. Its queued preference write and stop own `busy` until
            // completion, so the obsolete renewal must not unlock controls.
            if expectedLifecycle == lifecycleRevision {
                busy = false
                upgrading = false
            }
        }
        let token = pending ?? UUID()
        do {
            try verifyPackage()
            if pending != nil, let current, !current.needsReplacement(by: expectedBuildIdentity) {
                try await completeUpgrade(token, expected: expected)
                return
            }
            guard try await configurations.beginSyncHelperUpgrade(token, at: preferencesURL) else {
                enabled = false; state = .disabled; return
            }
            try await unregisterAfterStop()
            guard expected == revision else { state = .disabled; return }
            let settings = try await configurations.loadGlobalPreferences(at: preferencesURL)
            guard expected == revision, expectedLifecycle == lifecycleRevision else { return }
            guard settings.mobileSync.helperUpgradeToken == token else {
                enabled = settings.mobileSync.helperEnabled; state = .disabled; return
            }
            do {
                try service.register()
            } catch {
                // A just-replaced app may not yet be visible to Service Management.
                // Retry once inside the existing upgrade, even with Settings closed.
                guard pending != nil, startup.attempts > 0 else { throw error }
                for _ in 0..<startup.attempts {
                    try await startup.pause()
                    guard expected == revision, expectedLifecycle == lifecycleRevision else { return }
                }
                let latest = try await configurations.loadGlobalPreferences(at: preferencesURL)
                guard expected == revision, expectedLifecycle == lifecycleRevision else { return }
                try Task.checkCancellation()
                guard latest.mobileSync.helperUpgradeToken == token else {
                    enabled = latest.mobileSync.helperEnabled || latest.mobileSync.helperUpgradeToken != nil
                    state = enabled ? .starting : .disabled
                    return
                }
                switch service.status {
                case .notRegistered, .notFound:
                    try verifyPackage()
                    try service.register()
                case .requiresApproval:
                    state = .approvalRequired
                    self.error = nil
                    return
                case .enabled:
                    // A concurrent registration must pass the normal identity check.
                    nextUpgradeAttempt = .distantPast
                    state = .starting
                    return
                @unknown default: throw error
                }
            }
            try await completeUpgrade(token, expected: expected)
        } catch {
            if expected != revision { state = .disabled; return }
            // Keep the durable token on failure. A future refresh/startup can
            // retry, while the old helper remains denied and writes stay safe.
            state = .failed; self.error = L10n.text(error.localizedDescription)
            logger.error("sync_helper_upgrade_pending")
        }
    }

    private func completeUpgrade(_ token: UUID, expected: Int) async throws {
        let restored = try await configurations.finishSyncHelperUpgrade(token, at: preferencesURL)
        guard expected == revision else {
            try await persistEnabledPreference(false, preferencesURL)
            try await unregisterAfterStop()
            enabled = false; state = .disabled; return
        }
        guard restored else {
            // Another owner may have replaced or completed this transaction.
            // A stale response must never clear its intent or stop its helper.
            let current = try await configurations.loadGlobalPreferences(at: preferencesURL).mobileSync
            enabled = current.helperEnabled || current.helperUpgradeToken != nil
            state = enabled ? .starting : .disabled
            return
        }
        nextUpgradeAttempt = .distantPast
        // Retain the diagnostic until a live health response replaces it.
        // Only a subsequent live identity/health response can report running.
        state = .starting
    }

    private func confirmStartupReadiness() async {
        guard enabled, state == .starting, !busy, startup.attempts > 0 else { return }
        activeRefreshes += 1
        checking = true
        defer {
            activeRefreshes -= 1
            checking = activeRefreshes > 0
        }
        let expected = revision
        let expectedLifecycle = lifecycleRevision
        for attempt in 0..<startup.attempts {
            do {
                if attempt > 0 { try await startup.pause() }
                guard canProbeStartup(expected) else { return }
                let settings = try await configurations.loadGlobalPreferences(at: preferencesURL).mobileSync
                guard canProbeStartup(expected), observeStartupConsent(settings) else { return }
                let status = try await client.status()
                let current = try await configurations.loadGlobalPreferences(at: preferencesURL).mobileSync
                guard canProbeStartup(expected), observeStartupConsent(current) else { return }
                if reconcileRegistration() { return }
                guard status.enabled, let expectedBuildIdentity, let identity = status.buildIdentity,
                      !identity.needsReplacement(by: expectedBuildIdentity) else { continue }
                applyStatus(status)
                authorizeHealth(revision: expected)
                logger.info("sync_helper_readiness_confirmed build=\(identity.build, privacy: .public)")
                return
            } catch {
                if expectedLifecycle == lifecycleRevision && !(error is CancellationError) && reconcileRegistration() { return }
                guard canProbeStartup(expected) else { return }
                self.error = L10n.text(error.localizedDescription)
            }
        }
        guard canProbeStartup(expected) else { return }
        state = .failed; sharing = nil; supportsRubricExchange = false
        if error == nil { error = L10n.text("Offline · sync helper unavailable") }
        logger.error("sync_helper_readiness_not_confirmed attempts=\(self.startup.attempts, privacy: .public)")
    }

    private func canProbeStartup(_ expected: Int) -> Bool {
        expected == revision && enabled && !busy && !Task.isCancelled
    }

    private func observeStartupConsent(_ settings: MobileSyncPreferences) -> Bool {
        enabled = settings.helperEnabled || settings.helperUpgradeToken != nil
        guard settings.helperEnabled, settings.helperUpgradeToken == nil else {
            state = enabled ? .starting : .disabled
            sharing = nil; supportsRubricExchange = false
            return false
        }
        return true
    }

    private func applyStatus(_ status: SyncHelperStatus) {
        state = status.enabled ? .running : .failed
        sharing = status.enabled ? status.sharing : nil
        supportsRubricExchange = status.enabled && status.supportsRubricExchange
        supportsTransferProgress = status.enabled && status.supportsTransferProgress
        error = status.enabled ? status.error : L10n.text("Offline · sync helper unavailable")
    }

    private func waitForPendingStopOperations() async {
        while activeStopOperations > 0 {
            await withCheckedContinuation { pendingStopWaiters.append($0) }
        }
    }

    private func finishStopOperation() {
        activeStopOperations -= 1
        guard activeStopOperations == 0 else { return }
        let waiters = pendingStopWaiters
        pendingStopWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    private func persistEnabledPreferenceInOrder(_ enabled: Bool) async throws {
        if enabledPreferenceWriteInProgress {
            await withCheckedContinuation { enabledPreferenceWriteWaiters.append($0) }
        } else {
            enabledPreferenceWriteInProgress = true
        }
        defer {
            if enabledPreferenceWriteWaiters.isEmpty {
                enabledPreferenceWriteInProgress = false
            } else {
                enabledPreferenceWriteWaiters.removeFirst().resume()
            }
        }
        try await persistEnabledPreference(enabled, preferencesURL)
    }

    private func unregisterAfterStop(expectedRevision: Int? = nil,
                                     expectedLifecycle: Int? = nil) async throws {
        await waitForPendingStopOperations()
        activeStopOperations += 1
        defer { finishStopOperation() }
        try await SyncHelperStopBarrier.stopAndUnregister(service: service, client: client,
            preferencesURL: preferencesURL, shouldUnregister: {
                ((expectedRevision == nil || expectedRevision == self.revision) &&
                    (expectedLifecycle == nil || expectedLifecycle == self.lifecycleRevision)) || !self.enabled
            })
    }

    func prepareForApplicationUpdate() async -> Bool {
        guard !busy, !InstanceRuntime.isAdditional else { return false }
        lifecycleRevision += 1; revision += 1; presentationRevision += 1 // Discard pre-install health and presentation.
        busy = true
        do {
            try await installation.prepare()
            busy = false
            sharing = nil; supportsRubricExchange = false; state = .starting
            presentCurrentState()
            logger.info("sync_helper_parked_for_update")
            return true
        } catch {
            busy = false
            if error is CancellationError {
                await refresh() // Join completed before restoring existing consent.
            } else {
                state = .failed; self.error = L10n.text(error.localizedDescription)
                presentCurrentState()
                logger.error("sync_helper_update_preparation_failed")
            }
            return false
        }
    }

    func cancelApplicationUpdate(expectedPreparation: Int? = nil) async {
        guard installation.blocksOperations,
              installation.release(expected: expectedPreparation ?? installation.revision) else { return }
        await refresh()
    }

    func openApprovalSettings() { service.openApprovalSettings() }

    func refreshForInvitation() async -> Bool {
        let previous = lastSuccessfulRefreshRevision
        await refresh()
        return lastSuccessfulRefreshRevision > previous && lastSuccessfulRefreshRevision == revision && online
    }

    func refreshIfRecoverable() async {
        guard needsAutomaticRecovery, !checking, !busy else { return }
        await refresh()
    }

    func refreshAfterActivation() async {
        if reconcileRegistration() { return }
        guard state == .approvalRequired || (enabled && !hasPresentedStatus) else { return }
        await refresh()
    }

    @discardableResult private func reconcileRegistration() -> Bool {
        guard enabled, !busy, !upgrading, !installation.blocksOperations else { return false }
        guard hasExecutable() else {
            lifecycleRevision += 1; revision += 1; presentationRevision += 1
            state = .notInstalled; error = nil; sharing = nil; supportsRubricExchange = false
            presentCurrentState()
            return true
        }
        switch service.status {
        case .requiresApproval:
            lifecycleRevision += 1; revision += 1; presentationRevision += 1; state = .approvalRequired; error = nil
            sharing = nil; supportsRubricExchange = false
            presentCurrentState()
            return true
        case .notFound, .notRegistered:
            lifecycleRevision += 1; revision += 1; presentationRevision += 1; state = .failed; sharing = nil; supportsRubricExchange = false
            presentCurrentState()
            return true
        default: return false
        }
    }

    private func observeHealthFailure(revision: Int) {
        lastFailureRevision = max(lastFailureRevision, revision)
    }

    private func authorizeHealth(revision: Int) {
        lastAuthorizedHealthRevision = max(lastAuthorizedHealthRevision, revision)
        if lastFailureRevision <= revision {
            lastFailureRevision = min(lastFailureRevision, revision - 1)
        }
    }

    private func observeHealth(_ status: SyncHelperStatus, revision: Int, requiresIdentity: Bool) {
        let compatible: Bool
        if let expectedBuildIdentity {
            compatible = status.buildIdentity.map { !$0.needsReplacement(by: expectedBuildIdentity) } ?? false
        } else { compatible = !requiresIdentity }
        if !status.enabled || !compatible { observeHealthFailure(revision: revision) }
    }

    private func presentDeniedConsent(_ settings: MobileSyncPreferences) {
        lifecycleRevision += 1; revision += 1; presentationRevision += 1
        enabled = settings.helperEnabled || settings.helperUpgradeToken != nil
        sharing = nil; supportsRubricExchange = false
        // A denied peer preflight must not erase a failed shutdown while the
        // registration still exists. A later refresh clears it only after stop.
        if state == .failed, error != nil, service.status == .enabled {
            presentCurrentState()
            return
        }
        state = enabled ? .starting : .disabled
        error = nil
        presentCurrentState()
    }

    func requireReadyHelper() async throws {
        activePeerPreflights += 1
        defer { activePeerPreflights -= 1 }
        let initialRevision = lifecycleRevision
        let initialHealthRevision = revision
        let settings: MobileSyncPreferences
        do { settings = try await loadPeerPreferences() }
        catch {
            if initialRevision == lifecycleRevision && !(error is CancellationError) && reconcileRegistration() { throw error }
            if initialRevision == lifecycleRevision && initialHealthRevision == revision && !busy && !(error is CancellationError) {
                revision += 1; presentationRevision += 1
                lastFailureRevision = revision; state = .failed; sharing = nil; supportsRubricExchange = false
                self.error = L10n.text(error.localizedDescription); presentCurrentState()
            }
            throw error
        }
        guard initialRevision == lifecycleRevision else { throw offlineFailure() }
        if settings.helperEnabled && settings.helperUpgradeToken == nil {
            if !enabled { hasPresentedStatus = false }
            enabled = true
        }
        guard permitsPeerOperations(settings) else {
            if initialRevision == lifecycleRevision && !busy {
                if !settings.helperEnabled || settings.helperUpgradeToken != nil { presentDeniedConsent(settings) }
                else { reconcileRegistration() }
            }
            throw offlineFailure()
        }
        guard initialRevision == lifecycleRevision else { throw offlineFailure() }
        revision += 1; presentationRevision += 1
        let expected = revision
        let status: SyncHelperStatus
        do { status = try await client.status() }
        catch {
            if !(error is CancellationError) { observeHealthFailure(revision: expected) }
            if initialRevision == lifecycleRevision && !(error is CancellationError) && reconcileRegistration() { throw error }
            if expected == revision && !(error is CancellationError) {
                presentationRevision += 1
                state = .failed; sharing = nil; supportsRubricExchange = false
                self.error = L10n.text(error.localizedDescription)
                presentCurrentState()
            }
            throw error
        }
        observeHealth(status, revision: expected, requiresIdentity: true)
        // Consent can change while authenticated health is in flight. Re-read
        // before the adapter is allowed to send even its first peer request.
        let current: MobileSyncPreferences
        do { current = try await loadPeerPreferences() }
        catch {
            if !(error is CancellationError) { observeHealthFailure(revision: expected) }
            if initialRevision == lifecycleRevision && !(error is CancellationError) && reconcileRegistration() { throw error }
            if expected == revision && !(error is CancellationError) {
                lastFailureRevision = expected; presentationRevision += 1
                state = .failed; sharing = nil; supportsRubricExchange = false
                self.error = L10n.text(error.localizedDescription)
                presentCurrentState()
            }
            throw error
        }
        guard permitsPeerOperations(current), status.enabled,
              let expectedBuildIdentity, let identity = status.buildIdentity,
              !identity.needsReplacement(by: expectedBuildIdentity) else {
            if initialRevision == lifecycleRevision && !busy &&
                (!current.helperEnabled || current.helperUpgradeToken != nil) {
                presentDeniedConsent(current)
            } else if initialRevision == lifecycleRevision && !busy {
                if !reconcileRegistration(), expected == revision {
                    presentationRevision += 1
                    state = .failed; sharing = nil; supportsRubricExchange = false
                    error = L10n.text("Offline · sync helper unavailable")
                    presentCurrentState()
                }
            }
            throw offlineFailure()
        }
        try Task.checkCancellation()
        guard expected == revision else {
            // A newer healthy refresh owns the displayed endpoint/capabilities.
            // Keep it, while still allowing operations confirmed by that state.
            let recovered = lastAuthorizedHealthRevision > lastFailureRevision
            guard initialRevision == lifecycleRevision, lastFailureRevision <= expected || recovered else { throw offlineFailure() }
            authorizeHealth(revision: expected)
            return
        }
        presentationRevision += 1
        enabled = true
        authorizeHealth(revision: expected)
        applyStatus(status)
        presentCurrentState()
    }

    private func permitsPeerOperations(_ settings: MobileSyncPreferences) -> Bool {
        hasExecutable() && !busy && !upgrading && !installation.blocksOperations && state != .starting && settings.helperEnabled &&
            settings.helperUpgradeToken == nil && service.status == .enabled
    }

    private func offlineFailure() -> SyncHelperFailure {
        SyncHelperFailure(L10n.text("Offline · enable Leonardo Sync in Preferences before synchronizing."))
    }
}
