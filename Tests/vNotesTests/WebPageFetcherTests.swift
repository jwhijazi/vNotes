import XCTest
@testable import vNotesKit

final class WebPageFetcherTests: XCTestCase {
    func testFetchesAndExtractsAPage() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/page"))
        let html = """
        <html><head><title>Example</title></head>
        <body><article><p>Hello <b>world</b>.</p></article></body></html>
        """
        let fetcher = WebPageFetcher { request in
            (Data(html.utf8),
             makeHTTPResponse(try XCTUnwrap(request.url),
                              200,
                              ["Content-Type": "text/html; charset=utf-8"]))
        }

        let page = try await fetcher.fetch(url)

        XCTAssertEqual(page.finalURL, url)
        XCTAssertEqual(page.title, "Example")
        XCTAssertEqual(page.text, "Hello world.")
        XCTAssertEqual(page.wordCount, 2)
        XCTAssertFalse(page.isTruncated)
    }

    func testInsecureURLIsRejectedBeforeTheNetwork() async {
        let box = RequestBox()
        let fetcher = WebPageFetcher { request in
            box.append(request)
            return (Data(), makeHTTPResponse(request.url!, 200))
        }

        do {
            _ = try await fetcher.fetch(try XCTUnwrap(URL(string: "http://example.com")))
            XCTFail("Expected an insecure URL error")
        } catch let error as WebFetchError {
            XCTAssertEqual(error, .insecureURL)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(box.requests.isEmpty)
    }

    func testBlockedHostIsRejectedBeforeTheNetwork() async {
        let box = RequestBox()
        let fetcher = WebPageFetcher { request in
            box.append(request)
            return (Data(), makeHTTPResponse(request.url!, 200))
        }

        do {
            _ = try await fetcher.fetch(try XCTUnwrap(URL(string: "https://127.0.0.1/secret")))
            XCTFail("Expected a blocked host error")
        } catch let error as WebFetchError {
            XCTAssertEqual(error, .blockedHost)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(box.requests.isEmpty)
    }

    func testRedirectToABlockedHostIsRejected() async {
        let start = try! XCTUnwrap(URL(string: "https://example.com/start"))
        let box = RequestBox()
        let fetcher = WebPageFetcher { request in
            box.append(request)
            return (Data(),
                    makeHTTPResponse(try! XCTUnwrap(request.url),
                                     302,
                                     ["Location": "https://127.0.0.1/secret"]))
        }

        do {
            _ = try await fetcher.fetch(start)
            XCTFail("Expected a blocked host error")
        } catch let error as WebFetchError {
            XCTAssertEqual(error, .blockedHost)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertEqual(box.requests.count, 1)
    }

    func testTooManyRedirects() async {
        let fetcher = WebPageFetcher { request in
            let url = try! XCTUnwrap(request.url)
            let next = URL(string: "https://example.com/\(UUID().uuidString)")!
            return (Data(), makeHTTPResponse(url, 302, ["Location": next.absoluteString]))
        }

        do {
            _ = try await fetcher.fetch(try! XCTUnwrap(URL(string: "https://example.com")))
            XCTFail("Expected a redirect error")
        } catch let error as WebFetchError {
            XCTAssertEqual(error, .tooManyRedirects)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testUnsupportedContentType() async {
        let fetcher = WebPageFetcher { request in
            (Data("%PDF".utf8),
             makeHTTPResponse(request.url!, 200, ["Content-Type": "application/pdf"]))
        }

        await assertFetchError(.unsupportedContent, fetcher: fetcher)
    }

    func testOversizedPage() async {
        let fetcher = WebPageFetcher { request in
            (Data(repeating: 65, count: WebPageFetcher.maxBytes + 1),
             makeHTTPResponse(request.url!, 200, ["Content-Type": "text/plain"]))
        }

        await assertFetchError(.pageTooLarge, fetcher: fetcher)
    }

    func testEmptyPage() async {
        let fetcher = WebPageFetcher { request in
            (Data(), makeHTTPResponse(request.url!, 200, ["Content-Type": "text/html"]))
        }

        await assertFetchError(.emptyPage, fetcher: fetcher)
    }

    func testNetworkErrorIsPhrasedForPeople() async {
        let fetcher = WebPageFetcher { _ in
            throw URLError(.notConnectedToInternet)
        }

        do {
            _ = try await fetcher.fetch(try XCTUnwrap(URL(string: "https://example.com")))
            XCTFail("Expected a network error")
        } catch let error as WebFetchError {
            XCTAssertEqual(error, .network("You're offline."))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Helpers

    private func assertFetchError(_ expected: WebFetchError,
                                  fetcher: WebPageFetcher,
                                  file: StaticString = #filePath,
                                  line: UInt = #line) async {
        do {
            _ = try await fetcher.fetch(try XCTUnwrap(URL(string: "https://example.com")))
            XCTFail("Expected \(expected)", file: file, line: line)
        } catch let error as WebFetchError {
            XCTAssertEqual(error, expected, file: file, line: line)
        } catch {
            XCTFail("Unexpected error: \(error)", file: file, line: line)
        }
    }
}

private func makeHTTPResponse(_ url: URL,
                              _ status: Int,
                              _ headers: [String: String] = [:]) -> HTTPURLResponse {
    HTTPURLResponse(url: url,
                    statusCode: status,
                    httpVersion: "HTTP/1.1",
                    headerFields: headers)!
}

private final class RequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [URLRequest] = []

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func append(_ request: URLRequest) {
        lock.lock()
        defer { lock.unlock() }
        stored.append(request)
    }
}
