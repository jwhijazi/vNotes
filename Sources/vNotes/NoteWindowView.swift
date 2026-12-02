import SwiftUI
import vNotesKit

/// One native window with its own editor and sidebar. The library on disk is
/// shared, but each window keeps its own current note and view state.
struct NoteWindowView: View {
    @StateObject private var store: NoteStore

    init(url: URL?) {
        _store = StateObject(wrappedValue: NoteStore(initialURL: url))
    }

    var body: some View {
        ContentView()
            .environmentObject(store)
    }
}
