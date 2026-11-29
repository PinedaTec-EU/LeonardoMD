import Foundation
import LeonardoCore
import SwiftUI

/// The language selection is local to this reading session.
@MainActor
public struct LeonardoLocalizedPackageReader: View {
    private let document: LeonardoLocalizedPackage
    private let label: String
    private let displayLocale: Locale
    private let controller: MarkdownPreviewController?
    private let configuration: MarkdownPreviewConfiguration
    @State private var language: String

    public init(document: LeonardoLocalizedPackage, label: String, displayLocale: Locale,
                configuration: MarkdownPreviewConfiguration, controller: MarkdownPreviewController? = nil) {
        self.document = document
        self.label = label
        self.displayLocale = displayLocale
        self.controller = controller
        let root = URL(fileURLWithPath: "/LeonardoPackage", isDirectory: true)
        var configuration = configuration
        configuration.allowsLeonardoFormat = true
        configuration.allowsEditing = false
        configuration.allowsFormFilling = false
        configuration.localAssetRoot = root
        configuration.memoryAssets = MarkdownMemoryAssets(files: document.assets)
        configuration.externalLinkPolicy = .blocked
        self.configuration = configuration
        _language = State(initialValue: document.preferredLanguage(for: Locale.preferredLanguages))
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker(label, selection: $language) {
                    ForEach(document.languages, id: \.self) { tag in
                        Text(displayLocale.localizedString(forIdentifier: tag) ?? tag).tag(tag)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("document-language")
                Spacer()
            }
            .padding(8)
            Divider()
            MarkdownPreview(
                content: document.sources[language] ?? document.sources[document.principalLanguage] ?? "",
                baseURL: configuration.localAssetRoot,
                configuration: configuration,
                controller: controller
            )
        }
    }
}
