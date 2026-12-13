import XCTest
@testable import vNotesKit

final class NoteTitleTests: XCTestCase {
    func testTitleUsesFirstMeaningfulLine() {
        XCTAssertEqual(NoteTitle.title(in: "\n\n  Hello world\nsecond", fallback: "File"), "Hello world")
        XCTAssertEqual(NoteTitle.title(in: "# Heading\nbody", fallback: "File"), "Heading")
        XCTAssertEqual(NoteTitle.title(in: "###   Spaced  \nbody", fallback: "File"), "Spaced")
        XCTAssertEqual(NoteTitle.title(in: "##\n\nReal title", fallback: "File"), "Real title")
        XCTAssertEqual(NoteTitle.title(in: "   \n", fallback: "File"), "File")
    }

    func testReplacingTitleUpdatesPlainFirstLine() {
        XCTAssertEqual(NoteTitle.replacingTitle(in: "Person two\nThis is person two", with: "Person one"),
                       "Person one\nThis is person two")
    }

    func testReplacingTitleKeepsHeadingMarkerAndIndentation() {
        XCTAssertEqual(NoteTitle.replacingTitle(in: "## Old\nbody", with: "New"), "## New\nbody")
        XCTAssertEqual(NoteTitle.replacingTitle(in: "   # Old\nbody", with: "New"), "   # New\nbody")
    }

    func testReplacingTitleLeavesTextWithoutTitleAlone() {
        XCTAssertEqual(NoteTitle.replacingTitle(in: "", with: "New"), "")
        XCTAssertEqual(NoteTitle.replacingTitle(in: "\n\n", with: "New"), "\n\n")
    }

    func testImageLineIsNotATitle() {
        XCTAssertEqual(NoteTitle.title(in: "![Photo](a.png)\n\nBody text",
                                       fallback: "File"),
                       "Body text")
        XCTAssertEqual(NoteTitle.title(in: "![Photo](a.png)", fallback: "File"),
                       "File")
        XCTAssertEqual(NoteTitle.replacingTitle(in: "![Photo](a.png)", with: "New"),
                       "![Photo](a.png)")
    }

    func testShortenedLeavesShortTitlesAlone() {
        XCTAssertEqual(NoteTitle.shortened("Weekly plan", limit: 20), "Weekly plan")
        XCTAssertEqual(NoteTitle.shortened("  Spaced   title  ", limit: 20), "Spaced title")
    }

    func testShortenedCutsAtAWordBoundary() {
        XCTAssertEqual(NoteTitle.shortened("A very long note title that keeps going", limit: 20),
                       "A very long note…")
    }

    func testShortenedHardCutsWhenThereIsNoSpace() {
        XCTAssertEqual(NoteTitle.shortened("Supercalifragilisticexpialidocious", limit: 20),
                       "Supercalifragilistic…")
    }

    func testShortenedHandlesTinyLimits() {
        XCTAssertEqual(NoteTitle.shortened("Any title", limit: 1), "…")
    }
}

