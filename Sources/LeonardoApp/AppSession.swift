import AppKit
import SwiftUI
import Observation
import LeonardoCore
import LeonardoSync
import LeonardoDesktopSync
import LeonardoRender
import OSLog

@MainActor @Observable
final class AppSession {
    var pendingNewNoteFocus = false
    var preserveNewMarkdown = false
    var documentURL: URL? {
        didSet {
            if documentURL != oldValue {
                pendingNewNoteFocus = false
                preserveNewMarkdown = false
                clearGraphicSelection()
                editHistory = DocumentEditHistory()
                extensionRecommendations.resetOpening()
                guidedSigningSession = nil
                guidedSigningProfiles = []
                guidedSigningCredentialIDs = []
                guidedSigningTrustStore = nil
                guidedSigningVerification = [:]
                guidedSigningSnapshotChanged = false
                guidedSigningTargets = []
                guidedSigningStatus = nil
                guidedSigningError = nil
                guidedSigningReady = false
                guidedSigningLoading = false
                guidedSigningRevisionEditing = false
                guidedSigningRecoveryBlocked = false
                guidedSigningPreparationToken = UUID()
            }
        }
    }
    /// The logical document format is independent from the bytes currently
    /// loaded into the editor. For an internally opened `.mdlz`, `documentURL`
    /// points at the extracted `.mdlf`/`.mdlr` while `documentSourceURL`
    /// remains the package shown to the user and used by the window chrome.
    var documentKind: AppDocumentKind = .markdown
    var documentStorage: AppDocumentStorage = .localFile
    var documentSourceURL: URL?
    /// The extracted workspace backing an open MDLZ.  A workspace with a
    /// package URL is temporary and must be discarded when the tab closes;
    /// an explicitly extracted workspace has a nil package URL and belongs to
    /// the user, so it is left in place.
    var packageWorkspace: LeonardoPackageWorkspace?
    let extensionRecommendations: ExtensionRecommendations
    var leonardoFormatWarning = false
    private let formatPreferences = LeonardoFormatPreferences.shared
    var packageOpenPreference: LeonardoPackageOpenPreference {
        get { formatPreferences.packageOpenPreference }
        set { formatPreferences.packageOpenPreference = newValue }
    }
    var migrateMarkdownOnSave: Bool {
        get { formatPreferences.migrateMarkdownOnSave }
        set { formatPreferences.migrateMarkdownOnSave = newValue }
    }
    var projectURL: URL?
    var projectFileTree = ProjectFileTree()
    var openProjectDocumentInTab: ((URL, Int?) async -> Void)?
    private var documentContent = ""
    @ObservationIgnored var documentContentDidChange: (@MainActor () -> Void)?
    var content: String {
        get { documentContent }
        set {
            guard !isSyncSuspended || syncUpdatingBuffer else { return }
            let changed = documentContent != newValue
            documentContent = newValue
            editHistory = DocumentEditHistory()
            if changed { documentContentDidChange?() }
        }
    }
    var editHistory = DocumentEditHistory()
    var syncUpdatingBuffer = false
    var isSyncSuspended: Bool { NativeReconciliationLease.shared.holds(documentURL) || NativeReconciliationLease.shared.holds(projectURL) }
    var isClosing = false
    var isClosePreviewSyncPending = false
    var closePreviewActionFailed = false
    var isCapturingPreview = false
    var isProtected = true { didSet { if isProtected { clearGraphicSelection() } } }
    var canEditDocumentIgnoringClose: Bool {
        documentURL != nil && !isProtected && !isCapturingPreview && !isSyncSuspended && !busy && !stopped
            && !guidedSigningContentLocked
    }
    var canEditDocument: Bool { canEditDocumentIgnoringClose && !isClosing }
    @ObservationIgnored weak var presentationWindow: NSWindow?
    var unsavedChangesDecision: @MainActor (String) async -> UnsavedChangesDecision = { _ in .cancel }
    var confirmDiscardForReload: @MainActor () async -> Bool = { false }
    /// The shared-project recovery confirmation is injectable so the
    /// re-entrant recovery boundary can be tested without presenting AppKit
    /// UI. Production installs the native confirmation in `init`.
    @ObservationIgnored var confirmSavedProjectRelocation: @MainActor (URL) async -> Bool = { _ in false }
    /// Test-only synchronization point immediately before Home recovery's
    /// awaited global merge. Production leaves this as a no-op.
    @ObservationIgnored var beforeSavedItemPersistence: @MainActor () async -> Void = {}
    var hasRelatedFileOperation: @MainActor () -> Bool = { false }

