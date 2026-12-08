import Foundation

/// Shared file-list policy for the formats Leonardo can present as documents.
public enum LeonardoProjectFileVisibility {
    public enum Surface: Hashable, Sendable {
        case macOS
        case littleLeonardo
    }

    public static let showNonDocumentFilesPreferenceKey = "showNonDocumentFiles"

    private static let documentExtensions: Set<String> = [
        "md", "markdown", "txt", "mdlf", "mdlr", "mdlz"
    ]
    public static func isSupportedDocumentExtension(_ fileExtension: String, on _: Surface = .macOS) -> Bool {
        documentExtensions.contains(fileExtension.lowercased())
    }

    public static func symbol(forFileExtension fileExtension: String) -> String {
        switch fileExtension.lowercased() {
        case "md", "markdown", "txt": "doc.text"
        case "mdlf": "doc.richtext"
        case "mdlr": "doc.text.magnifyingglass"
        case "mdlz": "archivebox"
        case "png", "jpg", "jpeg", "svg", "gif", "webp": "photo"
        default: "doc"
        }
    }

    public static func shouldShowFile(
        at path: String,
        showNonDocumentFiles: Bool,
        on surface: Surface = .macOS
    ) -> Bool {
        showNonDocumentFiles || isSupportedDocumentExtension((path as NSString).pathExtension, on: surface)
    }
}
