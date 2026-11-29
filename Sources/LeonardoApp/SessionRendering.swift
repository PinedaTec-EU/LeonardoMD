import AppKit
import SwiftUI
import LeonardoCore
import LeonardoRender

extension AppSession {
    var preview: some View {
        let previewDocumentURL = documentURL
        let previewSource = content
        renderer.onDetectedExtensions = { [weak self] source, used in
            guard let self, self.documentURL == previewDocumentURL, self.content == source, !self.stopped else { return }
            self.extensionRecommendations.detectedSource = source
            self.extensionRecommendations.detected = Set(used.compactMap(BuiltInExtension.init(rawValue:)))
        }
        renderer.onTableResize = { [weak self] expected, resize in
            guard let self, self.documentURL == previewDocumentURL else { return false }
            return await self.resizePreviewTable(expected: expected, resize: resize)
        }
        renderer.onRejectedTableResize = { [weak self] in
            self?.recordRejectedClosePreviewAction()
        }
        renderer.onEdit = { [weak self] expected, replacement in
            guard let self, self.documentURL == previewDocumentURL else { return false }
            return self.editPreviewDocument(expected: expected, replacement: replacement)
        }
        renderer.onFormEdit = { [weak self] expected, changes in
            guard let self, self.documentURL == previewDocumentURL else { return nil }
            return self.updatePreviewLeonardoFields(expected: expected, changes: changes)
        }
        renderer.onRubricLayout = { [weak self] expected, edit in
            guard let self, self.documentURL == previewDocumentURL else { return false }
            return self.applyRubricLayout(expected: expected, edit: edit)
        }
        renderer.onObjectAction = { [weak self] expected, object, remove, fieldID in
            guard let self else { return false }
            return self.applyPreviewObjectAction(expected: expected, object: object, remove: remove,
                                                 fieldID: fieldID, documentURL: previewDocumentURL)
        }
        renderer.onRejectedObjectAction = { [weak self] in
            self?.recordRejectedClosePreviewAction()
        }
        renderer.onGraphicSelection = { [weak self] expected, id, inspect in
            guard let self, self.documentURL == previewDocumentURL else { return }
            self.receiveGraphicSelection(expected: expected, id: id, inspect: inspect)
        }
        renderer.onFieldHelp = { [weak self] fieldID in
            guard let self, self.documentURL == previewDocumentURL else { return }
            self.showLeonardoFieldHelp(fieldID)
        }
        return MarkdownPreview(
            content: content,
            baseURL: documentURL?.deletingLastPathComponent(),
            configuration: renderConfiguration,
            controller: renderer,
            onLinkActivation: { url in Task { await self.followPreviewLink(GuidePracticeRequest(destination: url, document: previewDocumentURL, source: previewSource)) } },
            onScrollProgress: { fraction in
                if self.mode == .split { self.editorScroll = fraction }
            },
            onTagActivation: { self.search(tag: $0) }
        )
        .id(documentURL)
    }
    func search(tag: String) {
        guard !stopped, projectURL != nil else { return }
        focus = false
        searchQuery = ProjectSearchQuery.query(forTag: tag)
        scheduleSearch()
    }
    var renderConfiguration: MarkdownPreviewConfiguration {
        let tokens = resolved.paperEffect == .white && darkPalette ? PaletteCatalog.paperWhite.tokens : palette.tokens
        let effect: LeonardoRender.PaperEffect
        switch resolved.paperEffect {
        case .white, .solid: effect = .plain
        case .ruled: effect = .ruled
        case .grid: effect = .grid
        case .microgrid: effect = .microgrid
        case .parchment: effect = .parchment
        }
        let background = resolved.paperEffect == .white ? "#F8F8F5" : tokens.surface
        let localAssetRoot: URL?
        switch documentStorage {
        case .package, .extracted:
            localAssetRoot = packageWorkspace?.directoryURL
        case .localFile:
            localAssetRoot = projectURL
        }
        var configuration = MarkdownPreviewConfiguration(
            allowsMermaid: features.mermaidEnabled,
            allowsMath: features.mathEnabled,
            allowsVegaLite: features.vegaLiteEnabled,
            allowsCitations: features.citationsEnabled,
            allowsMarkdownExtensions: features.markdownExtensionsEnabled,
            frontMatter: showFrontmatter ? .metadata : .hidden,
            externalLinkPolicy: .callbackOnly,
            appearance: MarkdownAppearance(backgroundHex: background, textHex: tokens.text, headingHex: tokens.heading, accentHex: tokens.accent, codeBackgroundHex: tokens.codeBackground, paperEffect: effect),
            localAssetRoot: localAssetRoot
        )
        configuration.allowsLeonardoFormat = documentKind.isLeonardo
        // Form filling is a separate interaction channel. A protected MDLR
        // remains writable through its declared fields while source editing
        // stays locked behind the toolbar padlock.
        // Keep renderer-side state available until the final close snapshot ends.
        // Once it ends, disable new Preview actions while the session remains closing.
        let acceptsCloseSnapshot = !isClosing || isClosePreviewSyncPending
        configuration.allowsEditing = acceptsCloseSnapshot && canEditDocumentIgnoringClose && mode != .fill
        configuration.allowsFormFilling = acceptsCloseSnapshot && canFillLeonardoFormIgnoringClose
        configuration.selectedGraphicID = selectedGraphic?.id
        configuration.formLabels = TranslationCatalog.catalogs[LanguageSettings.shared.language] ?? [:]
        if isGuidedSigningDocument, let document = leonardoDocument {
            if document.metadata.document.signing != nil || guidedSigningSession != nil {
                configuration.allowsRemoteImages = false
                configuration.allowedLocalImageFiles = Set(
                    ((try? guidedSigningResourceURLs(in: document)) ?? []).map { $0.url }
                )
            }
            configuration.guidedSigningFieldIDs = document.metadata.fields.compactMap { fieldID, field in
                field.type == .rubric && field.signerPosition != nil ? fieldID : nil
            }.sorted()
            configuration.guidedSigningRubricOverlays = guidedSigningRubricOverlays()
        }
        return configuration
    }

