import AppKit
import LeonardoCore
import SwiftUI

struct UnavailableDocument: Identifiable, Equatable {
    let url: URL
    var id: URL { url }

    @MainActor static func from(_ error: Error, sourceURL: URL) -> Self? {
        let failure = error as NSError
        guard failure.domain == NSCocoaErrorDomain,
              [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(failure.code) else { return nil }
        guard let url = (failure.userInfo[NSURLErrorKey] as? URL)
                ?? (failure.userInfo[NSFilePathErrorKey] as? String).map({ URL(fileURLWithPath: $0) }),
              url.isFileURL,
              AppSession.supportedDocumentExtensions.contains(sourceURL.pathExtension.lowercased()),
              ProcessFileLock.canonicalURL(url) == ProcessFileLock.canonicalURL(sourceURL) else { return nil }
        return Self(url: sourceURL)
    }

    var availableFolder: URL? {
        let folder = url.deletingLastPathComponent()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
        return folder
    }
}

struct UnavailableDocumentAlert: View {
    let document: UnavailableDocument
    @Environment(\.dismiss) private var dismiss
    @State private var pathCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                UnavailableDocumentIcon()

                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.text("File not found"))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(document.url.lastPathComponent)
                        .fontWeight(.medium)
                        .textSelection(.enabled)
                    Text(L10n.text("The file is no longer in its original location. It may have been moved or deleted."))
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Button(L10n.text(pathCopied ? "Path copied" : "Copy path")) {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pathCopied = pasteboard.setString(document.url.path, forType: .string)
                }
                if document.availableFolder != nil {
                    Button(L10n.text("Open folder in Finder")) {
                        if let folder = document.availableFolder {
                            NSWorkspace.shared.open(folder)
                        }
                    }
                }
                Spacer()
                Button(L10n.text("OK")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct UnavailableDocumentIcon: View {
    @Environment(\.leonardoAccent) private var ink

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                Image(systemName: "document.fill")
                    .foregroundStyle(ink.opacity(0.12))
                Image(systemName: "document")
                    .foregroundStyle(ink)
                if let url = Bundle.module.url(forResource: "WelcomeVitruvian", withExtension: "png"),
                   let sketch = NSImage(contentsOf: url) {
                    Image(nsImage: sketch)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(ink)
                        .frame(width: 23, height: 23)
                        .offset(y: 4)
                }
            }
            .font(.system(size: 43, weight: .light))
            .frame(width: 46, height: 51, alignment: .topLeading)

            Image(systemName: "nosign")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(ink)
                .frame(width: 24, height: 24)
                .background(.background, in: Circle())
        }
        .accessibilityHidden(true)
    }
}
