import Foundation
import LeonardoCore
import LeonardoRender
import LeonardoSync

struct RemoteDocumentPreviewRequest: Hashable {
    let projectID: UUID
    let path: String
    let catalogue: RemoteProjectCatalogue?
}

/// A presentation belongs to one catalogue load, including its dependent images.
struct RemoteDocumentPreviewState {
    private static let emptyMemoryAssets = MarkdownMemoryAssets(files: [:])
    private var request: RemoteDocumentPreviewRequest?
    private var generation = UUID()
    private var file: CorpusFile?
    private var package: LeonardoPackageTransport.ReadOnlyContent?
    private var memoryAssets = Self.emptyMemoryAssets
    private var images: [String: Data] = [:]
    private var failure: String?
    private var retainedCopy = false

    mutating func begin(_ request: RemoteDocumentPreviewRequest) -> UUID {
        generation = UUID()
        self.request = request
        file = nil
        package = nil
        images = [:]
        memoryAssets = Self.emptyMemoryAssets
        failure = nil
        retainedCopy = false
        return generation
    }

    mutating func receive(_ file: CorpusFile, ticket: UUID) {
        guard ticket == generation else { return }
        self.file = file
    }

    mutating func receive(_ result: RemoteDownloadResult, ticket: UUID) {
        guard ticket == generation else { return }
        file = result.file
        failure = result.updateFailure
        retainedCopy = result.updateFailure != nil
    }

    mutating func receivePackage(_ content: LeonardoPackageTransport.ReadOnlyContent, ticket: UUID) {
        guard ticket == generation else { return }
        package = content
        memoryAssets = MarkdownMemoryAssets(files: content.assets)
    }

    func packageContent(for current: RemoteDocumentPreviewRequest) -> LeonardoPackageTransport.ReadOnlyContent? {
        current.catalogue != nil && request == current ? package : nil
    }

    func showsRetainedCopy(for current: RemoteDocumentPreviewRequest) -> Bool {
        current.catalogue != nil && request == current && retainedCopy
    }

    mutating func receiveImage(_ data: Data, path: String, ticket: UUID) {
        guard ticket == generation else { return }
        guard request?.catalogue?.files.contains(where: { $0.path == path }) == true,
              images[path] != data else { return }
        images[path] = data
        memoryAssets = MarkdownMemoryAssets(files: images)
    }

    mutating func fail(_ message: String, ticket: UUID) {
        guard ticket == generation else { return }
        failure = message
    }

    func content(for current: RemoteDocumentPreviewRequest) -> CorpusFile? {
        current.catalogue != nil && request == current ? file : nil
    }

    func assets(for current: RemoteDocumentPreviewRequest) -> [String: Data] {
        current.catalogue != nil && request == current ? images : [:]
    }

    func rendererAssets(for current: RemoteDocumentPreviewRequest) -> MarkdownMemoryAssets {
        current.catalogue != nil && request == current ? memoryAssets : Self.emptyMemoryAssets
    }

    func error(for current: RemoteDocumentPreviewRequest) -> String? {
        current.catalogue != nil && request == current ? failure : nil
    }
}
