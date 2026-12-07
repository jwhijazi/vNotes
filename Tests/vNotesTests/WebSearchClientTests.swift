import XCTest
@testable import vNotesKit

final class WebSearchClientTests: XCTestCase {
    // MARK: - Requests

    func testBraveRequest() throws {
        let request = try WebSearchClient.request(query: "swift notes",
                                                  provider: .brave,
                                                  apiKey: "key",
                                                  limit: 3)
        XCTAssertEqual(request.url?.host, "api.search.brave.com")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Subscription-Token"), "key")
        let items = try queryItems(request)
        XCTAssertEqual(items["q"], "swift notes")
        XCTAssertEqual(items["count"], "3")
    }

    func testTavilyRequest() throws {
        let request = try WebSearchClient.request(query: "swift notes",
                                                  provider: .tavily,
                                                  apiKey: "key",
                                                  limit: 3)
        XCTAssertEqual(request.url?.absoluteString, "https://api.tavily.com/search")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer key")

        let body = try JSONDecoder().decode(TavilyBody.self,
                                            from: try XCTUnwrap(request.httpBody))
        XCTAssertEqual(body.query, "swift notes")
        XCTAssertEqual(body.max_results, 3)
        XCTAssertEqual(body.api_key, "key")
    }

    func testSerpApiRequest() throws {
        let request = try WebSearchClient.request(query: "swift notes",
                                                  provider: .serpapi,
                                                  apiKey: "key",
                                                  limit: 3)
        XCTAssertEqual(request.url?.host, "serpapi.com")
        let items = try queryItems(request)
        XCTAssertEqual(items["engine"], "google")
        XCTAssertEqual(items["q"], "swift notes")
        XCTAssertEqual(items["num"], "3")
        XCTAssertEqual(items["api_key"], "key")
    }

    func testBingRequest() throws {
        let request = try WebSearchClient.request(query: "swift notes",
                                                  provider: .bing,
                                                  apiKey: "key",
                                                  limit: 3)
        XCTAssertEqual(request.url?.host, "api.bing.microsoft.com")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Ocp-Apim-Subscription-Key"), "key")
        let items = try queryItems(request)
        XCTAssertEqual(items["q"], "swift notes")
        XCTAssertEqual(items["count"], "3")
    }

    func testExaRequest() throws {
        let request = try WebSearchClient.request(query: "swift notes",
                                                  provider: .exa,
                                                  apiKey: "key",
                                                  limit: 3)
        XCTAssertEqual(request.url?.absoluteString, "https://api.exa.ai/search")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "key")

        let body = try JSONDecoder().decode(ExaBody.self,
                                            from: try XCTUnwrap(request.httpBody))
        XCTAssertEqual(body.query, "swift notes")
        XCTAssertEqual(body.numResults, 3)
    }

    // MARK: - Parsing

    func testParsesBraveResultsAndDropsDuplicates() throws {
        let json = """
        {"web":{"results":[
          {"title":"One","url":"https://one.example","description":"first"},
          {"title":"Again","url":"https://one.example","description":"duplicate"},
          {"title":"","url":"https://two.example","description":""}
        ]}}
        """
        let results = try WebSearchClient.parse(Data(json.utf8), provider: .brave)

        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results[0].title, "One")
        XCTAssertEqual(results[0].snippet, "first")
        XCTAssertEqual(results[1].title, "two.example")
    }

    func testParsesTavilyResults() throws {
        let json = """
        {"results":[{"title":"T","url":"https://t.example","content":"body"}]}
        """
        let results = try WebSearchClient.parse(Data(json.utf8), provider: .tavily)
        XCTAssertEqual(results, [WebSearchResult(title: "T",
                                                 url: try XCTUnwrap(URL(string: "https://t.example")),
                                                 snippet: "body")])
    }

    func testParsesSerpApiResults() throws {
        let json = """
        {"organic_results":[{"title":"S","link":"https://s.example","snippet":"snip"}]}
        """
        let results = try WebSearchClient.parse(Data(json.utf8), provider: .serpapi)
        XCTAssertEqual(results.first?.title, "S")
        XCTAssertEqual(results.first?.snippet, "snip")
    }

    func testParsesBingResults() throws {
        let json = """
        {"webPages":{"value":[{"name":"B","url":"https://b.example","snippet":"bs"}]}}
        """
        let results = try WebSearchClient.parse(Data(json.utf8), provider: .bing)
        XCTAssertEqual(results.first?.title, "B")
        XCTAssertEqual(results.first?.snippet, "bs")
    }

    func testParsesExaResults() throws {
        let json = """
        {"results":[{"title":"E","url":"https://e.example","text":"body"}]}
        """
        let results = try WebSearchClient.parse(Data(json.utf8), provider: .exa)
        XCTAssertEqual(results.first?.title, "E")
        XCTAssertEqual(results.first?.snippet, "body")
    }

    func testInvalidJSONIsAnInvalidResponse() {
        XCTAssertThrowsError(
            try WebSearchClient.parse(Data("not json".utf8), provider: .brave)
        ) { error in
            XCTAssertEqual(error as? WebSearchError, .invalidResponse)
        }
    }

    func testResultsCapAtTheLimit() throws {
        let entries = (1...8).map { "{\"title\":\"P\($0)\",\"url\":\"https://p\($0).example\"}" }
        let json = "{\"web\":{\"results\":[\(entries.joined(separator: ","))]}}"
        let results = try WebSearchClient.parse(Data(json.utf8), provider: .brave, limit: 5)
        XCTAssertEqual(results.count, 5)
    }

    // MARK: - Status mapping

    func testUnauthorizedKeyIsMapped() async {
        let client = WebSearchClient { request in
            (Data(), searchHTTPResponse(request.url!, 401))
        }
        do {
            _ = try await client.search("q", provider: .brave, apiKey: "key")
            XCTFail("Expected an unauthorized error")
        } catch let error as WebSearchError {
            XCTAssertEqual(error, .unauthorized)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testRateLimitIsMapped() async {
        let client = WebSearchClient { request in
            (Data(), searchHTTPResponse(request.url!, 429))
        }
        do {
            _ = try await client.search("q", provider: .brave, apiKey: "key")
            XCTFail("Expected a rate limit error")
        } catch let error as WebSearchError {
            XCTAssertEqual(error, .rateLimited)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Helpers

    private func queryItems(_ request: URLRequest) throws -> [String: String] {
        let components = URLComponents(url: try XCTUnwrap(request.url),
                                       resolvingAgainstBaseURL: false)
        return Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map {
            ($0.name, $0.value ?? "")
        })
    }
}

private struct TavilyBody: Decodable {
    let api_key: String
    let query: String
    let max_results: Int
}

private struct ExaBody: Decodable {
    let query: String
    let numResults: Int
}

private func searchHTTPResponse(_ url: URL, _ status: Int) -> HTTPURLResponse {
    HTTPURLResponse(url: url,
                    statusCode: status,
                    httpVersion: "HTTP/1.1",
                    headerFields: nil)!
}
