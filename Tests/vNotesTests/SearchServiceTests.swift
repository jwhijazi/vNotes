import XCTest
@testable import vNotesKit

final class SearchServiceTests: XCTestCase {
    private let notes = [
        SearchableNote(title: "Groceries", content: "milk\nbread\ncocoa butter"),
        SearchableNote(title: "Recipes", content: "pancakes\nbutter and syrup")
    ]

    func testFindsCaseInsensitiveMatches() {
        let results = SearchService.search(query: "BUTTER", in: notes)
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results[0].title, "Groceries")
        XCTAssertEqual(results[0].lineNumber, 3)
    }

    func testReportsLineNumbers() {
        let results = SearchService.search(query: "pancakes", in: notes)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].lineNumber, 1)
        XCTAssertEqual(results[0].title, "Recipes")
    }

    func testEmptyQueryReturnsNothing() {
        XCTAssertTrue(SearchService.search(query: "   ", in: notes).isEmpty)
    }

    func testSnippetContainsContext() {
        let results = SearchService.search(query: "syrup", in: notes)
        XCTAssertEqual(results.count, 1)
        XCTAssertTrue(results[0].snippet.contains("syrup"))
    }
}