    var mode: DocumentMode = .preview { didSet { if oldValue != mode { clearGraphicSelection() } } }
    var focus = false
    var rubricLibrary = RubricLibrary.shared
    var rubricRequest: RubricRequest?
    /// v2 guided-signing state is kept outside the editable MDLF bytes. The
    /// sidecar contains progress and public assignment facts only; private
    /// credentials are provided by the protected credential adapter at sign.
    var guidedSigningSession: LeonardoGuidedSigningSession?
    var guidedSigningProfiles: [LeonardoSignerProfile] = []
    var guidedSigningCredentialIDs: [String] = []
    var guidedSigningTrustStore: LeonardoSigningTrustRegistry?
    var guidedSigningVerification: [String: LeonardoSignatureVerification] = [:]
    var guidedSigningSnapshotChanged = false
    var guidedSigningTargets: [LeonardoSigningLocationTarget] = []
    var guidedSigningStatus: String?
    var guidedSigningError: String?
    var guidedSigningActionProblem: String?
    var guidedSigningReady = false
    var guidedSigningLoading = false
    var guidedSigningRevisionEditing = false
    /// True when protected signing history exists but no single trusted
    /// snapshot can be selected for recovery. The toolbar keeps the review
    /// visible so the user receives restoration guidance instead of a dead
    /// correction action.
    var guidedSigningRecoveryBlocked = false
    var guidedSigningPreparationToken = UUID()
    let guidedSigningStore: LeonardoSigningStore
    let guidedSigningCredentialStore: LeonardoSigningCredentialStore
    var selectedGraphicID: String?
    var showsGraphicInspector = false
    var selectedLeonardoFieldID: String?
    var showInspector = false
    var showPreferences = false
    var showGit = false
    var showNonDocumentFiles = false
    var foldersFirst = true
    var fileSortDescending = false
    var colorLeonardoFiles: Bool { projectConfiguration.colorLeonardoFiles ?? globalPreferences.colorLeonardoFiles }
    var showHidden = false
    var showFrontmatter = UserDefaults.standard.bool(forKey: "showFrontmatter")
    var confirmExternalLinks = UserDefaults.standard.object(forKey: "confirmExternalLinks") as? Bool ?? true
    var pendingExternalURL: URL?
    var errorMessage: String?
    var unavailableDocument: UnavailableDocument?
    var externalConflict = false { didSet { if externalConflict { clearGraphicSelection() } } }
    var busy = false
    var openingPackageCount = 0
    var saving = false
    var fileOperationCount = 0
    var saveStatus = "Local file"
    var editorScroll = 0.0
    var requestedLine: Int?
    var requestedLineRevision = 0
    var rootEntries: [NavigationEntry] = []
    var treeRevision = 0
    var searchQuery = ""
    var searchResults: [SearchResult] = []
    var searching = false
    var globalPreferences: GlobalPreferences
    var projectConfiguration = ProjectConfiguration.default
    var prepareRelatedFileOperation: ((URL) async -> Bool)?
    var relatedPathMoved: ((URL, URL) async -> Void)?
    var relatedPathDeleted: ((URL) -> Void)?
    var activateExistingDocument: ((URL, Int?) -> Bool)?
    var openDroppedDocuments: (([URL]) async -> Void)?
    var updateWindow: ((String, URL?, Bool) -> Void)?
    /// Package opening is supplied by the package transport owner. Keeping the
    /// boundary as a session closure prevents AppSession from knowing whether
    /// the bytes came from a ZIP implementation, a future document provider,
    /// or a user-selected extraction directory.
    var openGuidePractice: @MainActor (GuidePracticeRequest) async -> GuidePracticeResult = { _ in .notApplicable }
    var openUserGuide: @MainActor () async -> Void = {}
    var openPackageDocument: @MainActor (URL, LeonardoPackageOpenPreference) async -> Bool = { _, _ in false }
    /// The format owner supplies the canonical MD -> MDLF migration. The app
    /// owns the preference and prompt, but never invents a second serializer.
    var migrateMarkdownDocument: @MainActor () async -> Bool = { false }
    /// Authorizes a replacement location without reserving it for an open
    /// document. Home recovery only changes durable references; it does not
    /// open the selected document, so the process-lifetime path ownership used
    /// by normal document operations would otherwise leak on a failed repair.
    var authorizeSavedItemPath: @MainActor (URL, DesktopPeerPathIntent) async throws -> Void = { url, intent in
        try NativeReconciliationLease.shared.check(url, intent: intent)
        try await DesktopPeerController.shared.authorize(url, intent: intent)
        try NativeReconciliationLease.shared.check(url, intent: intent)
    }
    var authorizePath: @MainActor (URL, DesktopPeerPathIntent) async throws -> Void = { url, intent in
        try NativeReconciliationLease.shared.check(url, intent: intent)
        try await DesktopPeerController.shared.authorize(url, intent: intent)
        try NativeReconciliationLease.shared.check(url, intent: intent)
    }
    var entryFilter: @MainActor (URL) async throws -> (@Sendable (URL, Bool) -> Bool) = { url in
        try await DesktopPeerController.shared.entryFilter(in: url)
    }
    let documents = DocumentStore()
    let files: LocalProjectRepository
    let configurations = ConfigurationStore.shared
    var globalBaseline: GlobalPreferences
    var projectBaseline = ProjectConfiguration.default
    var settingsTask: Task<Void, Never>?
    @ObservationIgnored var settingsResultTask: Task<Bool, Never>?
    var settingsRevision = 0
    var git: GitRepository?
    var gitStatus: GitStatus?
    var gitHistory: [GitCommit] = []
    var gitBusy = false
    let renderer = MarkdownPreviewController()
    var snapshot: DocumentSnapshot?
    var saveTask: Task<Void, Never>?
    @ObservationIgnored var pendingDocumentAccesses: [UUID: PendingDocumentAccess] = [:]
    @ObservationIgnored var packageWorkspaceDisposalTask: Task<Void, Never>?
    @ObservationIgnored var pendingPackageWorkspaceDisposals: [(workspace: LeonardoPackageWorkspace, waitForIO: Bool)] = []
    /// Test-only synchronization point for deterministic cancellation coverage.
    /// Production leaves this nil; package transport still checks cancellation
    /// immediately before its archive commit.
    @ObservationIgnored var beforePackageArchiveCommitForTesting: (@Sendable () -> Void)?
    var searchTask: Task<Void, Never>?
    var monitorTask: Task<Void, Never>?
    var initialized = false
    var initializationTask: Task<Void, Never>?
    var stopped = false
    let globalPreferencesURL: URL
    @ObservationIgnored let openSystemURL: @MainActor (URL) -> Void
    static let readableDocumentExtensions: Set<String> = ["md", "markdown", "txt", "mdlf", "mdlr"]
    static let packageDocumentExtensions: Set<String> = ["mdlz"]
    static let supportedDocumentExtensions: Set<String> = readableDocumentExtensions.union(packageDocumentExtensions)

