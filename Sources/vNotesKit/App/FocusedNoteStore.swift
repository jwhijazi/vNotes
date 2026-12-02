import SwiftUI

/// The store for the window that currently has focus. Each note window owns a
/// store, so menu commands must follow the key window instead of a global store.
private struct NoteStoreFocusedKey: FocusedValueKey {
    typealias Value = NoteStore
}

private struct OpenNoteInNewWindowKey: FocusedValueKey {
    typealias Value = (URL) -> Void
}

private struct FocusSearchKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var noteStore: NoteStore? {
        get { self[NoteStoreFocusedKey.self] }
        set { self[NoteStoreFocusedKey.self] = newValue }
    }

    var openNoteInNewWindow: ((URL) -> Void)? {
        get { self[OpenNoteInNewWindowKey.self] }
        set { self[OpenNoteInNewWindowKey.self] = newValue }
    }

    var focusSearch: (() -> Void)? {
        get { self[FocusSearchKey.self] }
        set { self[FocusSearchKey.self] = newValue }
    }
}
