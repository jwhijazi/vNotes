import XCTest
@testable import vNotesKit

final class ReadableTextExtractorTests: XCTestCase {
    private let html = """
    <html><head>
    <title>Water &amp; You</title>
    <style>.hidden { color: red; }</style>
    <script>badThing()</script>
    </head>
    <body>
    <nav>Menu</nav>
    <article>
      <h1>Water</h1>
      <p>Save water &amp; energy.</p>
      <ul><li>Fix leaks</li></ul>
    </article>
    <footer>Footer</footer>
    </body></html>
    """

    func testReadsTheArticleAndDropsTheChrome() {
        let result = ReadableTextExtractor.text(from: html, limitWords: 100)

        XCTAssertTrue(result.text.contains("Save water & energy."), result.text)
        XCTAssertTrue(result.text.contains("• Fix leaks"), result.text)
        XCTAssertFalse(result.text.contains("badThing()"), result.text)
        XCTAssertFalse(result.text.contains(".hidden"), result.text)
        XCTAssertFalse(result.text.contains("Menu"), result.text)
        XCTAssertFalse(result.text.contains("Footer"), result.text)
        XCTAssertFalse(result.isTruncated)
    }

    func testTitlePrefersTheDocumentTitleAndDecodesEntities() {
        XCTAssertEqual(ReadableTextExtractor.title(from: html), "Water & You")
    }

    func testTitleFallsBackToTheFirstHeading() {
        let page = "<html><body><h1>Release Notes</h1><p>Text.</p></body></html>"
        XCTAssertEqual(ReadableTextExtractor.title(from: page), "Release Notes")
    }

    func testTextHonorsTheWordLimit() {
        let result = ReadableTextExtractor.text(from: html, limitWords: 3)

        XCTAssertTrue(result.isTruncated)
        XCTAssertEqual(WebText.wordCount(result.text), 3)
    }

    func testEntityDecodingHandlesNamedAndNumericForms() {
        XCTAssertEqual(ReadableTextExtractor.decodeEntities("caf&#233; &#x2014; ok &amp;"),
                       "café — ok &")
    }

    func testPlainTextPageKeepsItsOwnLineBreaks() {
        let result = ReadableTextExtractor.text(from: "line one\nline two", limitWords: 10)
        XCTAssertEqual(result.text, "line one\nline two")
    }
}
