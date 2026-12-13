import XCTest
@testable import vNotesKit

final class HTMLMarkdownConverterTests: XCTestCase {
    private let article = """
    <html><head>
    <title>Water &amp; You</title>
    <base href="https://example.com/guides/">
    <script>badThing()</script>
    <style>.hidden { color: red; }</style>
    </head>
    <body>
    <nav>Menu</nav>
    <article>
      <h1>Water</h1>
      <p>Save <strong>water</strong> &amp; <em>energy</em>. Read <a href="/guide">the guide</a>.</p>
      <h2>Steps</h2>
      <ul>
        <li>Fix leaks</li>
        <li>Turn off the tap
          <ul><li>While brushing</li></ul>
        </li>
      </ul>
      <blockquote><p>Less is more.</p></blockquote>
      <pre><code class="language-swift">let x = 1 &lt; 2</code></pre>
      <table>
        <tr><th>Item</th><th>Use</th></tr>
        <tr><td>Tap</td><td>2|3</td></tr>
      </table>
      <p><img src="../images/tap.png" alt="A tap"></p>
    </article>
    <footer>Footer</footer>
    </body></html>
    """

    private func convert(_ html: String) -> HTMLMarkdownResult {
        HTMLMarkdownConverter.convert(html: html,
                                      baseURL: URL(string: "https://example.com/guides/page.html")!)
    }

    func testConvertsTheArticleAndDropsPageChrome() {
        let result = convert(article)

        XCTAssertTrue(result.markdown.contains("# Water"), result.markdown)
        XCTAssertTrue(result.markdown.contains("## Steps"), result.markdown)
        XCTAssertTrue(result.markdown.contains("Save **water** & *energy*."), result.markdown)
        XCTAssertTrue(result.markdown.contains("[the guide](https://example.com/guide)"), result.markdown)
        XCTAssertTrue(result.markdown.contains("- Fix leaks"), result.markdown)
        XCTAssertTrue(result.markdown.contains("  - While brushing"), result.markdown)
        XCTAssertTrue(result.markdown.contains("> Less is more."), result.markdown)
        XCTAssertTrue(result.markdown.contains("```swift\nlet x = 1 < 2\n```"), result.markdown)
        XCTAssertTrue(result.markdown.contains("| Item | Use |"), result.markdown)
        XCTAssertTrue(result.markdown.contains("| Tap | 2\\|3 |"), result.markdown)
        XCTAssertTrue(result.markdown.contains("![A tap](https://example.com/images/tap.png)"),
                      result.markdown)
        XCTAssertFalse(result.markdown.contains("badThing()"), result.markdown)
        XCTAssertFalse(result.markdown.contains("Menu"), result.markdown)
        XCTAssertFalse(result.markdown.contains("Footer"), result.markdown)
        XCTAssertFalse(result.markdown.contains(".hidden"), result.markdown)
        XCTAssertEqual(result.imageURLs,
                       [URL(string: "https://example.com/images/tap.png")!])
    }

    func testBaseHrefWinsOverThePageURL() {
        let html = """
        <html><head><base href="https://cdn.example.org/docs/"></head>
        <body><article><p><a href="start">Start</a></p></article></body></html>
        """
        let result = convert(html)
        XCTAssertEqual(result.markdown, "[Start](https://cdn.example.org/docs/start)")
    }

    func testLinksKeepOnlyWebAndMailSchemes() {
        let html = """
        <article><p>
        <a href="javascript:alert(1)">Bad</a>
        <a href="#section">Anchor</a>
        <a href="mailto:hi@example.com">Mail</a>
        </p></article>
        """
        let markdown = convert(html).markdown
        XCTAssertFalse(markdown.contains("javascript:"), markdown)
        XCTAssertTrue(markdown.contains("[Mail](mailto:hi@example.com)"), markdown)
    }

    func testEscapesBracketsInText() {
        let html = "<article><p>Use [square] brackets.</p></article>"
        XCTAssertEqual(convert(html).markdown, "Use \\[square\\] brackets.")
    }

    func testEmptyArticleHasNoMarkdown() {
        let html = "<html><body><nav>Only navigation</nav><script>x()</script></body></html>"
        XCTAssertEqual(convert(html).markdown, "")
        XCTAssertTrue(convert(html).imageURLs.isEmpty)
    }
}

final class WebNoteImporterTests: XCTestCase {
    private let png = Data(base64Encoded: """
    iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==
    """)!

    private func page(_ html: String, url: String = "https://example.com/article") async throws -> WebPageImport {
        let fetcher = WebPageFetcher { request in
            (Data(html.utf8),
             makeWebResponse(try XCTUnwrap(request.url),
                             200,
                             ["Content-Type": "text/html; charset=utf-8"]))
        }
        return try await WebNoteImporter(fetcher: fetcher,
                                         imageTransport: { request in
            throw URLError(.badURL)
        })
            .fetchPage(from: try XCTUnwrap(URL(string: url)))
    }

