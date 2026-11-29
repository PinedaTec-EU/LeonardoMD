import SwiftUI
import LeonardoSync
import LeonardoCore

struct SharedProjectSelectionView: View {
    let root: URL
    let controller: DesktopSyncController
    @Environment(\.dismiss) private var dismiss
    @State private var folders: [String] = []
    @State private var documents: [String] = []
    @State private var excludedFolders: [String] = []
    @State private var readOnlyFolders: [String] = []
    @State private var error: String?
    private let editing: MobileSharedProject?

    private enum Choice { case content, exclusion, readOnly }

    init(root: URL, controller: DesktopSyncController, selection: CorpusSelection? = nil,
         editing: MobileSharedProject? = nil) {
        self.root = root
        self.controller = controller
        self.editing = editing
        _folders = State(initialValue: editing?.folders ?? selection?.folders ?? [])
        _documents = State(initialValue: editing?.documents ?? selection?.documents ?? [])
        _excludedFolders = State(initialValue: editing?.excludedFolders ?? selection?.excludedFolders ?? [])
        _readOnlyFolders = State(initialValue: editing?.readOnlyFolders ?? selection?.readOnlyFolders ?? [])
    }

    private var selection: CorpusSelection? {
        try? CorpusSelection(folders: folders, documents: documents,
                             excludedFolders: excludedFolders, readOnlyFolders: readOnlyFolders)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.text(editing == nil ? "Select shared content" : "Edit sharing")).font(.title2)
            ProjectIdentityLabel(name: root.lastPathComponent,
                                 identity: DesktopProjectPresentation.resolve(root, sharing: controller).identity)
            HStack {
                Button(L10n.text("Choose folders and documents")) { choose(.content) }
                Button(L10n.text("Entire project")) { folders = [""]; documents = [] }
            }
            HStack {
                Button(L10n.text("Exclude folder")) { choose(.exclusion) }
                Button(L10n.text("Make folder read-only")) { choose(.readOnly) }
                Toggle(L10n.text("Project read-only"), isOn: Binding(
                    get: { readOnlyFolders.contains("") },
                    set: { value in
                        if value { readOnlyFolders.append("") }
                        else { readOnlyFolders.removeAll { $0.isEmpty } }
                    }))
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(folders, id: \.self) { folder in
                        HStack {
                            Label(folder.isEmpty ? L10n.text("Entire project") : folder,
                                  systemImage: folder.isEmpty ? ProjectIdentity.projectSymbolName : "folder")
                                .lineLimit(1).truncationMode(.middle).help(folder)
                            Spacer()
                            Button(L10n.text("Remove")) { folders.removeAll { $0 == folder } }
                        }
                        Divider()
                    }
                    ForEach(documents, id: \.self) { path in
                        HStack {
                            Label(path, systemImage: "doc").lineLimit(1).truncationMode(.middle).help(path)
                            Spacer()
                            Button(L10n.text("Remove")) { documents.removeAll { $0 == path } }
                        }
                        Divider()
                    }
                    folderRules(excludedFolders, title: "Excluded folders") { path in
                        excludedFolders.removeAll { $0 == path }
                    }
                    folderRules(readOnlyFolders.filter { !$0.isEmpty }, title: "Read-only folders") { path in
                        readOnlyFolders.removeAll { $0 == path }
                    }
                }.padding(8)
            }.frame(minHeight: 160)
            if let error { Text(error).foregroundStyle(.red) }
            HStack {
                Button(L10n.text("Cancel")) { dismiss() }
                Spacer()
                Button(L10n.text(editing == nil ? "Share selected content" : "Save changes")) {
                    guard let selection else { return }
                    Task {
                        if let editing {
                            if await controller.editShare(editing, selection: selection) { dismiss() }
                            else { error = controller.error ?? L10n.text("Sharing changed. Reopen the sharing editor.") }
                        } else {
                            await controller.share(root, selection: selection)
                            if controller.error == nil { dismiss() }
                        }
                    }
                }.disabled(selection == nil || controller.busy)
            }
        }.padding(24).frame(width: 540).background(.background).buttonStyle(PremiumButtonStyle())
    }

    @ViewBuilder
    private func folderRules(_ folders: [String], title: String, remove: @escaping (String) -> Void) -> some View {
        if !folders.isEmpty {
            Text(L10n.text(title)).font(.headline)
            ForEach(folders, id: \.self) { path in
                HStack {
                    Label(path, systemImage: "folder").lineLimit(1).truncationMode(.middle).help(path)
                    Spacer()
                    Button(L10n.text("Remove")) { remove(path) }
                }
                Divider()
            }
        }
    }

    private func choose(_ choice: Choice) {
        let normalizedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        let panel = NSOpenPanel()
        panel.directoryURL = normalizedRoot
        panel.canChooseDirectories = true
        panel.canChooseFiles = choice == .content
        panel.allowsMultipleSelection = true
        presentFilePanel(panel) { _ in
            do {
                var nextFolders = folders, nextDocuments = documents
                var nextExcluded = excludedFolders, nextReadOnly = readOnlyFolders
                for url in panel.urls {
                    let normalized = url.standardizedFileURL
                    let rootComponents = normalizedRoot.pathComponents
                    guard normalized.pathComponents.starts(with: rootComponents) else { throw SyncError.outsideScope }
                    let path = normalized.pathComponents.dropFirst(rootComponents.count).joined(separator: "/")
                    let metadata = try FileManager.default.attributesOfItem(atPath: normalized.path)
                    guard metadata[.type] as? FileAttributeType != .typeSymbolicLink else { throw SyncError.invalidPath }
                    let scope = try CorpusScope(folder: "")
                    if metadata[.type] as? FileAttributeType == .typeDirectory {
                        _ = try scope.fileURL(for: path.isEmpty ? "selection.md" : path + "/selection.md", under: normalizedRoot)
                        switch choice {
                        case .content: nextFolders.append(path)
                        case .exclusion: nextExcluded.append(path)
                        case .readOnly: nextReadOnly.append(path)
                        }
                    } else {
                        _ = try scope.fileURL(for: path, under: normalizedRoot)
                        nextDocuments.append(path)
                    }
                }
                let next = try CorpusSelection(folders: nextFolders, documents: nextDocuments,
                                               excludedFolders: nextExcluded, readOnlyFolders: nextReadOnly)
                folders = next.folders; documents = next.documents
                excludedFolders = next.excludedFolders; readOnlyFolders = next.readOnlyFolders; error = nil
            } catch {
                switch error as? SyncError {
                case .outsideScope: self.error = L10n.text("Select content inside the current project.")
                case .excludedFile: self.error = L10n.text("Select Markdown, text or image files outside generated folders.")
                case .invalidPath: self.error = L10n.text("Select regular folders and documents without symbolic links.")
                case .sizeLimitExceeded: self.error = L10n.text("Too many selected folders or documents.")
                default: self.error = error.localizedDescription
                }
            }
        }
    }
}
