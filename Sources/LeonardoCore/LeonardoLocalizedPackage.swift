import Foundation

/// Readable language variants and resources from one validated MDLZ.
public struct LeonardoLocalizedPackage: Equatable, Sendable {
    public let principalLanguage: String
    public let sources: [String: String]
    public let assets: [String: Data]

    public var languages: [String] {
        [principalLanguage] + sources.keys.filter { $0 != principalLanguage }.sorted()
    }

    public func preferredLanguage(for preferences: [String]) -> String {
        for preference in preferences {
            var components = preference.lowercased().replacingOccurrences(of: "_", with: "-").split(separator: "-")
            while !components.isEmpty {
                let candidate = components.joined(separator: "-")
                if sources[candidate] != nil { return candidate }
                components.removeLast()
            }
        }
        return principalLanguage
    }

    static func isLanguageTag(_ tag: String) -> Bool {
        tag.range(of: #"^[A-Za-z]{2,8}(?:-[A-Za-z0-9]{1,8})*$"#, options: .regularExpression) == tag.startIndex..<tag.endIndex
    }

    static func isReadingDocument(_ metadata: LeonardoMetadata) -> Bool {
        metadata.document.kind == .document && metadata.document.signing == nil
            && metadata.fields.isEmpty && metadata.values.isEmpty
    }
}