    func testImportKeepsLinksAndStripsTheDuplicateTitle() async throws {
        let html = """
        <html><head><title>Water &amp; You</title></head>
        <body><article>
        <h1>Water &amp; You</h1>
        <p>Save <a href="/guide">water</a>.</p>
        </article></body></html>
        """
        let page = try await page(html)

        XCTAssertEqual(page.title, "Water & You")
        XCTAssertEqual(page.markdown, "Save [water](https://example.com/guide).")
        XCTAssertEqual(page.finalURL, URL(string: "https://example.com/article")!)
        XCTAssertFalse(page.isTruncated)
    }

    func testImportRejectsAPageWithoutProse() async {
        do {
            _ = try await page("<html><body><nav>Menu</nav><script>x()</script></body></html>")
            XCTFail("Expected an empty page error")
        } catch let error as WebFetchError {
            XCTAssertEqual(error, .emptyPage)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testDownloadImagesKeepsOnlyReferencedPicturesAndSkipsFailures() async throws {
        let html = """
        <html><head><title>Gallery</title></head>
        <body><article>
        <p>One <img src="https://example.com/one.png" alt="One">.</p>
        <p>Two <img src="https://example.com/two.png" alt="Two">.</p>
        <p>Three <img src="https://example.com/three.png" alt="Three">.</p>
        </article></body></html>
        """
        let fetcher = WebPageFetcher { request in
            (Data(html.utf8),
             makeWebResponse(try XCTUnwrap(request.url),
                             200,
                             ["Content-Type": "text/html; charset=utf-8"]))
        }
        let png = png
        let importer = WebNoteImporter(fetcher: fetcher,
                                       imageTransport: { request in
            guard let url = request.url else { throw URLError(.badURL) }
            if url.lastPathComponent == "three.png" {
                return (Data(), makeWebResponse(url, 404, [:]))
            }
            return (png,
                    makeWebResponse(url, 200, ["Content-Type": "image/png"]))
        })

        let page = try await importer.fetchPage(from: URL(string: "https://example.com")!)
        let markdown = page.markdown.replacingOccurrences(of: "three.png", with: "")
        let images = await importer.downloadImages(referencedIn: markdown, from: page)

        XCTAssertEqual(images.map(\.remoteURL.lastPathComponent), ["one.png", "two.png"])
        XCTAssertEqual(images.first?.fileExtension, "png")
        XCTAssertEqual(images.first?.data, png)
    }

    func testSummaryCleaningRemovesFencesAndARepeatedTitle() {
        let raw = """
        ```markdown
        # Water & You

        Save water.
        ```
        """
        XCTAssertEqual(WebNoteSummary.cleaned(raw, title: "Water & You"), "Save water.")
    }
}

private func makeWebResponse(_ url: URL,
                             _ status: Int,
                             _ headers: [String: String]) -> HTTPURLResponse {
    HTTPURLResponse(url: url,
                    statusCode: status,
                    httpVersion: "HTTP/1.1",
                    headerFields: headers)!
}

@MainActor
final class WebNoteStoreTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vNotesWebTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testCreatesOneNoteWithLocalPicturesAndASourceLine() throws {
        let store = NoteStore(library: LibraryStore(rootURL: root))
        let png = Data(base64Encoded: """
        iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==
        """)!
        let remote = URL(string: "https://example.com/tap.png")!

        let document = try XCTUnwrap(store.createWebNote(
            title: "Water & You",
            sourceTitle: "Water & You",
            markdown: "Save water.\n\n![A tap](\(remote.absoluteString))",
            source: URL(string: "https://example.com/article")!,
            images: [WebNoteImage(remoteURL: remote,
                                  data: png,
                                  fileExtension: "png",
                                  preferredName: "tap")],
            in: nil
        ))

        let file = try XCTUnwrap(document.fileURL)
        let content = store.library.readText(at: file)

        XCTAssertTrue(content.hasPrefix("# Water & You\n\nSave water."), content)
        XCTAssertTrue(content.contains(".assets/"), content)
        XCTAssertFalse(content.contains(remote.absoluteString), content)
        XCTAssertTrue(content.contains("Source: [Water & You](https://example.com/article)"),
                      content)
        XCTAssertEqual(store.openDocuments.count, 1)
        XCTAssertTrue(store.currentDocument === document)

        let assets = AttachmentStore.assetsDirectory(forNoteAt: file)
        XCTAssertTrue(FileManager.default.fileExists(atPath: assets.path))
    }
}
