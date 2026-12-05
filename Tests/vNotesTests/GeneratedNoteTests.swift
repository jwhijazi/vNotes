import XCTest
@testable import vNotesKit

final class GeneratedNoteTests: XCTestCase {
    func testSplitsTheHeadingFromTheBody() {
        let note = GeneratedNote.parse(
            "# Water\n\nWater matters.\n\n## Why\nBecause.",
            fallbackTitle: "A guide to water"
        )
        XCTAssertEqual(note.title, "Water")
        XCTAssertEqual(note.body, "Water matters.\n\n## Why\nBecause.")
        XCTAssertTrue(note.isComplete)
    }

    func testUnwrapsAMarkdownFence() {
        let note = GeneratedNote.parse(
            "```markdown\n# Water\n\nBody\n```",
            fallbackTitle: "Topic"
        )
        XCTAssertEqual(note.title, "Water")
        XCTAssertEqual(note.body, "Body")
    }

    func testUnwrapsAPlainFenceWhenItContainsAHeading() {
        let note = GeneratedNote.parse(
            "```\n# Water\n\nBody\n```",
            fallbackTitle: "Topic"
        )
        XCTAssertEqual(note.title, "Water")
        XCTAssertEqual(note.body, "Body")
    }

    func testLeavesACodeOnlyNoteAlone() {
        let source = "```swift\nlet x = 1\nprint(x)\n```"
        let note = GeneratedNote.parse(source, fallbackTitle: "Code sample")
        XCTAssertEqual(note.title, "Code sample")
        XCTAssertEqual(note.body, source)
    }

    func testPrefersTheHeadingAfterAPreamble() {
        let note = GeneratedNote.parse(
            "Sure! Here is your note.\n\n# Water\n\nBody",
            fallbackTitle: "Topic"
        )
        XCTAssertEqual(note.title, "Water")
        XCTAssertEqual(note.body, "Body")
    }

    func testRemovesExtraHeadingMarkers() {
        let note = GeneratedNote.parse("### Water\n\nBody", fallbackTitle: "Topic")
        XCTAssertEqual(note.title, "Water")
        XCTAssertEqual(note.body, "Body")
    }

    func testFallsBackToTheTopicWhenThereIsNoText() {
        let note = GeneratedNote.parse("\n\n   \n", fallbackTitle: "A short note")
        XCTAssertEqual(note.title, "A short note")
        XCTAssertEqual(note.body, "")
        XCTAssertFalse(note.isComplete)
    }

    func testNoteTitleSplitUsesTheFirstMeaningfulLine() throws {
        let split = try XCTUnwrap(NoteTitle.titleAndBody(in: "\n\n# Heading\n\nBody\nline"))
        XCTAssertEqual(split.title, "Heading")
        XCTAssertEqual(split.body, "\nBody\nline")
    }

    func testGenerateInstructionCarriesTheContract() {
        let prompt = AssistantInstructions.generateNote(length: .short)
        XCTAssertTrue(prompt.contains(AssistantInstructions.base))
        XCTAssertTrue(prompt.contains("Start with one level-one heading as the title."))
        XCTAssertTrue(prompt.contains("Do not wrap the note in a code fence."))
        XCTAssertTrue(prompt.contains("150–250 words"))
    }

    func testLengthInstructions() {
        XCTAssertTrue(NoteLength.short.instruction.contains("150–250"))
        XCTAssertTrue(NoteLength.medium.instruction.contains("400–600"))
        XCTAssertTrue(NoteLength.long.instruction.contains("800–1,200"))
    }
}
