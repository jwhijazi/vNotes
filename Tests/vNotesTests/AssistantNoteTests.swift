import XCTest
@testable import vNotesKit

@MainActor
final class AssistantNoteTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesAssistantNote-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeStore() -> NoteStore {
        NoteStore(library: LibraryStore(rootURL: root))
    }

    func testCreatingANoteUsesTheTitleForTheFileAndFirstLine() throws {
        let store = makeStore()
        let folder = try XCTUnwrap(store.createFolder(named: "Generated"))
        let document = try XCTUnwrap(store.createNote(
            title: "Water Guide",
            markdown: "Water matters.\n\n## Why",
            in: folder.url
        ))

        XCTAssertEqual(document.displayTitle, "Water Guide")
        XCTAssertEqual(document.content, "# Water Guide\n\nWater matters.\n\n## Why\n")
        XCTAssertEqual(document.fileURL?.lastPathComponent, "Water Guide.md")
        XCTAssertTrue(store.currentDocument === document)
        XCTAssertTrue(store.openDocuments.contains { $0 === document })
        XCTAssertEqual(document.fileURL?.deletingLastPathComponent().standardizedFileURL,
                       folder.url.standardizedFileURL)

        let file = try XCTUnwrap(document.fileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), document.content)
    }

    func testDuplicateTitlesGetASuffix() throws {
        let store = makeStore()
        let first = try XCTUnwrap(store.createNote(title: "Same", markdown: "One", in: nil))
        let second = try XCTUnwrap(store.createNote(title: "Same", markdown: "Two", in: nil))

        XCTAssertEqual(first.fileURL?.lastPathComponent, "Same.md")
        XCTAssertEqual(second.fileURL?.lastPathComponent, "Same 2.md")
        XCTAssertEqual(second.displayTitle, "Same")
    }

    func testEmptyDraftIsRejected() {
        let store = makeStore()

        XCTAssertNil(store.createNote(title: " ", markdown: "Body", in: nil))
        XCTAssertNil(store.createNote(title: "Title", markdown: "  ", in: nil))
        XCTAssertTrue(store.openDocuments.isEmpty)
    }

    func testLeadingHeadingMarkersAreRemovedFromTheTitle() throws {
        let store = makeStore()
        let document = try XCTUnwrap(store.createNote(
            title: "# Water",
            markdown: "Body",
            in: nil
        ))

        XCTAssertEqual(document.displayTitle, "Water")
        XCTAssertEqual(document.fileURL?.lastPathComponent, "Water.md")
        XCTAssertEqual(document.content, "# Water\n\nBody\n")
    }

    func testBeginningAnAssistantNotePresentsTheSheet() {
        let store = makeStore()
        store.beginAssistantNote()
        XCTAssertNotNil(store.assistantNoteRequest)
        XCTAssertNil(store.assistantNoteRequest?.draft)
    }
}
