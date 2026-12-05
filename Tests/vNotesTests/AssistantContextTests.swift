import XCTest
@testable import vNotesKit

final class AssistantContextTests: XCTestCase {
    func testSelectionWinsWhenPresent() {
        let context = AssistantContext.make(selection: "  Selected text  ",
                                            note: "one two three four")
        XCTAssertEqual(context.kind, .selection)
        XCTAssertEqual(context.text, "Selected text")
        XCTAssertEqual(context.chip, "Selection · 2 words")
    }

    func testWholeNoteWhenSelectionIsEmpty() {
        let context = AssistantContext.make(selection: "   \n ", note: "one two three four")
        XCTAssertEqual(context.kind, .wholeNote)
        XCTAssertEqual(context.text, "one two three four")
        XCTAssertEqual(context.chip, "Whole note · 4 words")
    }

    func testLongNoteIsShortenedAndTheChipSaysSo() {
        let note = (1...7_000).map { "word\($0)" }.joined(separator: " ")
        let context = AssistantContext.make(selection: nil, note: note, limitWords: 6_000)

        XCTAssertTrue(context.isTruncated)
        XCTAssertEqual(context.wordCount, 7_000)
        XCTAssertEqual(context.chip, "Whole note · shortened to 6,000 words")
        XCTAssertEqual(context.text.split(whereSeparator: { $0.isWhitespace }).count, 6_000)
    }

    func testShorteningKeepsLineBreaks() {
        let note = "one two\n\nthree four\n\nfive six"
        let context = AssistantContext.make(selection: nil, note: note, limitWords: 4)
        XCTAssertTrue(context.isTruncated)
        XCTAssertTrue(context.text.contains("\n\n"))
        XCTAssertTrue(context.text.contains("one two"))
        XCTAssertTrue(context.text.contains("three four"))
        XCTAssertFalse(context.text.contains("five six"))
    }

    func testChatInstructionCarriesTheNoteAndContext() {
        let context = AssistantContext.make(selection: nil,
                                            note: "The note body.",
                                            limitWords: 6_000)
        let prompt = AssistantInstructions.chat(title: "Water", context: context)

        XCTAssertTrue(prompt.contains(AssistantInstructions.base))
        XCTAssertTrue(prompt.contains(AssistantInstructions.chatTask))
        XCTAssertTrue(prompt.contains("Water"))
        XCTAssertTrue(prompt.contains("the whole note"))
        XCTAssertTrue(prompt.contains("The note body."))
    }

    func testChatInstructionMarksAnEmptyNote() {
        let context = AssistantContext.make(selection: nil, note: "   ")
        let prompt = AssistantInstructions.chat(title: "", context: context)
        XCTAssertTrue(prompt.contains("Untitled"))
        XCTAssertTrue(prompt.contains("(The note is empty.)"))
    }
}
