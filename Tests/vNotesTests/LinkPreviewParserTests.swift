import XCTest
@testable import vNotesKit

final class LinkPreviewParserTests: XCTestCase {
    func testParsesOpenGraphMetadata() {
        let html = """
        <html><head>
        <title>Fallback title</title>
        <meta property="og:title" content="Example &amp; Co">
        <meta name="description" content="A &lt;small&gt; description">
        <meta property="og:site_name" content="Example">
        <meta property="og:image" content="/image.png">
        </head></html>
        """
        let base = URL(string: "https://example.com/page")!
        let metadata = LinkPreviewParser.parse(html: html, baseURL: base)

        XCTAssertEqual(metadata.title, "Example & Co")
        XCTAssertEqual(metadata.description, "A <small> description")
        XCTAssertEqual(metadata.siteName, "Example")
        XCTAssertEqual(metadata.imageURL, URL(string: "https://example.com/image.png"))
    }

    func testTitleFallbackAndInsecureImageIsDropped() {
        let html = """
        <html><head>
        <title>Plain &amp; Simple</title>
        <meta property="og:image" content="http://example.com/image.png">
        </head></html>
        """
        let metadata = LinkPreviewParser.parse(html: html,
                                               baseURL: URL(string: "https://example.com")!)

        XCTAssertEqual(metadata.title, "Plain & Simple")
        XCTAssertNil(metadata.imageURL)
    }

    func testMissingMetadataStaysNil() {
        let metadata = LinkPreviewParser.parse(html: "<html><body>Nothing</body></html>",
                                               baseURL: URL(string: "https://example.com")!)

        XCTAssertNil(metadata.title)
        XCTAssertNil(metadata.description)
        XCTAssertEqual(metadata.siteName, "example.com")
        XCTAssertNil(metadata.imageURL)
    }
}
