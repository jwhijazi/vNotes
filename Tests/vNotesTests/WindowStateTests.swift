import XCTest
@testable import vNotesKit

@MainActor
final class WindowStateTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesWindowState-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    func testBootstrapOpensThePreferredNote() throws {
        let store = makeStore()
        store.newNote()
        let older = try XCTUnwrap(store.currentDocument)
        older.content = "older"
        store.save(older)
        let olderURL = try XCTUnwrap(older.fileURL)
        store.close(id: older.id)

        store.newNote()
        let newer = try XCTUnwrap(store.currentDocument)
        newer.content = "newer"
        store.save(newer)

        let reopened = makeStore()
        reopened.bootstrap(preferredURL: olderURL)

        XCTAssertEqual(reopened.selectedNoteURL, olderURL.standardizedFileURL)
        XCTAssertEqual(reopened.currentDocument?.content, "older")
    }

    func testBootstrapFallsBackWhenThePreferredNoteIsGone() throws {
        let store = makeStore()
        store.newNote()
        let note = try XCTUnwrap(store.currentDocument)
        note.content = "newest"
        store.save(note)

        let reopened = makeStore()
        reopened.bootstrap(preferredURL: root.appendingPathComponent("missing.md"))

        XCTAssertEqual(reopened.currentDocument?.content, "newest")
    }

    func testScrollPositionSurvivesAKeyMove() throws {
        let first = URL(fileURLWithPath: "/tmp/first.md")
        let second = URL(fileURLWithPath: "/tmp/second.md")
        let prefs = Preferences.shared

        prefs.setScrollPosition(123, for: first)
        XCTAssertEqual(prefs.scrollPosition(for: first), 123)

        prefs.moveScrollPosition(from: first, to: second)
        XCTAssertEqual(prefs.scrollPosition(for: first), 0)
        XCTAssertEqual(prefs.scrollPosition(for: second), 123)

        prefs.setScrollPosition(0, for: second)
        XCTAssertEqual(prefs.scrollPosition(for: second), 0)
    }

    func testTagsExpandedPersistsTheChoice() {
        let prefs = Preferences.shared
        let previous = prefs.tagsExpanded
        defer { prefs.tagsExpanded = previous }

        prefs.tagsExpanded = true
        XCTAssertTrue(prefs.tagsExpanded)
        XCTAssertEqual(UserDefaults.standard.bool(forKey: "vnotes.window.tagsExpanded"), true)

        prefs.tagsExpanded = false
        XCTAssertFalse(prefs.tagsExpanded)
        XCTAssertEqual(UserDefaults.standard.bool(forKey: "vnotes.window.tagsExpanded"), false)
    }
}
