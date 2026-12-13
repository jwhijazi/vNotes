import AppKit
import SwiftUI
import UniformTypeIdentifiers

public struct AppCommands: Commands {
    public init() {}

    /// The store of the key note window. Commands follow focus so several note
    /// windows can share one menu bar.
    @FocusedValue(\.noteStore) private var store
    @FocusedValue(\.openNoteInNewWindow) private var openNoteInNewWindow
    @FocusedValue(\.focusSearch) private var focusSearch

    private var document: NoteDocument? { store?.selectedDocument }

    public var body: some Commands {
        // File
        CommandGroup(replacing: .newItem) {
            Button("New Note") {
                store?.newNote()
            }
            .keyboardShortcut("n", modifiers: .command)
            .disabled(store == nil)

            Button("New Folder…") {
                store?.namingRequest = .newFolder
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(store == nil)

            Button("New Note with Assistant…") {
                store?.beginAssistantNote()
            }
            .keyboardShortcut("n", modifiers: [.option, .command])
            .disabled(store == nil)

            Button("New Note from Web Page…") {
                store?.beginWebNote()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .disabled(store == nil)

            Divider()

            Button("Open…") {
                if let store { openPanel(store: store) }
            }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(store == nil)

            Menu("Open Recent") {
                let recents = store?.recentNoteURLs ?? []
                if recents.isEmpty {
                    Text("No Recent Notes")
                }
                ForEach(recents, id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent) {
                        store?.open(urls: [url])
                    }
                }
                Divider()
                Button("Clear Menu") {
                    store?.clearRecentNotes()
                }
                .disabled(recents.isEmpty)
            }
            .disabled(store == nil)

            Button("Open in New Window") {
                if let url = document?.fileURL {
                    openNoteInNewWindow?(url)
                }
            }
            .disabled(document?.fileURL == nil || openNoteInNewWindow == nil)

            Divider()

            Button("Close Tab") {
                if let store, store.currentDocument != nil {
                    store.closeCurrentNote()
                } else {
                    NSApp.keyWindow?.performClose(nil)
                }
            }
            .keyboardShortcut("w", modifiers: .command)

            Button("Close Other Tabs") {
                store?.closeOtherTabs()
            }
            .disabled(store == nil)

            Button("Close Window") {
                NSApp.keyWindow?.performClose(nil)
            }
            .keyboardShortcut("w", modifiers: [.command, .shift])
        }

        CommandGroup(replacing: .saveItem) {
            Button("Save") {
                if let document { store?.save(document) }
            }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(document == nil)

            Button("Save As…") {
                if let document { store?.saveAs(document) }
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(document == nil)

            Button("Revert to Saved Version") {
                if let document { store?.revert(document) }
            }
            .disabled(document?.fileURL == nil)
        }

        CommandGroup(after: .saveItem) {
            Menu("Export As") {
                Button("PDF…") {
                    if let document { store?.export(document, as: .pdf) }
                }
                Button("HTML…") {
                    if let document { store?.export(document, as: .html) }
                }
                Button("Plain Text…") {
                    if let document { store?.export(document, as: .plainText) }
                }
            }
            .disabled(document == nil)

            Divider()

            Button("Rename Note…") {
                guard let store, let document else { return }
                store.namingRequest = .rename(document)
            }
            .disabled(document == nil)

            Menu("Move To") {
                if let store, let document {
                    Button {
                        store.move(document, to: nil)
                    } label: {
                        if store.folder(of: document) == nil {
                            Label("No Folder", systemImage: "checkmark")
                        } else {
                            Text("No Folder")
                        }
                    }
                    Divider()
                    ForEach(store.folders()) { folder in
                        Button {
                            store.move(document, to: folder.url)
                        } label: {
                            if store.folder(of: document) == folder.url {
                                Label(folder.name, systemImage: "checkmark")
                            } else {
                                Text(folder.name)
                            }
                        }
                    }
                }
            }
            .disabled(document == nil)

            Button("Add Tag…") {
                guard let store, let document else { return }
                store.namingRequest = .addTag(to: document)
            }
            .disabled(document == nil)

            if let folder = store?.selectedFolder {
                Button("Rename Folder…") {
                    let name = folder.lastPathComponent
                    store?.namingRequest = .renameFolder(NoteFolder(url: folder, name: name))
                }

                Button("Delete Folder…", role: .destructive) {
                    guard let store else { return }
                    confirmDeleteFolder(NoteFolder(url: folder, name: folder.lastPathComponent),
                                        store: store)
                }
            }

            if let tag = store?.selectedTag {
                Button("Remove Tag “\(tag)” From All Notes", role: .destructive) {
                    guard let store else { return }
                    confirmRemoveTag(tag, store: store)
                }
            }

            Divider()

            Button("Show in Finder") {
                guard let url = document?.fileURL else { return }
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            .disabled(document?.fileURL == nil)

            Button("Show Library in Finder") {
                if let store { NSWorkspace.shared.open(store.library.notesURL) }
            }
            .disabled(store == nil)

            Button("Version History…") {
                if let store { store.historyDocument = store.selectedDocument }
            }
            .disabled(document == nil)

            Divider()

            Button("Move to Trash", role: .destructive) {
                if let store, let document { store.deleteNote(document) }
            }
            .disabled(document == nil)
        }

        // Edit
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") {
                if let manager = NSApp.keyWindow?.firstResponder?.undoManager,
                   manager.canUndo {
                    manager.undo()
                } else {
                    store?.undoManager.undo()
                }
            }
            .keyboardShortcut("z", modifiers: .command)

            Button("Redo") {
                if let manager = NSApp.keyWindow?.firstResponder?.undoManager,
                   manager.canRedo {
                    manager.redo()
                } else {
                    store?.undoManager.redo()
                }
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
        }

        CommandGroup(after: .pasteboard) {
            Divider()

            Button("Find…") {
                store?.editor.showFindBar()
            }
            .keyboardShortcut("f", modifiers: .command)
            .disabled(document == nil)

            Button("Find Next") {
                store?.editor.findNext()
            }
            .keyboardShortcut("g", modifiers: .command)
            .disabled(document == nil)

            Button("Find Previous") {
                store?.editor.findPrevious()
            }
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .disabled(document == nil)

            Button("Search Notes…") {
                focusSearch?()
            }
            .keyboardShortcut("f", modifiers: [.command, .option])
            .disabled(focusSearch == nil)
        }

        // View
        CommandGroup(replacing: .sidebar) {
            Toggle("Sidebar", isOn: sidebarBinding)
                .keyboardShortcut("s", modifiers: [.control, .command])
                .disabled(store == nil)
        }

        CommandGroup(after: .sidebar) {
            Toggle("Assistant", isOn: assistantBinding)
                .keyboardShortcut("a", modifiers: [.option, .command])
                .disabled(store == nil)

            Divider()

            Button("Next Tab") {
                store?.selectNextTab()
            }
            .keyboardShortcut(.tab, modifiers: .control)
            .disabled(store == nil)

            Button("Previous Tab") {
                store?.selectPreviousTab()
            }
            .keyboardShortcut(.tab, modifiers: [.control, .shift])
            .disabled(store == nil)
        }

        // Format
        CommandGroup(after: .textFormatting) {
            Toggle("Markdown Preview", isOn: previewBinding)
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(store == nil)

            Button("Highlight") {
                store?.editor.toggleHighlight()
            }
            .keyboardShortcut("h", modifiers: [.command, .shift])
            .disabled(document == nil || store?.isPreviewEnabled == true)

            Button("Insert Table…") {
                store?.editor.beginTableInsertionAtCaret()
            }
            .keyboardShortcut("t", modifiers: [.control, .command])
            .disabled(document == nil || store?.isPreviewEnabled == true)

            Button("Insert Image…") {
                if let store, let document { store.insertImage(for: document) }
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])
            .disabled(document == nil || store?.isPreviewEnabled == true)

            Button("Insert Network Image…") {
                if let store, let document { store.insertRemoteImage(for: document) }
            }
            .disabled(document == nil || store?.isPreviewEnabled == true)

            Button("Clean Up Unused Images…") {
                if let store, let document { store.cleanUpUnusedImages(for: document) }
            }
            .disabled(document == nil)

            Button("Clean Up Unused Images in Library…") {
                store?.cleanUpUnusedImagesInLibrary()
            }
            .disabled(store == nil)

            Toggle("Monospaced Font", isOn: Binding(
                get: { Preferences.shared.useMonospacedFont },
                set: { Preferences.shared.useMonospacedFont = $0 }
            ))
        }
    }

    private var previewBinding: Binding<Bool> {
        Binding(
            get: { store?.isPreviewEnabled ?? false },
            set: { store?.isPreviewEnabled = $0 }
        )
    }

    private var assistantBinding: Binding<Bool> {
        Binding(
            get: { store?.isAssistantPanelVisible ?? false },
            set: { store?.isAssistantPanelVisible = $0 }
        )
    }

    private var sidebarBinding: Binding<Bool> {
        Binding(
            get: { store?.isOrganizePanelVisible ?? false },
            set: { store?.isOrganizePanelVisible = $0 }
        )
    }

    private func confirmDeleteFolder(_ folder: NoteFolder, store: NoteStore) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Delete “\(folder.name)”?"
        alert.informativeText = "The folder is deleted. Its notes move to the library root."
        alert.addButton(withTitle: "Delete Folder")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            store.deleteFolder(folder)
        }
    }

    private func confirmRemoveTag(_ tag: String, store: NoteStore) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Remove “\(tag)” from all notes?"
        alert.informativeText = "The tag is removed from every note that has it. This cannot be undone."
        alert.addButton(withTitle: "Remove Tag")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            store.removeTagEverywhere(tag)
        }
    }

    private func openPanel(store: NoteStore) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.plainText, .text]
        panel.allowsOtherFileTypes = true
        panel.message = "Choose one or more text or Markdown files."
        if panel.runModal() == .OK {
            store.open(urls: panel.urls)
        }
    }

}
