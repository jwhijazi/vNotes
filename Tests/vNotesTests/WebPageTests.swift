import XCTest
@testable import vNotesKit

final class WebPageTests: XCTestCase {
    func testUserInputGainsHTTPS() {
        XCTAssertEqual(WebURL.parseUserInput("example.com/page")?.absoluteString,
                       "https://example.com/page")
        XCTAssertEqual(WebURL.parseUserInput("https://example.com")?.absoluteString,
                       "https://example.com")
    }

    func testUserInputRejectsInsecureAndEmptyLinks() {
        XCTAssertNil(WebURL.parseUserInput("http://example.com"))
        XCTAssertNil(WebURL.parseUserInput("   "))
        XCTAssertNil(WebURL.parseUserInput("not a link"))
    }

    func testBlockedHosts() {
        let blocked = [
            "localhost", "foo.localhost", "printer.local",
            "127.0.0.1", "10.0.0.5", "172.16.0.1", "172.31.255.255",
            "192.168.1.1", "169.254.1.1", "100.64.0.1", "0.0.0.0",
            "224.0.0.1", "::1", "fe80::1", "fd00::1", "::ffff:127.0.0.1"
        ]
        for host in blocked {
            XCTAssertTrue(WebURL.isBlockedHost(host), host)
        }
    }

    func testPublicHostsAreAllowed() {
        let allowed = [
            "example.com", "api.search.brave.com", "8.8.8.8",
            "172.32.0.1", "192.169.0.1", "2606:4700:4700::1111"
        ]
        for host in allowed {
            XCTAssertFalse(WebURL.isBlockedHost(host), host)
        }
    }

    func testTruncationKeepsWholeLinesAndReportsTheCut() {
        let result = WebText.truncate("one two\nthree four", toWords: 3)
        XCTAssertEqual(result.text, "one two\nthree")
        XCTAssertTrue(result.isTruncated)
    }

    func testShortTextIsNotTruncated() {
        let result = WebText.truncate("one two", toWords: 3)
        XCTAssertEqual(result.text, "one two")
        XCTAssertFalse(result.isTruncated)
    }
}
