import AppKit
import SwiftUI

/// The editing surface: the AppKit text view, or the rendered Markdown preview.
struct EditorAreaView: View {
    @EnvironmentObject private var store: NoteStore
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var themeStore = ThemeStore.shared

    var body: some View {
        VStack(spacing: 0) {
            if store.editor.findVisible {
                FindBarView(editor: store.editor)
                Divider()
            }

            if let document = store.selectedDocument {
                if store.isPreviewEnabled {
                    MarkdownPreviewView(
                        document: document,
                        controller: store.editor,
                        onSaveRemoteImage: { url, alt in
                            Task { await store.saveRemoteImage(url, alt: alt, in: document) }
                        },
                        onLocateImage: { path, alt in
                            store.locateImage(forPath: path, alt: alt, in: document)
                        }
                    )
                    .id(document.id)
                } else {
                    TextViewRepresentable(
                        text: Binding(
                            get: { document.content },
                            set: { newValue in
                                document.content = newValue
                                store.contentDidChange(document)
                            }
                        ),
                        documentID: document.id,
                        font: editorFont,
                        controller: store.editor,
                        isEditable: true,
                        initialScrollOffset: CGFloat(prefs.scrollPosition(for: document.fileURL)),
                        maxContentWidth: maxContentWidth,
                        stylesMarkdown: prefs.useMarkdownStyling,
                        onScroll: { offset in
                            prefs.setScrollPosition(Double(offset), for: document.fileURL)
                        },
                        insertImages: { inputs, index in
                            store.insertImages(inputs, in: document, at: index)
                        }
                    ) {
                        store.contentDidChange(document)
                    }
                    // One text view per note. Without this, SwiftUI reuses the
                    // same NSTextView across tabs and updateNSView can push the
                    // previously selected note's text into the note the user
                    // just switched to.
                    .id(document.id)
                }
            } else {
                emptyState
            }
        }
        .sheet(item: Binding(
            get: { store.editor.tableEditorRequest },
            set: { store.editor.tableEditorRequest = $0 }
        )) { request in
            TableEditorSheet(request: request) {
                store.editor.tableEditorRequest = nil
            } onSave: { table in
                store.editor.commitTable(table, for: request)
                store.editor.tableEditorRequest = nil
            }
        }
    }

    private var editorFont: NSFont {
        if prefs.useMonospacedFont {
            return NSFont.monospacedSystemFont(ofSize: prefs.fontSize, weight: .regular)
        }
        return NSFont.systemFont(ofSize: prefs.fontSize)
    }

    /// The widest prose line, or `nil` when the person chose full width.
    private var maxContentWidth: CGFloat? {
        prefs.useComfortableReadingWidth ? ReadingWidth.comfortablePointWidth : nil
    }

    private var emptyState: some View {
        ContentUnavailableView {
            VStack(spacing: 10) {
                EmptyStateBadge(systemImage: "doc.text")
                Text("No Note Open")
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
        } description: {
            Text("Create a note or open one from the library.")
        } actions: {
            if store.library.documentsCount() > 0 {
                Button("New Note") { store.newNote() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
