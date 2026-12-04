import SwiftUI

/// The three export formats, shared by the toolbar, note menus, and context
/// menus. The label differs per surface, but the choices stay the same.
struct NoteExportMenu<Label: View>: View {
    let document: NoteDocument?
    let noteURL: URL?
    let store: NoteStore
    private let label: () -> Label

    init(document: NoteDocument? = nil,
         noteURL: URL? = nil,
         store: NoteStore,
         @ViewBuilder label: @escaping () -> Label) {
        self.document = document
        self.noteURL = noteURL
        self.store = store
        self.label = label
    }

    var body: some View {
        Menu {
            Button("PDF…") { export(.pdf) }
            Button("HTML…") { export(.html) }
            Button("Plain Text…") { export(.plainText) }
        } label: {
            label()
        }
        .disabled(document == nil && noteURL == nil)
    }

    private func export(_ format: ExportFormat) {
        if let noteURL {
            store.exportNote(at: noteURL, as: format)
        } else if let document {
            store.export(document, as: format)
        }
    }
}
