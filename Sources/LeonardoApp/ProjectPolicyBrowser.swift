import SwiftUI

struct ProjectPolicyItem: Hashable {
    let path: String
    let isFolder: Bool
    var name: String { (path as NSString).lastPathComponent }
    var parent: String { (path as NSString).deletingLastPathComponent }
    static let root = ProjectPolicyItem(path: "", isFolder: true)
}


/// Shared presentation for project rules. Each caller supplies its own status and controls.
struct ProjectPolicyBrowser<Inspector: View, Accessory: View>: View {
    let projectName: String
    let columnTitle: String
    let items: [ProjectPolicyItem]
    @Binding var selected: ProjectPolicyItem
    let status: (ProjectPolicyItem) -> String
    @ViewBuilder let inspector: () -> Inspector
    @ViewBuilder let treeAccessory: () -> Accessory
    @Environment(\.leonardoAccent) private var accent
    @State private var expanded: Set<ProjectPolicyItem> = [.root]

    var body: some View {
        let children = Dictionary(grouping: items, by: \.parent)
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(L10n.text("Name")).frame(maxWidth: .infinity, alignment: .leading)
                    Text(columnTitle).frame(width: 158, alignment: .leading)
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 6)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        row(.root, depth: 0)
                        if expanded.contains(.root) {
                            rows(parent: "", depth: 1, children: children)
                        }
                    }
                }
                .background(.quaternary.opacity(0.15), in: .rect(cornerRadius: 8))
                treeAccessory()
            }
            .frame(maxWidth: .infinity)
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                Label(selected == .root ? projectName : selected.name,
                      systemImage: selected.isFolder ? "folder" : "doc")
                    .font(.headline)
                if !selected.parent.isEmpty {
                    Text(selected.parent).font(.caption).foregroundStyle(.secondary)
                }
                Divider()
                inspector()
            }
            .frame(width: 205, alignment: .leading)
            .padding(.top, 22)
        }
        .onChange(of: selected, initial: true) { _, item in
            expanded.formUnion(items.filter { $0.isFolder && item.path.hasPrefix($0.path + "/") })
            if item != .root { expanded.insert(.root) }
        }
        .onChange(of: items) { _, current in
            expanded.formIntersection(Set(current + [.root]))
            if selected != .root && !current.contains(selected) { selected = .root }
        }
    }

    private func rows(parent: String, depth: Int, children: [String: [ProjectPolicyItem]]) -> AnyView {
        AnyView(ForEach(children[parent] ?? [], id: \.self) { item in
            row(item, depth: depth)
            if item.isFolder && expanded.contains(item) {
                rows(parent: item.path, depth: depth + 1, children: children)
            }
        })
    }

    private func row(_ item: ProjectPolicyItem, depth: Int) -> some View {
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
                    Label(item == .root ? projectName : item.name,
                          systemImage: item.isFolder ? "folder" : "doc")
                        .lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(status(item)).font(.caption).foregroundStyle(.secondary)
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

}
