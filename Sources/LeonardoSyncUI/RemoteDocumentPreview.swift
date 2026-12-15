import SwiftUI
import LeonardoCore
import LeonardoSync
import LeonardoRender

/// A read-only preview never materializes an editable document in the evictable cache.
public struct RemoteDocumentPreview: View {
    private static let previewableDocumentExtensions: Set<String> = ["md", "markdown", "txt", "mdlf", "mdlr", "mdlz"]
    private static let leonardoFormatExtensions: Set<String> = ["mdlf", "mdlr", "mdlz"]
    @Bindable var library: DownloadLibrary
    let projectID: UUID
    let entry: RemoteFileEntry
    let spanish: Bool
    let appearance: MarkdownAppearance
    let compactFirstHeading: Bool
    let failurePresentation: (@MainActor (Error) -> String)?
    let failureDiagnosticPresentation: RemoteDownloadDiagnosticPresentation?
    private let markdownFeatures: MarkdownFeatures?
    private let onDetectedExtensions: ((String, String, [String]) -> Void)?
    private let onPreviewDocumentActivated: ((String) -> Void)?
    private let onPreviewDocumentDeactivated: ((String) -> Void)?
    private let onPreviewDocumentContentWillReload: ((String) -> Void)?
#if os(iOS)
    @StateObject private var previewController: MarkdownPreviewController
#endif
    @State private var presentation = RemoteDocumentPreviewState()
    @State private var source = false
    @State private var linked: RemoteFileEntry?
    private let virtualRoot = URL(fileURLWithPath: "/LeonardoRemote", isDirectory: true)
    public init(library: DownloadLibrary, projectID: UUID, entry: RemoteFileEntry, spanish: Bool = false,
                appearance: MarkdownAppearance = .default, compactFirstHeading: Bool = false,
                failurePresentation: (@MainActor (Error) -> String)? = nil,
                failureDiagnosticPresentation: RemoteDownloadDiagnosticPresentation? = nil,
                markdownFeatures: MarkdownFeatures? = nil,
                onDetectedExtensions: ((String, String, [String]) -> Void)? = nil,
                onPreviewDocumentActivated: ((String) -> Void)? = nil,
                onPreviewDocumentDeactivated: ((String) -> Void)? = nil,
                onPreviewDocumentContentWillReload: ((String) -> Void)? = nil) {
        self.library = library; self.projectID = projectID; self.entry = entry; self.spanish = spanish
        self.appearance = appearance; self.compactFirstHeading = compactFirstHeading
        self.failurePresentation = failurePresentation
        self.failureDiagnosticPresentation = failureDiagnosticPresentation
        self.markdownFeatures = markdownFeatures
        self.onDetectedExtensions = onDetectedExtensions
        self.onPreviewDocumentActivated = onPreviewDocumentActivated
        self.onPreviewDocumentDeactivated = onPreviewDocumentDeactivated
        self.onPreviewDocumentContentWillReload = onPreviewDocumentContentWillReload
#if os(iOS)
        let controller = MarkdownPreviewController()
        controller.onDetectedExtensions = { source, extensions in
            onDetectedExtensions?(entry.path, source, extensions)
        }
        _previewController = StateObject(wrappedValue: controller)
#endif
    }
    private var project: CachedRemoteProject? { library.projects.first { $0.id == projectID } }
    private var currentEntry: RemoteFileEntry? { project?.catalogue.files.first { $0.path == entry.path } }
    private var request: RemoteDocumentPreviewRequest {
        .init(projectID: projectID, path: entry.path, catalogue: project?.catalogue)
    }
    private var fileExtension: String { (entry.path as NSString).pathExtension.lowercased() }
    private var file: CorpusFile? { presentation.content(for: request) }
    private var isPackage: Bool { fileExtension == DirectReadCapability.packageExtension }
    private var package: LeonardoPackageTransport.ReadOnlyContent? { presentation.packageContent(for: request) }
    private var documentText: String? {
        if isPackage { return package?.source }
        guard let file else { return nil }
        return String(data: file.content, encoding: .utf8)
    }
    private var documentBaseURL: URL {
        isPackage ? virtualRoot : virtualRoot.appendingPathComponent(entry.path).deletingLastPathComponent()
    }
    private var failure: String? { presentation.error(for: request) }
    private var previewConfiguration: MarkdownPreviewConfiguration {
        let features = markdownFeatures ?? MarkdownFeatures(mermaidEnabled: true, mathEnabled: true)
        var value = MarkdownPreviewConfiguration(allowsMermaid: features.mermaidEnabled,
            allowsMath: features.mathEnabled, allowsVegaLite: features.vegaLiteEnabled,
            allowsCitations: features.citationsEnabled,
            allowsMarkdownExtensions: features.markdownExtensionsEnabled,
            externalLinkPolicy: .callbackOnly, appearance: appearance, localAssetRoot: virtualRoot,
            memoryAssets: presentation.rendererAssets(for: request), allowsRemoteImages: false)
        value.allowsLeonardoFormat = Self.leonardoFormatExtensions.contains(fileExtension)
        value.compactFirstHeading = compactFirstHeading
        return value
    }
    private var extensionDetectionController: MarkdownPreviewController? {
#if os(iOS)
        previewController
#else
        nil
#endif
    }
    private func t(_ en: String, _ es: String) -> String { spanish ? es : en }
    public var body: some View {
        VStack(spacing: 0) {
            if project != nil, currentEntry != nil, let failure {
                VStack(alignment: .leading, spacing: 8) {
                    if presentation.showsRetainedCopy(for: request) {
                        Text(t("Showing a previously downloaded copy. The latest version could not be downloaded.",
                               "Se muestra una copia descargada anteriormente. No se pudo descargar la versión actual."))
                    }
                    Text(failure).accessibilityIdentifier("remote-download-inline-error")
                    Button(t("Retry", "Reintentar")) { Task { await load() } }
                }.padding().frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("remote-download-warning")
            }
            if let progress = SyncTransfers.shared.progress(for: DownloadLibrary.key(id: projectID, path: entry.path)) {
                SyncTransferProgressView(spanish: spanish, remoteProgress: progress).padding()
            }
            content
        }.navigationTitle((entry.path as NSString).lastPathComponent)
        .toolbar { Button(source ? t("Show document", "Ver documento") : t("Show source", "Ver texto")) { source.toggle() } }
        .onAppear { onPreviewDocumentActivated?(entry.path) }
        .onDisappear { onPreviewDocumentDeactivated?(entry.path) }
        .task(id: request) { await load() }
        .navigationDestination(item: $linked) { target in
            linkedPreview(for: target)
        }
    }

