import AppKit
import LeonardoCore
import SwiftUI

@Observable
final class NewNote {
    enum Format: String, CaseIterable {
        case markdown = "md"
        case leonardo = "mdlf"
    }

    var name: String {
        didSet {
            if let suffix = Self.suffix(name) { format = suffix }
        }
    }
    private(set) var format: Format

    init(_ name: String) {
        self.name = name
        format = Self.suffix(name) ?? .markdown
    }

    private static func suffix(_ name: String) -> Format? {
        Format(rawValue: (name as NSString).pathExtension.lowercased())
    }

    func select(_ choice: Format) {
        format = choice
        let stem = Self.suffix(name) == nil ? name : (name as NSString).deletingPathExtension
        name = stem + "." + choice.rawValue
    }

    var filename: String {
        Self.suffix(name) == nil ? name + "." + format.rawValue : name
    }

    func contents() throws -> String {
        guard format == .leonardo else { return "" }
        let title = (filename as NSString).deletingPathExtension
        return try LeonardoFormatParser.serialize(LeonardoMarkdownMigration.convert("", fallbackTitle: title))
    }
}

private struct NewNoteInput: View {
    @Bindable var note: NewNote
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 12) {
            TextField(L10n.text("Name"), text: $note.name)
                .textFieldStyle(PremiumTextFieldStyle())
                .focused($focused)
                .accessibilityIdentifier("name-input")
            HStack {
                ForEach(NewNote.Format.allCases, id: \.self) { format in
                    let selected = note.format == format
                    Button { note.select(format) } label: {
                        HStack {
                            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                            Text(format == .markdown ? "Markdown (.md)" : "Leonardo (.mdlf)")
                        }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PremiumButtonStyle(selected: selected))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Text(verbatim: note.filename).font(.caption).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle)
        }
        .padding(6)
        .onAppear { focused = true }
    }
}

extension AppSession {
    func promptForNote() async -> NewNote? {
        let note = NewNote(L10n.text("New note filename"))
        let alert = NSAlert()
        alert.messageText = L10n.text("New note…")
        let input = NSHostingView(rootView: NewNoteInput(note: note).modifier(SessionAppearance(session: self)))
        input.frame = NSRect(x: 0, y: 0, width: 380, height: 140)
        alert.accessoryView = input
        alert.addButton(withTitle: L10n.text("Save"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.window.initialFirstResponder = input
        guard await NativeDialog.present(alert, on: presentationWindow) == .alertFirstButtonReturn else { return nil }
        return note
    }
}
