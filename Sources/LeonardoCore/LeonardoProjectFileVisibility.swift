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

    public static func shouldShowFile(
        at path: String,
        showNonDocumentFiles: Bool,
        on surface: Surface = .macOS
    ) -> Bool {
        showNonDocumentFiles || isSupportedDocumentExtension((path as NSString).pathExtension, on: surface)
    }
}
