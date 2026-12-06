import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class EditorSelectionTests: XCTestCase {
    func testUpdateSelectionCapturesTheTextAndRange() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "Hello world"
        textView.setSelectedRange(NSRange(location: 6, length: 5))

        controller.updateSelection(from: textView)

        XCTAssertEqual(controller.selectedText, "world")
        XCTAssertEqual(controller.selectedRange, NSRange(location: 6, length: 5))
    }

    func testDetachingTheEditorClearsTheSelection() {
        let controller = EditorController()
        let textView = NSTextView()
        textView.string = "Hello"
        textView.setSelectedRange(NSRange(location: 0, length: 5))

        controller.attach(textView)
        XCTAssertEqual(controller.selectedText, "Hello")

        controller.detach(textView)
        XCTAssertEqual(controller.selectedText, "")
        XCTAssertEqual(controller.selectedRange, NSRange(location: 0, length: 0))
    }

    func testInsertAssistantAnswerUsesTheCaretAndUndoesInOneStep() throws {
        let (textView, window, controller) = try makeEditor("Hello")
        textView.setSelectedRange(NSRange(location: 5, length: 0))

        XCTAssertTrue(controller.insertAssistantAnswer("Inserted"))
        XCTAssertEqual(textView.string, "Hello\n\nInserted\n")

        window.undoManager?.undo()
        XCTAssertEqual(textView.string, "Hello")
    }

    func testReplaceAssistantAnswerReplacesTheSelectionAndUndoes() throws {
        let (textView, window, controller) = try makeEditor("Hello world")
        textView.setSelectedRange(NSRange(location: 6, length: 5))

        XCTAssertTrue(controller.replaceSelection(withAssistantAnswer: "Earth"))
        XCTAssertEqual(textView.string, "Hello Earth")

        window.undoManager?.undo()
        XCTAssertEqual(textView.string, "Hello world")
    }

    func testReplaceWithoutASelectionDoesNothing() throws {
        let (textView, _, controller) = try makeEditor("Hello world")
        textView.setSelectedRange(NSRange(location: 6, length: 0))

        XCTAssertFalse(controller.replaceSelection(withAssistantAnswer: "Earth"))
        XCTAssertEqual(textView.string, "Hello world")
    }

    func testSelectionRequestCarriesTheAction() throws {
        let (textView, _, controller) = try makeEditor("Hello world")
        textView.setSelectedRange(NSRange(location: 6, length: 5))
        controller.updateSelection(from: textView)

        controller.beginAssistantSelection(.summarize)

        XCTAssertEqual(controller.assistantSelectionRequest?.action, .summarize)
    }

    func testSelectionRequestIsIgnoredWithoutASelection() throws {
        let (textView, _, controller) = try makeEditor("Hello world")
        textView.setSelectedRange(NSRange(location: 3, length: 0))
        controller.updateSelection(from: textView)

        controller.beginAssistantSelection(.explain)

        XCTAssertNil(controller.assistantSelectionRequest)
    }

    func testContextMenuOffersAssistantActionsForASelection() throws {
        let (textView, window, _) = try makeEditor("Hello world")
        textView.setSelectedRange(NSRange(location: 6, length: 5))

        var triggered: AssistantSelectionAction?
        textView.onAssistantAction = { triggered = $0 }

        let event = try XCTUnwrap(NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: NSPoint(x: 10, y: 10),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 0
        ))
        let menu = try XCTUnwrap(textView.menu(for: event))
        let assistant = try XCTUnwrap(menu.items.first {
            $0.representedObject as? String == "vNotes.assistantMenuItem"
        })
        let submenu = try XCTUnwrap(assistant.submenu)
        XCTAssertEqual(submenu.items.map(\.title),
                       ["Ask Assistant", "Explain", "Summarize", "Improve Writing"])

        let explain = try XCTUnwrap(submenu.item(withTitle: "Explain"))
        _ = explain.target?.perform(explain.action, with: explain)
        XCTAssertEqual(triggered, .explain)
    }

    func testInsertingAnImageAddsOneMarkdownLineAndUndoes() throws {
        let (textView, window, controller) = try makeEditor("Hello")
        textView.setSelectedRange(NSRange(location: 5, length: 0))

        XCTAssertTrue(controller.insertImageMarkdown(alt: "Photo",
                                                     path: ".Note.assets/Photo.png"))
        XCTAssertEqual(textView.string,
                       "Hello\n\n![Photo](.Note.assets/Photo.png)\n")

        window.undoManager?.undo()
        XCTAssertEqual(textView.string, "Hello")
    }

    func testImageAltTextDropsBrackets() throws {
        let (textView, _, controller) = try makeEditor("")
        textView.setSelectedRange(NSRange(location: 0, length: 0))

        XCTAssertTrue(controller.insertImageMarkdown(alt: "a [b] c",
                                                     path: ".Note.assets/a.png"))
        XCTAssertTrue(textView.string.contains("![a b c](.Note.assets/a.png)"))
    }

    private func makeEditor(_ text: String) throws -> (NoteTextView, NSWindow, EditorController) {
        let textView = NoteTextView(frame: NSRect(x: 0, y: 0, width: 320, height: 200))
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.string = text

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 200),
                              styleMask: [.titled],
                              backing: .buffered,
                              defer: false)
        window.contentView = textView
        window.makeFirstResponder(textView)

        let controller = EditorController()
        controller.attach(textView)
        return (textView, window, controller)
    }
}