@MainActor
final class RenameTitleIntegrationTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesRenameTitle-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    private func savedNote(in store: NoteStore, content: String) throws -> (NoteDocument, URL) {
        store.newNote()
        let document = try XCTUnwrap(store.currentDocument)
        document.content = content
        store.save(document)
        return (document, try XCTUnwrap(document.fileURL))
    }

    /// The reported bug: a note whose title is a plain first line kept its old
    /// name in the organize list after renaming.
    func testRenamingOpenNoteUpdatesPlainTitleLine() throws {
        let store = makeStore()
        let (document, oldURL) = try savedNote(in: store, content: "Person two\nThis is person two note.")

        store.renameNote(at: oldURL, to: "Person one")

        let newURL = try XCTUnwrap(document.fileURL)
        XCTAssertEqual(newURL.lastPathComponent, "Person one.md")
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldURL.path))
        XCTAssertEqual(document.content, "Person one\nThis is person two note.")
        XCTAssertEqual(store.library.readText(at: newURL), "Person one\nThis is person two note.")
        XCTAssertEqual(document.displayTitle, "Person one")
    }

    /// The same bug for a note that is not open (the usual case when browsing
    /// a folder in the organize panel).
    func testRenamingClosedNoteUpdatesTitleOnDisk() throws {
        let store = makeStore()
        let (_, oldURL) = try savedNote(in: store, content: "aaa\nbody text")

        // Close the tab without saving over our fixture.
        store.closeCurrentNote()
        XCTAssertNil(store.document(for: oldURL))

        store.renameNote(at: oldURL, to: "Person one")

        let files = store.library.noteFiles()
        XCTAssertEqual(files.count, 1)
        let newURL = try XCTUnwrap(files.first)
        XCTAssertEqual(newURL.lastPathComponent, "Person one.md")
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldURL.path))
        XCTAssertEqual(store.library.readText(at: newURL), "Person one\nbody text")
        XCTAssertEqual(NoteTitle.title(in: store.library.readText(at: newURL),
                                       fallback: newURL.lastPathComponent), "Person one")
    }

    func testRenamingClosedHeadingNoteKeepsHashLevel() throws {
        let store = makeStore()
        let (_, oldURL) = try savedNote(in: store, content: "## Old heading\nbody")
        store.closeCurrentNote()

        store.renameNote(at: oldURL, to: "New heading")

        let newURL = try XCTUnwrap(store.library.noteFiles().first)
        XCTAssertEqual(newURL.lastPathComponent, "New heading.md")
        XCTAssertEqual(store.library.readText(at: newURL), "## New heading\nbody")
    }

    func testRenameSanitisesPathSeparators() throws {
        let store = makeStore()
        let (document, _) = try savedNote(in: store, content: "Body")

        store.rename(document, to: "Personal/Notes: July")

        XCTAssertEqual(document.fileURL?.lastPathComponent, "Personal-Notes- July.md")
    }

    func testRenameToBlankNameChangesNothing() throws {
        let store = makeStore()
        let (document, oldURL) = try savedNote(in: store, content: "Body")
        let oldContent = document.content

        store.renameNote(at: oldURL, to: "   ")

        XCTAssertEqual(document.fileURL, oldURL)
        XCTAssertEqual(document.content, oldContent)
    }

    func testRenamingToTheSameNameDoesNotAddASuffix() throws {
        let store = makeStore()
        let (document, oldURL) = try savedNote(in: store, content: "# Title")
        let currentName = oldURL.deletingPathExtension().lastPathComponent

        store.rename(document, to: currentName)

        XCTAssertEqual(document.fileURL, oldURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: oldURL.path))
        XCTAssertEqual(store.library.noteFiles().count, 1)
        XCTAssertEqual(store.library.readText(at: oldURL), "# \(currentName)")
    }

    /// The file may need a unique suffix, but the name the user typed must stay
    /// exactly as typed ("Person One", never "Person One 2").
    func testRenameKeepsRequestedTitleWhenFilenameIsTaken() throws {
        let store = makeStore()
        let (first, _) = try savedNote(in: store, content: "# First")
        store.rename(first, to: "Shared Name")

        let (second, _) = try savedNote(in: store, content: "# Second")
        store.rename(second, to: "Shared Name")

        let secondURL = try XCTUnwrap(second.fileURL)
        XCTAssertEqual(secondURL.lastPathComponent, "Shared Name 2.md")
        XCTAssertEqual(second.content, "# Shared Name")
        XCTAssertEqual(second.displayTitle, "Shared Name")
        XCTAssertEqual(store.library.readText(at: secondURL), "# Shared Name")
        XCTAssertEqual(first.fileURL?.lastPathComponent, "Shared Name.md")
    }

    /// Renaming again must not keep climbing to "Shared Name 3", "Shared Name 4"…
    func testRepeatedRenameDoesNotAddMoreSuffixes() throws {
        let store = makeStore()
        let (first, _) = try savedNote(in: store, content: "# First")
        store.rename(first, to: "Shared Name")

        let (second, _) = try savedNote(in: store, content: "# Second")
        store.rename(second, to: "Shared Name")
        let stableURL = try XCTUnwrap(second.fileURL)

        // Make the title disagree with the display name so the early no-op
        // check does not hide the file-collision path.
        second.content = "Different"
        store.save(second)
        store.rename(second, to: "Shared Name")

        XCTAssertEqual(second.fileURL, stableURL)
        XCTAssertEqual(second.displayTitle, "Shared Name")
        XCTAssertEqual(store.library.readText(at: stableURL), "Shared Name")

        store.rename(second, to: "Shared Name")
        XCTAssertEqual(second.fileURL, stableURL, "renaming to the current title must be a no-op")
        XCTAssertEqual(store.library.noteFiles().count, 2)
    }

    /// Changing only the capitalisation must not produce "Person One 2".
    func testCaseOnlyRenameKeepsOneFileAndItsTags() throws {
        let store = makeStore()
        let url = store.library.notesURL.appendingPathComponent("person one.md")
        try "person one".write(to: url, atomically: true, encoding: .utf8)
        store.open(urls: [url])
        let document = try XCTUnwrap(store.currentDocument)
        store.addTag("keep", to: document)

        store.rename(document, to: "Person One")

        let renamed = try XCTUnwrap(document.fileURL)
        XCTAssertEqual(renamed.lastPathComponent.lowercased(), "person one.md")
        XCTAssertEqual(document.content, "Person One")
        XCTAssertEqual(document.displayTitle, "Person One")
        XCTAssertEqual(store.library.noteFiles().count, 1)
        XCTAssertFalse(store.library.noteFiles().contains { $0.lastPathComponent.contains(" 2") })
        XCTAssertEqual(MetadataStore.read(for: renamed).tags, ["keep"])
    }
}
