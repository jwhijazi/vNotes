import AppKit
import XCTest
@testable import vNotesKit

@MainActor
final class WebSearchProviderLogoTests: XCTestCase {
    func testBundledBrandMarksLoad() {
        for name in ["brave", "bing", "exa-icon", "tavily"] {
            XCTAssertNotNil(ProviderLogo.brandImage(named: name),
                            "Missing bundled mark \(name)")
        }
    }

    func testBrandMarksKeepTheirColors() {
        let image = ProviderLogo.brandImage(named: "brave")
        XCTAssertNotNil(image)
        XCTAssertFalse(image?.isTemplate ?? true)
    }

    func testEveryProviderWithALogoFindsItInTheBundle() {
        for provider in WebSearchProvider.allCases {
            guard let name = provider.logoName else { continue }
            XCTAssertNotNil(ProviderLogo.brandImage(named: name),
                            "Missing mark for \(provider.displayName)")
        }
    }

    func testSerpApiFallsBackToItsSymbol() {
        XCTAssertNil(WebSearchProvider.serpapi.logoName)
        XCTAssertEqual(WebSearchProvider.serpapi.systemImage, "magnifyingglass")
    }
}
