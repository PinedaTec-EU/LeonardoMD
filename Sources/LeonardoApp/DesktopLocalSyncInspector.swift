import SwiftUI
import LeonardoCore
import LeonardoSync

struct DesktopLocalSyncInspector: View {
    private typealias Item = ProjectPolicyItem

    let project: CachedRemoteProject
    let library: DownloadLibrary
    let showNonDocumentFiles: Bool
    let initialPath: String?
    let open: (RemoteFileEntry) -> Void
    let close: () -> Void
    @State private var selected = Item.root
    @State private var edits: [Item: LocalSyncPolicy] = [:]
    @State private var applying = false
    @State private var failure: String?
    @State private var includesAllFiles = false

    private var folders: [Item] { project.catalogue.folders.map { Item(path: $0, isFolder: true) } }
    private var files: [Item] {
        project.catalogue.files.filter {
            LeonardoProjectFileVisibility.shouldShowFile(at: $0.path, showNonDocumentFiles: showNonDocumentFiles || includesAllFiles, on: .macOS)
        }.map { Item(path: $0.path, isFolder: false) }
    }
    private var choice: Binding<LocalSyncPolicy> {
        Binding(get: { edits[selected] ?? project.explicitPolicy(selected.path, isFolder: selected.isFolder) },
                set: { value in
                    edits[selected] = value == project.explicitPolicy(selected.path, isFolder: selected.isFolder) ? nil : value
                })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProjectPolicyBrowser(projectName: project.descriptor.name, columnTitle: L10n.text("Availability"),
                                 items: folders + files, selected: $selected, status: availability) {
                inspector
            } treeAccessory: {
                if !showNonDocumentFiles && files.count != project.catalogue.files.count && !includesAllFiles {
                    Button(L10n.text("Show non-document files")) { includesAllFiles = true }
                        .controlSize(.small)
                }
            }
            Divider()
            HStack {
                Text(failure ?? L10n.text("Changes apply only on this Mac."))
                    .font(.caption).foregroundStyle(failure == nil ? Color.secondary : Color.red)
                Spacer()
                Button(L10n.text(edits.isEmpty ? "Done" : "Cancel"), action: close)
                    .keyboardShortcut(.cancelAction)
                Button(L10n.text("Apply")) { Task { await apply() } }
                    .buttonStyle(PremiumButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(edits.isEmpty)
            }
            .buttonStyle(PremiumButtonStyle())
        }
        .disabled(applying)
        .onAppear {
            guard let initialPath, let item = files.first(where: { $0.path == initialPath }) else { return }
            selected = item
        }
        .onChange(of: project.catalogue) { _, _ in
            let current = Set(folders + files + [.root])
            edits = edits.filter { current.contains($0.key) }
            if !current.contains(selected) { selected = .root }
        }
    }

    private func availability(_ item: Item) -> String {
        if item.isFolder { return Self.folderAvailability(item.path, project: project) }
        if let file = project.catalogue.files.first(where: { $0.path == item.path }) {
            let key = DownloadLibrary.key(id: project.id, path: file.path)
            if project.effectivePolicy(file.path) == .excluded { return L10n.text("Excluded on this Mac") }
            if library.downloading.contains(key) { return L10n.text("Downloading") }
            if library.failures[key] != nil { return L10n.text("Download failed") }
            if project.isAvailableOffline(file) { return L10n.text("Available offline") }
            if project.keeps(file.path) { return L10n.text("Offline pending") }
            if project.isDownloaded(file) { return L10n.text("Cached") }
        }
        let policy = project.effectivePolicy(item.path, isFolder: item.isFolder)
        switch policy {
        case .offline: return L10n.text("Offline pending")
        case .excluded: return L10n.text("Excluded on this Mac")
        default: return L10n.text("On demand")
        }
    }

    static func folderAvailability(_ path: String, project: CachedRemoteProject) -> String {
        let prefix = path.isEmpty ? "" : path + "/"
        let entries = project.catalogue.files.filter { $0.path.hasPrefix(prefix) }
        if entries.isEmpty {
            switch project.effectivePolicy(path, isFolder: true) {
            case .excluded: return L10n.text("Excluded on this Mac")
            case .offline: return L10n.text("Offline pending")
            default: return L10n.text("On demand")
            }
        }
        let excluded = entries.filter { project.effectivePolicy($0.path) == .excluded }.count
        if excluded == entries.count { return L10n.text("Excluded on this Mac") }
        if excluded > 0 { return L10n.text("Some items excluded") }
        let available = entries.filter(project.isAvailableOffline).count
        if available > 0 { return "\(available)/\(entries.count) " + L10n.text("Available offline") }
        return L10n.text(entries.contains { project.keeps($0.path) } ? "Offline pending" : "On demand")
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Sync on this Mac")).font(.headline)
            Picker(L10n.text("Sync on this Mac"), selection: choice) {
                ForEach(LocalSyncPolicy.allCases, id: \.self) { policy in
                    Text(label(policy)).tag(policy)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Text(L10n.text(selected.isFolder
                           ? "Items inherit this folder’s setting unless they have their own rule."
                           : "Excluded files stay visible in the project."))
                .font(.caption).foregroundStyle(.secondary)
            if let file = project.catalogue.files.first(where: { !selected.isFolder && $0.path == selected.path }) {
                Button(L10n.text("Open")) { open(file) }
                    .disabled(project.effectivePolicy(file.path) == .excluded || !edits.isEmpty)
            }
            Button(L10n.text("Release local space")) {
                let item = selected
                Task { await library.release(id: project.id, path: item.path, isFolder: item.isFolder) }
            }
            .disabled(!project.downloads.keys.contains {
                let matches = selected == .root || (selected.isFolder ? $0.hasPrefix(selected.path + "/") : $0 == selected.path)
                return matches && !project.keeps($0)
            })
        }
    }

    private func label(_ policy: LocalSyncPolicy) -> String {
        switch policy {
        case .inherit: L10n.text(selected == .root ? "Use default" : "Inherit from folder")
        case .offline: L10n.text("Keep offline")
        case .onDemand: L10n.text("Download when opened")
        case .excluded: L10n.text("Do not sync")
        }
    }

    private func apply() async {
        applying = true
        defer { applying = false }
        do {
            let changes = edits.map { item, policy in
                LocalSyncPolicyChange(path: item.path, isFolder: item.isFolder, policy: policy)
            }
            try await library.setLocalSyncPolicies(id: project.id, changes: changes)
            edits.removeAll()
            failure = nil
        } catch {
            failure = L10n.text("Could not save sync settings. Try again.")
        }
    }
}
