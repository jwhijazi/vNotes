import XCTest
import SwiftUI
import UniformTypeIdentifiers
@testable import vNotesKit

@MainActor
final class DragDropReproTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("drag-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testDraggedNoteURLExtraction() async throws {
        // Build a provider the way SwiftUI's onDrag does.
        let url = URL(fileURLWithPath: "/tmp/Note.md")
        let provider = NSItemProvider(object: url as NSURL)
        let extracted = provider.draggedNoteURL
        print("provider:", provider)
        print("registeredTypeIdentifiers:", provider.registeredTypeIdentifiers)
        print("has fileURL:", provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier))
        print("extracted:", extracted as Any)
        XCTAssertNotNil(extracted, "draggedNoteURL returned nil")
        XCTAssertEqual(extracted?.standardizedFileURL, url.standardizedFileURL)
    }

    func testDropOnFolderFilesTheNote() throws {
        let store = NoteStore(library: LibraryStore(rootURL: root))
        let work = store.createFolder(named: "Work")!

        store.newNote()
        let doc = try XCTUnwrap(store.currentDocument)
        doc.content = "dragged"
        store.save(doc)

        // Simulate the drop: provider with the note's URL.
        let url = try XCTUnwrap(doc.fileURL)
        let provider = NSItemProvider(object: url as NSURL)

        // Mimic the old provider extraction path.
        let notes = [provider].compactMap { p -> NoteDocument? in
            guard let u = p.draggedNoteURL else { return nil }
            return store.document(for: u)
        }
        print("notes found for drop:", notes.count)
        for n in notes { store.move(n, to: work.url) }

        XCTAssertEqual(store.notes(in: work.url).count, 1, "drop did not file the note")
        XCTAssertEqual(doc.fileURL?.deletingLastPathComponent().lastPathComponent, "Work")
    }

    func testDragPayloadCarriesEverySelectedNote() throws {
        let first = URL(fileURLWithPath: "/tmp/One.md")
        let second = URL(fileURLWithPath: "/tmp/Two.md")
        let payload = NoteDragPayload(urls: [first, second])

        XCTAssertEqual(payload.count, 2)
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(NoteDragPayload.self, from: data)
        XCTAssertEqual(decoded.urls, [first, second])
    }

    func testDragProviderCarriesTheWholeSelection() async {
        let first = URL(fileURLWithPath: "/tmp/One.md")
        let second = URL(fileURLWithPath: "/tmp/Two.md")
        let provider = NoteDragPayload(urls: [first, second]).itemProvider
        let loaded = expectation(description: "payload loaded")

        NoteDragPayload.load(from: [provider]) { payloads in
            XCTAssertEqual(payloads.count, 1)
            XCTAssertEqual(payloads.first?.urls, [first, second])
            loaded.fulfill()
        }

        await fulfillment(of: [loaded], timeout: 2)
    }

    func testDragProviderFallsBackToAFileURL() async {
        let url = URL(fileURLWithPath: "/tmp/Finder Note.md")
        let provider = NSItemProvider(object: url as NSURL)
        let loaded = expectation(description: "file URL loaded")

        NoteDragPayload.load(from: [provider]) { payloads in
            XCTAssertEqual(payloads.first?.urls.map(\.lastPathComponent), ["Finder Note.md"])
            loaded.fulfill()
        }

        await fulfillment(of: [loaded], timeout: 2)
    }

    func testMovingAClosedNoteCanBeUndone() throws {
        let store = NoteStore(library: LibraryStore(rootURL: root))
        let work = try XCTUnwrap(store.createFolder(named: "Work"))

        store.newNote()
        let doc = try XCTUnwrap(store.currentDocument)
        doc.content = "move me"
        store.save(doc)
        let source = try XCTUnwrap(doc.fileURL)
        store.close(id: doc.id)

        store.moveNote(at: source, to: work.url)
        XCTAssertEqual(store.notes(in: work.url).count, 1)

        store.undoManager.undo()

        XCTAssertEqual(store.notes(in: work.url).count, 0)
        XCTAssertEqual(store.notes(in: nil).count, 1)
    }

    func testBatchMoveUndoesAsOneAction() throws {
        let store = NoteStore(library: LibraryStore(rootURL: root))
        let work = try XCTUnwrap(store.createFolder(named: "Work"))

        var urls: [URL] = []
        for index in 1...2 {
            store.newNote()
            let doc = try XCTUnwrap(store.currentDocument)
            doc.content = "note \(index)"
            store.save(doc)
            urls.append(try XCTUnwrap(doc.fileURL))
            store.close(id: doc.id)
        }

        let moved = store.moveNotes(at: urls, to: work.url)
        XCTAssertEqual(moved.count, 2)
        XCTAssertEqual(store.notes(in: work.url).count, 2)

        store.undoManager.undo()

        XCTAssertEqual(store.notes(in: work.url).count, 0)
        XCTAssertEqual(store.notes(in: nil).count, 2)
    }

    func testDroppingOnTheCurrentFolderDoesNotRenameTheFile() throws {
        let store = NoteStore(library: LibraryStore(rootURL: root))
        let work = try XCTUnwrap(store.createFolder(named: "Work"))
        store.newNote(in: work.url)
        let doc = try XCTUnwrap(store.currentDocument)
        doc.content = "already here"
        store.save(doc)
        let source = try XCTUnwrap(doc.fileURL)
        store.close(id: doc.id)

        let result = store.moveNote(at: source, to: work.url)

        XCTAssertNil(result)
        XCTAssertEqual(store.notes(in: work.url).map(\.lastPathComponent), [source.lastPathComponent])
    }
}