    func linkedPreview(for target: RemoteFileEntry) -> Self {
        Self(library: library, projectID: projectID, entry: target, spanish: spanish,
             appearance: appearance, compactFirstHeading: compactFirstHeading,
             failurePresentation: failurePresentation,
             failureDiagnosticPresentation: failureDiagnosticPresentation,
             markdownFeatures: markdownFeatures,
             onDetectedExtensions: onDetectedExtensions,
             onPreviewDocumentActivated: onPreviewDocumentActivated,
             onPreviewDocumentDeactivated: onPreviewDocumentDeactivated,
             onPreviewDocumentContentWillReload: onPreviewDocumentContentWillReload)
    }

    @ViewBuilder private var content: some View {
        Group {
            if project == nil { Text(t("Access removed", "Acceso retirado")) }
            else if currentEntry == nil { Text(t("Document no longer available", "Documento ya no disponible")) }
            else if let text = documentText, Self.previewableDocumentExtensions.contains(fileExtension) {
                if source || fileExtension == "txt" {
                    ScrollView { Text(text).font(.system(.body, design: .monospaced)).textSelection(.enabled).padding() }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        if let declaration = guidedSigningDeclaration(in: text) {
                            LeonardoGuidedSigningReadOnlyBanner(declaration: declaration, spanish: spanish)
                        }
                        MarkdownPreview(content: text, baseURL: documentBaseURL,
                            configuration: previewConfiguration,
                            controller: extensionDetectionController,
                            onLinkActivation: followLink)
                    }
                }
            } else if file != nil && !isPackage { Text(t("File downloaded", "Archivo descargado")) }
            else if failure == nil && SyncTransfers.shared.progress(for: DownloadLibrary.key(id: projectID, path: entry.path)) == nil {
                openingIndicator
            }
        }
    }

    @ViewBuilder private var openingIndicator: some View {
#if os(iOS)
        if Self.previewableDocumentExtensions.contains(fileExtension) {
            LeonardoOpeningIndicator(t("Opening document…", "Abriendo documento…"), size: 36)
                .id(request)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView(t("Downloading…", "Descargando…"))
        }
#else
        ProgressView(t("Downloading…", "Descargando…"))
#endif
    }

    private func load() async {
        onPreviewDocumentContentWillReload?(entry.path)
        let ticket = presentation.begin(request)
        guard let expectedCatalogue = project?.catalogue, currentEntry != nil else { return }
        do {
            let value = try await library.openResult(id: projectID, path: entry.path,
                                                     presentation: failurePresentation,
                                                     diagnosticPresentation: failureDiagnosticPresentation)
            guard !Task.isCancelled, self.project?.catalogue == expectedCatalogue, currentEntry != nil else { return }
            if isPackage {
                let content = try await Task.detached {
                    try LeonardoPackageTransport.readOnlyContent(value.file.content)
                }.value
                guard !Task.isCancelled, self.project?.catalogue == expectedCatalogue, currentEntry != nil else { return }
                presentation.receive(value, ticket: ticket)
                presentation.receivePackage(content, ticket: ticket)
                return
            }
            presentation.receive(value, ticket: ticket)
            // The canonical Markdown renderer resolves local image requests only from memory.
            // Fetch only referenced, authorized image entries, never the complete corpus.
            if let text = String(data: value.file.content, encoding: .utf8), let project {
                for path in RemoteDocumentResources.imagePaths(in: text, documentPath: entry.path, catalogue: project.catalogue) {
                    do {
                        let image = try await library.openResult(id: projectID, path: path,
                                                                presentation: failurePresentation,
                                                                diagnosticPresentation: failureDiagnosticPresentation)
                        guard !Task.isCancelled, self.project?.catalogue == expectedCatalogue else { return }
                        presentation.receiveImage(image.file.content, path: path, ticket: ticket)
                        if let failure = image.updateFailure {
                            let message = image.updateFailureCause?.displayMessage(using: failurePresentation)
                                ?? (failurePresentation == nil ? path + ": " + failure : failure)
                            presentation.fail(message, ticket: ticket)
                        }
                    }
                    catch {
                        guard !Task.isCancelled, self.project?.catalogue == expectedCatalogue else { return }
                        presentation.fail(presentFailure(error, path: path), ticket: ticket)
                    }
                }
            }
        } catch {
            guard !Task.isCancelled, self.project?.catalogue == expectedCatalogue else { return }
            presentation.fail(presentFailure(error, path: entry.path), ticket: ticket)
        }
    }

    private func presentFailure(_ error: Error, path: String) -> String {
        if let failure = error as? RemoteDownloadFailure {
            return failure.displayMessage(using: failurePresentation)
        }
        if isPackage, error is LeonardoPackageError, let failureDiagnosticPresentation {
            return failureDiagnosticPresentation(error, UUID(), true)
        }
        if let failurePresentation { return failurePresentation(error) }
        if let recorded = library.failures[DownloadLibrary.key(id: projectID, path: path)] { return recorded }
        return error.localizedDescription
    }

    private func guidedSigningDeclaration(in text: String) -> LeonardoSigningDeclaration? {
        guard let document = try? LeonardoFormatParser.parse(text),
              document.metadata.formatVersion >= LeonardoFormat.signingVersion else { return nil }
        return document.metadata.document.signing
    }

    private func followLink(_ url: URL) {
        guard !isPackage, let path = RemoteDocumentResources.path(url: url, virtualRoot: virtualRoot),
              let entry = project?.catalogue.files.first(where: { $0.path == path }),
              Self.previewableDocumentExtensions.contains((path as NSString).pathExtension.lowercased()) else { return }
        linked = entry
    }
}

/// Shared by remote and offline Little Leonardo readers. It is deliberately a
/// presentation-only notice: the mobile reader never receives the desktop
/// signing coordinator or any form-editing capability.
public struct LeonardoGuidedSigningReadOnlyBanner: View {
    private let declaration: LeonardoSigningDeclaration
    private let spanish: Bool

    public init(declaration: LeonardoSigningDeclaration, spanish: Bool) {
        self.declaration = declaration
        self.spanish = spanish
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(spanish ? "Firma guiada · vista de solo lectura" : "Guided signing · read-only preview",
                  systemImage: "signature")
                .font(.headline)
            Text(spanish
                 ? "Los puestos de firma se revisan y autorizan en el documento de escritorio. Esta vista móvil nunca concede edición ni acceso para firmar."
                 : "Signing positions are reviewed and authorized on the desktop document. This mobile view never grants form editing or signing access.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(declaration.positions.map(\.label).joined(separator: ", "))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.08))
        .accessibilityIdentifier("guided-signing-read-only-banner")
    }
}
