import SwiftUI
import LeonardoCore
import LeonardoSync

struct DesktopLocalSyncInspector: View {
    private struct Item: Hashable {
        let path: String
        let isFolder: Bool
        var name: String { (path as NSString).lastPathComponent }
        var parent: String { (path as NSString).deletingLastPathComponent }
        static let root = Item(path: "", isFolder: true)
    }

    let project: CachedRemoteProject
    let library: DownloadLibrary
    let showNonDocumentFiles: Bool
    let initialPath: String?
    let open: (RemoteFileEntry) -> Void
    let close: () -> Void
    @Environment(\.leonardoAccent) private var accent
    @State private var selected = Item.root
    @State private var expanded: Set<Item> = [.root]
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
            HStack {
                Text(L10n.text("Name")).frame(maxWidth: .infinity, alignment: .leading)
                Text(L10n.text("Availability")).frame(width: 158, alignment: .leading)
                Spacer().frame(width: 238)
            }
            .font(.subheadline.weight(.semibold))
            HStack(alignment: .top, spacing: 16) {
                tree
                Divider()
                inspector.frame(width: 205, alignment: .leading)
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
            expanded.formUnion(folders.filter { initialPath.hasPrefix($0.path + "/") })
        }
        .onChange(of: project.catalogue) { _, _ in
            let current = Set(folders + files + [.root])
            edits = edits.filter { current.contains($0.key) }
            expanded.formIntersection(current)
            if !current.contains(selected) { selected = .root }
        }
    }

    private var tree: some View {
        let children = Dictionary(grouping: folders + files, by: \.parent)
        return VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    row(.root, depth: 0)
                    if expanded.contains(.root) {
                        rows(parent: "", depth: 1, children: children)
                    }
                }
            }
            .background(.quaternary.opacity(0.15), in: .rect(cornerRadius: 8))
            if !showNonDocumentFiles && files.count != project.catalogue.files.count && !includesAllFiles {
                Button(L10n.text("Show non-document files")) { includesAllFiles = true }
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func rows(parent: String, depth: Int, children: [String: [Item]]) -> AnyView {
        AnyView(ForEach(children[parent] ?? [], id: \.self) { item in
            row(item, depth: depth)
            if item.isFolder && expanded.contains(item) {
                rows(parent: item.path, depth: depth + 1, children: children)
            }
        })
    }

    private func row(_ item: Item, depth: Int) -> some View {
        HStack(spacing: 6) {
            if item.isFolder {
                Button {
                    if expanded.remove(item) == nil { expanded.insert(item) }
                } label: {
                    Image(systemName: expanded.contains(item) ? "chevron.down" : "chevron.right")
                        .frame(width: 16)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.text(expanded.contains(item) ? "Collapse folder" : "Expand folder"))
            } else {
                Spacer().frame(width: 16)
            }
            Button { selected = item } label: {
                HStack {
                    Label(item == .root ? project.descriptor.name : item.name,
                          systemImage: item.isFolder ? "folder" : "doc")
                        .lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(availability(item)).font(.caption).foregroundStyle(.secondary)
                        .frame(width: 158, alignment: .leading)
                }
                .frame(minHeight: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected == item ? .isSelected : [])
        }
        .padding(.leading, CGFloat(depth) * 12 + 6)
        .padding(.trailing, 6)
        .background(selected == item ? accent.opacity(0.15) : .clear, in: .rect(cornerRadius: 5))
    }

    private func availability(_ item: Item) -> String {
        if item.isFolder {
            let prefix = item.path.isEmpty ? "" : item.path + "/"
            let entries = project.catalogue.files.filter { $0.path.hasPrefix(prefix) }
            let available = entries.filter(project.isAvailableOffline).count
            let excluded = entries.filter { project.effectivePolicy($0.path) == .excluded }.count
            if !entries.isEmpty && excluded == entries.count { return L10n.text("Excluded on this Mac") }
            if available > 0 { return "\(available)/\(entries.count) " + L10n.text("Available offline") }
            if excluded > 0 { return L10n.text("Some items excluded") }
        } else if let file = project.catalogue.files.first(where: { $0.path == item.path }) {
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

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(selected == .root ? project.descriptor.name : selected.name,
                  systemImage: selected.isFolder ? "folder" : "doc")
                .font(.headline)
            if !selected.parent.isEmpty {
                Text(selected.parent).font(.caption).foregroundStyle(.secondary)
            }
            Divider()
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
