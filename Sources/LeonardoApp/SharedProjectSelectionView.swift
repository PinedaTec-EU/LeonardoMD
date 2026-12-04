import SwiftUI
import LeonardoSync
import LeonardoCore

struct SharedProjectSelectionView: View {
    let root: URL
    let controller: DesktopSyncController
    private let editing: MobileSharedProject?
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SharedProjectPolicyDraft
    @State private var items: Set<ProjectPolicyItem> = []
    @State private var selected = ProjectPolicyItem.root
    @State private var loading = true
    @State private var scanFailed = false
    @State private var saving = false
    @State private var error: String?

    init(root: URL, controller: DesktopSyncController, selection: CorpusSelection? = nil,
         editing: MobileSharedProject? = nil) {
        self.root = root
        self.controller = controller
        self.editing = editing
        _draft = State(initialValue: SharedProjectPolicyDraft(selection: selection, editing: editing))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ProjectIdentityLabel(name: root.lastPathComponent,
                                 identity: DesktopProjectPresentation.resolve(root, sharing: controller).identity)
                .font(.title2.bold())
            ProjectPolicyBrowser(projectName: root.lastPathComponent, columnTitle: L10n.text("Sharing access"),
                                 items: draft.itemsIncludingSavedRules(items), selected: $selected, status: accessStatus) {
                if selected != .root && !items.contains(selected) {
                    Text(L10n.text("This item is missing from the project."))
                        .font(.caption).foregroundStyle(.secondary)
                    if draft.configuredItems.contains(selected) {
                        Button(L10n.text("Remove saved rule")) { draft.removeRules(for: selected) }
                    }
                } else {
                    inspector
                }
            } treeAccessory: {
                if loading { ProgressView().controlSize(.small).accessibilityLabel(L10n.text("Loading project items")) }
            }
            .disabled(loading || scanFailed || saving)
            Divider()
            HStack {
                Text(error ?? L10n.text("These permissions apply to connected devices."))
                    .font(.caption).foregroundStyle(error == nil ? Color.secondary : Color.red)
                Spacer()
                Button(L10n.text("Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(saving)
                Button(L10n.text(editing == nil ? "Share selected content" : "Save changes")) {
                    Task { await save() }
                }
                .buttonStyle(PremiumButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
                .disabled(loading || scanFailed || draft.selection == nil || saving || controller.busy)
            }
            .buttonStyle(PremiumButtonStyle())
        }
        .padding(24)
        .frame(width: 780, height: 490)
        .task { await loadItems() }
    }

    private var inspector: some View {
        let parentExcluded = draft.matches(selected, rules: draft.excludedFolders, includeSelf: false)
        let parentShares = draft.matches(selected, rules: draft.folders, includeSelf: false)
        let parentReadOnly = draft.matches(selected, rules: draft.readOnlyFolders, includeSelf: false)
        return VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Sharing permissions")).font(.headline)
            Picker(L10n.text("Sharing permissions"), selection: Binding(
                get: { draft.scope(for: selected) },
                set: { draft.setScope($0, for: selected) }
            )) {
                Text(L10n.text(selected == .root ? "Selected items only" : "Inherit from folder"))
                    .tag(SharedProjectPolicyDraft.Scope.inherit)
                Text(L10n.text(selected == .root ? "Share entire project" : "Share item")).tag(SharedProjectPolicyDraft.Scope.shared)
                if selected.isFolder && selected != .root {
                    Text(L10n.text("Exclude folder")).tag(SharedProjectPolicyDraft.Scope.excluded)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .disabled(parentExcluded || (!selected.isFolder && parentShares))
            if selected.isFolder {
                Toggle(L10n.text("Read-only"), isOn: Binding(
                    get: { parentReadOnly || draft.readOnlyFolders.contains(selected.path) },
                    set: { enabled in
                        if enabled { draft.readOnlyFolders.insert(selected.path) }
                        else { draft.readOnlyFolders.remove(selected.path) }
                    }
                ))
                .disabled(parentReadOnly || parentExcluded || draft.scope(for: selected) == .excluded)
            }
            Text(L10n.text(parentExcluded ? "Access is blocked by a parent folder."
                           : (!selected.isFolder && parentShares)
                               ? "This file follows its folder’s sharing permissions."
                               : "Changes from eligible Macs still require review."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func accessStatus(_ item: ProjectPolicyItem) -> String {
        if item != .root && !items.contains(item) { return L10n.text("Missing") }
        if draft.isShared(item) {
            return L10n.text(draft.matches(item, rules: draft.readOnlyFolders) ? "Read-only" : "Changes require review")
        }
        return L10n.text(draft.hasSharedDescendants(item) ? "Partially shared" : "Not shared")
    }

    private func loadItems() async {
        let projectRoot = root
        let scan = Task.detached(priority: .userInitiated) { try SharedProjectPolicyDraft.scan(root: projectRoot) }
        defer { loading = false }
        do {
            items = try await withTaskCancellationHandler { try await scan.value } onCancel: { scan.cancel() }
        } catch is CancellationError {
            return
        } catch {
            scanFailed = true
            self.error = L10n.text("Could not load project items.")
        }
    }

    private func save() async {
        guard let selection = draft.selection else { return }
        saving = true
        defer { saving = false }
        if let editing {
            if await controller.editShare(editing, selection: selection) { dismiss() }
            else { error = controller.error ?? L10n.text("Sharing changed. Reopen the sharing editor.") }
        } else {
            await controller.share(root, selection: selection)
            if controller.error == nil { dismiss() }
            else { error = controller.error }
        }
    }
}
