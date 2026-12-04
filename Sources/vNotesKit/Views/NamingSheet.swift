import AppKit
import SwiftUI

/// One naming prompt for the whole window: rename a note or folder, create a
/// folder, or add a tag. The sheet is presented once, from `ContentView`.
public struct NamingRequest: Identifiable {
    public enum Kind {
        case renameDocument(NoteDocument)
        case renameNote(URL)
        case renameFolder(NoteFolder)
        case newFolder
        case addTag(NoteDocument)
    }

    public let id = UUID()
    public let kind: Kind
    public let title: String
    public let message: String
    public let placeholder: String
    public let initialValue: String
    public let confirmLabel: String

    public init(kind: Kind,
                title: String,
                message: String,
                placeholder: String,
                initialValue: String,
                confirmLabel: String) {
        self.kind = kind
        self.title = title
        self.message = message
        self.placeholder = placeholder
        self.initialValue = initialValue
        self.confirmLabel = confirmLabel
    }
}

@MainActor
extension NamingRequest {
    public static func rename(_ document: NoteDocument) -> NamingRequest {
        NamingRequest(kind: .renameDocument(document),
                      title: "Rename Note",
                      message: "Rename “\(document.displayTitle)”. The file keeps its extension.",
                      placeholder: "Note name",
                      initialValue: document.displayTitle,
                      confirmLabel: "Rename")
    }

    public static func renameNote(at url: URL, name: String) -> NamingRequest {
        NamingRequest(kind: .renameNote(url),
                      title: "Rename Note",
                      message: "Rename “\(name)”. The file keeps its extension.",
                      placeholder: "Note name",
                      initialValue: name,
                      confirmLabel: "Rename")
    }

    public static func renameFolder(_ folder: NoteFolder) -> NamingRequest {
        NamingRequest(kind: .renameFolder(folder),
                      title: "Rename Folder",
                      message: "Rename “\(folder.name)”.",
                      placeholder: "Folder name",
                      initialValue: folder.name,
                      confirmLabel: "Rename")
    }

    public static var newFolder: NamingRequest {
        NamingRequest(kind: .newFolder,
                      title: "New Folder",
                      message: "Name the new folder.",
                      placeholder: "Folder name",
                      initialValue: "",
                      confirmLabel: "Create")
    }

    public static func addTag(to document: NoteDocument) -> NamingRequest {
        NamingRequest(kind: .addTag(document),
                      title: "Add Tag",
                      message: "Tag the open note “\(document.displayTitle)”.",
                      placeholder: "tag name",
                      initialValue: "",
                      confirmLabel: "Add")
    }
}

/// The single naming sheet used by the sidebar and the menu bar.
struct NamingSheet: View {
    let request: NamingRequest
    let onSubmit: (String) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @FocusState private var nameFieldFocused: Bool

    init(request: NamingRequest,
         onSubmit: @escaping (String) -> Void,
         onCancel: @escaping () -> Void) {
        self.request = request
        self.onSubmit = onSubmit
        self.onCancel = onCancel
        _name = State(initialValue: request.initialValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(request.title)
                .font(.headline)

            Text(request.message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextField(request.placeholder, text: $name)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(request.placeholder)
                .focused($nameFieldFocused)
                .onSubmit(submit)

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(request.confirmLabel, action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            // A naming sheet has one job: typing the name. Focus the field when
            // the sheet appears and leave it focused; no first-responder reset.
            nameFieldFocused = true
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func submit() {
        guard !trimmedName.isEmpty else { return }
        onSubmit(trimmedName)
    }
}

extension View {
    /// Sheets open calm: no focus ring in the name field or picker.
    func vNotesNoInitialFocus() -> some View {
        background(InitialFocusClearer())
    }
}

/// Clears the first responder once the sheet's window is on screen.
private struct InitialFocusClearer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            view.window?.makeFirstResponder(nil)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