    static func documentKind(for url: URL) -> AppDocumentKind {
        AppDocumentKind.classify(url)
    }

    init(
        preferencesURL: URL = AppSession.preferencesURL,
        initialGlobalPreferences: GlobalPreferences = .default,
        files: LocalProjectRepository = LocalProjectRepository(),
        extensionWarningPreferences: ExtensionWarningPreferences = .shared,
        signingCredentialStore: LeonardoSigningCredentialStore = LeonardoSigningCredentialStore(
            service: LeonardoSigningCredentialStore.applicationService(bundleIdentifier: Bundle.main.bundleIdentifier)
        ),
        openSystemURL: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }
    ) {
        self.extensionRecommendations = ExtensionRecommendations(preferences: extensionWarningPreferences)
        self.files = files
        globalPreferencesURL = preferencesURL
        globalPreferences = initialGlobalPreferences
        globalBaseline = initialGlobalPreferences
        showHidden = initialGlobalPreferences.showHiddenFiles
        showNonDocumentFiles = initialGlobalPreferences.showNonDocumentFiles
        let signingDirectory = preferencesURL.deletingLastPathComponent()
            .appendingPathComponent("Signing", isDirectory: true)
        guidedSigningStore = LeonardoSigningStore(directoryURL: signingDirectory)
        guidedSigningCredentialStore = signingCredentialStore
        self.openSystemURL = openSystemURL
        let existingAuthorization = authorizeSavedItemPath
        authorizePath = { url, intent in
            // Suspended operations must not acquire path ownership as a side effect.
            try NativeReconciliationLease.shared.check(url, intent: intent)
            // Browsing a workspace does not reserve all its projects. Editing
            // a project reserves its root explicitly in openProject.
            if intent != .directory { try InstancePathOwnership.shared.claim(url) }
            try await existingAuthorization(url, intent)
        }
        unsavedChangesDecision = { [weak self] filename in
            await UnsavedChangesPrompt.show(filename, on: self?.presentationWindow)
        }
        confirmDiscardForReload = { [weak self] in
            await NativeDialog.confirmReload(on: self?.presentationWindow)
        }
        confirmSavedProjectRelocation = { [weak self] destination in
            let alert = NSAlert()
            alert.messageText = L10n.text("Move the shared project to this location?")
            alert.informativeText = L10n.text("Linked devices will have access to the existing share scope at this folder.")
                + "\n" + destination.path
            alert.addButton(withTitle: L10n.text("Use this location"))
            alert.addButton(withTitle: L10n.text("Cancel"))
            return await NativeDialog.present(alert, on: self?.presentationWindow) == .alertFirstButtonReturn
        }
    }

    let logger = Logger(subsystem: "eu.pinedatec.LeonardoMD", category: "session")

    var presentation: PresentationMode { PresentationMode(projectURL: projectURL, focus: focus, inspectorRequested: showInspector) }
    var isDirty: Bool { snapshot != nil && content != snapshot?.content }
    var wordCount: Int { content.split { $0.isWhitespace }.count }
    var recentProjects: [URL] { globalPreferences.recentProjectPaths }
    var resolved: ResolvedPreferences { resolvedSessionPreferences }
    var features: MarkdownFeatures { resolved.markdown }
    var gitEnabled: Bool { projectURL != nil && projectConfiguration.git.enabled }
    var palette: PaletteDefinition {
        let requested = resolved.paletteDefinition
        return requested.contrastReport.isValid ? requested : PaletteCatalog.definition(for: resolved.palette)
    }
    var darkPalette: Bool { PaletteCatalog.contrastRatio("#FFFFFF", palette.tokens.surface) > PaletteCatalog.contrastRatio("#000000", palette.tokens.surface) }
    var accentColor: Color { Color(hex: palette.tokens.accent) }
    var surfaceColor: Color { Color(hex: palette.tokens.surface) }
    var headings: [(line: Int, title: String)] {
        var fence: Character?
        return content.components(separatedBy: "\n").enumerated().compactMap { index, line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                guard let marker = trimmed.first else { return nil }
                if fence == nil { fence = marker } else if fence == marker { fence = nil }
                return nil
            }
            guard fence == nil else { return nil }
            let prefix = line.prefix { $0 == "#" }
            guard (1...6).contains(prefix.count), line.dropFirst(prefix.count).first == " " else { return nil }
            let title = line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            return title.isEmpty ? nil : (index + 1, title)
        }
    }
    static var preferencesURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LeonardoMD/preferences.json")
    }

    func initialize() async {
        if let initializationTask { await initializationTask.value; return }
        guard !initialized else { return }
        let task = Task { [self] in
            do {
                globalPreferences = try await configurations.loadGlobalPreferences(at: globalPreferencesURL)
                globalBaseline = globalPreferences
                showHidden = globalPreferences.showHiddenFiles
                showNonDocumentFiles = globalPreferences.showNonDocumentFiles
            } catch { report(error) }
        }
        initializationTask = task
        await task.value
        initializationTask = nil
        initialized = true
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self, !self.stopped else { return }
                await self.checkExternalChanges()
            }
        }
    }

    func open(_ url: URL, packagePreference: LeonardoPackageOpenPreference? = nil) async {
        guard !isClosing, !stopped else { return }
        fileOperationCount += 1
        defer { fileOperationCount -= 1 }
        await initialize()
        guard !isClosing, !stopped else { return }
        if activateExistingDocument?(url, nil) == true {
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            return
        }
        var directory: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &directory), directory.boolValue {
            await openProject(url)
        } else {
            guard await prepareNavigation() else { return }
            projectURL = nil
            projectConfiguration = .default
            projectBaseline = .default
            rootEntries = []
            resetSearch()
            focus = false
            await openDocument(url, packagePreference: packagePreference)
        }
    }

    func openDocument(_ url: URL, line: Int? = nil, packagePreference: LeonardoPackageOpenPreference? = nil,
                      restoringExtraction: SavedSession.Extraction? = nil, newlyCreated: Bool = false) async {
        guard !isClosing, !stopped, !isSyncSuspended else { return }
        let access = beginDocumentAccess(to: url)
        defer { finishDocumentAccess(access) }
        do { try await authorizePath(url, .document) } catch { report(error, readingDocumentAt: url); return }
        guard documentAccessIsActive(access), !isClosing else { return }
        if activateExistingDocument?(url, line) == true {
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            return
        }
        let started = ContinuousClock.now
        let kind = Self.documentKind(for: url)
        guard Self.supportedDocumentExtensions.contains(url.pathExtension.lowercased()) else {
            openSystemURL(url)
            return
        }
        guard await prepareNavigation() else { return }
        guard !busy, !isClosing, documentAccessIsActive(access) else { return }
        // Keep an existing temporary package workspace alive until the next
        // document has loaded successfully. A cancelled package dialog or a
        // failed read must leave the current tab usable.
        let previousPackageWorkspace = packageWorkspace
        if kind == .leonardoPackage {
            busy = true
            defer { busy = false }
            guard await openPackageDocument(url, packagePreference ?? packageOpenPreference) else {
                // The package adapter returns false for both cancellation and
                // a reported transport error. Do not turn a cancelled panel
                // into a new alert; the adapter has already reported errors.
                return
            }
            if let previousPackageWorkspace {
                await disposePackageWorkspace(previousPackageWorkspace)
            }
            await prepareGuidedSigningIfNeeded()
            return
        }
        busy = true
        defer { busy = false }
        do {
            let loaded = try await documents.read(url)
            guard documentAccessIsActive(access), !isClosing, !isSyncSuspended, !NativeReconciliationLease.shared.holds(url) else { return }
            // A declared Leonardo suffix opts into the versioned parser. Do
            // this before mutating session state so a future or malformed
            // document leaves the currently open tab intact.
            if kind.isLeonardo {
                _ = try LeonardoFormatParser.parse(loaded.content)
            }
            let restoredWorkspace = try restoringExtraction.map { _ in
                try LeonardoPackageTransport.reopenExtraction(documentURL: url)
            }
            if let previousPackageWorkspace {
                discardPackageWorkspace()
                await waitForPackageWorkspaceDisposal()
                guard documentAccessIsActive(access), !isClosing, !isSyncSuspended else { return }
            }
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            isProtected = !newlyCreated
            documentURL = url
            pendingNewNoteFocus = newlyCreated
            preserveNewMarkdown = newlyCreated && kind == .markdown
            documentSourceURL = restoringExtraction?.sourcePackage
            documentKind = kind
            packageWorkspace = restoredWorkspace
            documentStorage = restoredWorkspace == nil ? .localFile : .extracted
            leonardoFormatWarning = kind == .markdown && Self.containsLeonardoMarkers(loaded.content)
            snapshot = loaded
            content = loaded.content
            editorScroll = 0
            mode = line == nil && !newlyCreated ? kind.defaultMode(global: resolved.defaultMode) : .edit
            requestedLine = line
            externalConflict = false
            saveStatus = restoredWorkspace == nil ? "Saved · local file" : "Saved · extracted folder"
            updateTitle()
            await prepareGuidedSigningIfNeeded()
            let elapsed = started.duration(to: .now).components
            let milliseconds = Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
            logger.info("document_opened duration_ms=\(milliseconds, privacy: .public) bytes=\(loaded.content.utf8.count, privacy: .public)")
        } catch { report(error, readingDocumentAt: url) }
    }

    func contentChanged() {
        guard !stopped, !isSyncSuspended, snapshot != nil else { return }
        saveStatus = isDirty ? "Pending changes" : "Saved · local file"
        updateTitle()
        saveTask?.cancel()
    }

    func prepareNavigation(
        allowGitOperation: Bool = false,
        pendingPreviewEdits: PendingPreviewEditsPolicy = .flush
    ) async -> Bool {
        guard !isSyncSuspended else { return false }
        guard !gitBusy || allowGitOperation else {
            errorMessage = L10n.text("Wait for this project's Git operation to finish before switching documents.")
            return false
        }
        while let pending = settingsTask { await pending.value }
        saveTask?.cancel()
        // Wait for a current save to finish before changing the document identity.
        while saving || saveTask != nil { try? await Task.sleep(for: .milliseconds(20)) }
        if pendingPreviewEdits.requiresFlush, !(await flushPreviewEdits()) { return false }
        guard await resolveUnsavedChanges(pendingPreviewEdits: pendingPreviewEdits) else { return false }
        if isDirty {
            if externalConflict { errorMessage = L10n.text("Resolve the external change by reloading or saving a copy before opening another document.") }
            return false
        }
        return true
    }


    func stop() {
        stopped = true
        pendingExternalURL = nil
        saveTask?.cancel()
        discardPackageWorkspace()
        searchTask?.cancel()
        monitorTask?.cancel()
    }
    func report(_ error: Error, readingDocumentAt sourceURL: URL? = nil) {
        if let sourceURL, let document = UnavailableDocument.from(error, sourceURL: sourceURL) {
            errorMessage = nil
            unavailableDocument = document
        } else if error is InstancePathOwnership.InUse {
            errorMessage = L10n.text("This document or project is in use by another LeonardoMD instance. Close that instance before opening it here.")
        } else if case DesktopRuntimeError.busy = error {
            errorMessage = L10n.text("Synchronization is applying changes. Try again when it finishes.")
        } else if let syncError = error as? SyncError, syncError == .outsideScope {
            errorMessage = L10n.text("This item is outside the content selected on the source Mac.")
        } else if let syncError = error as? SyncError, syncError == .revoked {
            errorMessage = L10n.text("Access to this linked copy was revoked.")
        } else if let fileError = error as? FileSystemRepositoryError {
            switch fileError {
            case .itemAlreadyExists(_):
                errorMessage = L10n.text("An item with that name already exists in the destination.")
            case .cannotMoveIntoDescendant, .cannotCopyIntoDescendant:
                errorMessage = L10n.text("A folder cannot be moved or copied into itself or one of its subfolders.")
            case .cannotDeleteProjectRoot, .cannotCopyProjectRoot:
                errorMessage = L10n.text("The project root cannot be moved, copied, or deleted.")
            case .pathEscapesProject:
                errorMessage = L10n.text("This operation cannot use a path outside the project or through a symbolic link.")
            default:
                errorMessage = String(describing: error)
            }
        } else if let localized = error as? LocalizedError,
                  let message = localized.errorDescription,
                  !message.isEmpty {
            errorMessage = message
        } else {
            // Preserve the detailed enum/path diagnostics for errors that do
            // not yet provide a LocalizedError presentation.
            errorMessage = String(describing: error)
        }
        logger.error("operation_failed category=\(String(reflecting: type(of: error)), privacy: .public)")
    }
    func updateTitle() {
        updateWindow?(displayDocumentURL?.lastPathComponent ?? projectURL?.lastPathComponent ?? "LeonardoMD", displayDocumentURL, isDirty)
    }
}

extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(.sRGB, red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255, opacity: 1)
    }
}