    /// Only a position whose detached signature currently verifies against the
    /// loaded document, resources, chain and trust registry may paint its
    /// sidecar rubrics. Partial review stays visibly pending and the editable
    /// document remains byte-for-byte unchanged.
    private func guidedSigningRubricOverlays() -> [String: LeonardoRubric] {
        guard guidedSigningReady, !guidedSigningLoading, !externalConflict,
              !guidedSigningSnapshotChanged, guidedSigningError == nil,
              let document = leonardoDocument,
              let current = guidedSigningSession,
              current.documentID == document.metadata.document.id,
              current.declaration == document.metadata.document.signing else { return [:] }
        var overlays: [String: LeonardoRubric] = [:]
        for (positionID, progress) in current.positions
            where progress.state == .signed && progress.signature != nil
                && guidedSigningVerification[positionID] == .valid {
            for location in progress.locations {
                overlays["\(location.fieldID)#\(location.occurrence)"] = location.rubric
            }
        }
        return overlays
    }
    func followLink(_ url: URL) async {
        guard !stopped else { return }
        if url.isFileURL, let fragment = url.fragment, url.path == documentURL?.path || url.path == documentURL?.deletingLastPathComponent().path {
            renderer.scroll(to: fragment)
            return
        }
        if url.isFileURL, Self.supportedDocumentExtensions.contains(url.pathExtension.lowercased()) {
            await openDocument(url)
        } else if url.isFileURL || confirmExternalLinks {
            // Document-authored local links always require approval before a
            // system handler can run, even when web confirmation is disabled.
            guard pendingExternalURL == nil else { return }
            pendingExternalURL = url
        } else {
            openSystemURL(url)
        }
    }
    func confirmExternalOpening() {
        guard !stopped, let url = pendingExternalURL else { return }
        pendingExternalURL = nil
        openSystemURL(url)
    }
    func cancelExternalOpening() { pendingExternalURL = nil }
    func exportPDF() {
        guard let documentURL else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = documentURL.deletingPathExtension().lastPathComponent + ".pdf"
        presentFilePanel(panel) { [weak self] destination in self?.exportPDF(to: destination, documentURL: documentURL) }
    }
    private func exportPDF(to destination: URL, documentURL: URL) {
        Task {
            guard await flushPreviewEdits(), self.documentURL == documentURL else { return }
            let previousMode = mode
            defer { mode = previousMode }
            do {
                if mode == .edit {
                    mode = .split
                    // Allow SwiftUI to attach the preview before requesting export.
                    for _ in 0..<100 {
                        if renderer.isReady { break }
                        try await Task.sleep(for: .milliseconds(50))
                    }
                }
                if packageWorkspace?.localizedDocument == nil {
                    renderer.update(content: content, baseURL: documentURL.deletingLastPathComponent(), configuration: renderConfiguration)
                }
                let data = try await renderer.exportPDF()
                try await authorizePath(destination, .document)
                try data.write(to: destination, options: [.atomic])
            } catch {
                report(error)
                if let localized = error as? LocalizedError, let message = localized.errorDescription {
                    errorMessage = L10n.text(message)
                }
            }
        }
    }
}
