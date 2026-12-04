import XCTest
@testable import vNotesKit

final class AssistantProviderTests: XCTestCase {
    func testPresetsHaveUniqueIdentifiers() {
        let ids = AssistantProviderPreset.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(ids.first, "ollama")
        XCTAssertEqual(ids.last, "custom")
    }

    func testEveryPresetWithAnAddressUsesHTTP() {
        for preset in AssistantProviderPreset.all where preset.id != "custom" {
            XCTAssertTrue(AssistantProvider.isValidBaseURL(preset.baseURL),
                          "\(preset.name) has an invalid base URL")
        }
    }

    func testCustomProviderStartsEmptyAndOpenAICompatible() {
        let provider = AssistantProviderPreset.custom.makeProvider()
        XCTAssertTrue(provider.baseURL.isEmpty)
        XCTAssertEqual(provider.wireFormat, .openAICompatible)
        XCTAssertEqual(provider.kind, .cloud)
    }

    func testBaseURLIsTrimmedAndTrailingSlashesAreRemoved() {
        var provider = AssistantProviderPreset.openAI.makeProvider()
        provider.baseURL = "  https://api.openai.com/v1///  "
        XCTAssertEqual(provider.normalizedBaseURL, "https://api.openai.com/v1")
    }

    func testHostIncludesThePort() {
        let provider = AssistantProviderPreset.ollama.makeProvider()
        XCTAssertEqual(provider.host, "localhost:11434")
    }

    func testValidationRejectsAnAddressWithoutAScheme() {
        var provider = AssistantProviderPreset.openAI.makeProvider()
        provider.baseURL = "api.openai.com/v1"
        XCTAssertThrowsError(try provider.validate()) { error in
            XCTAssertEqual(error as? AssistantProviderValidationError, .invalidBaseURL)
        }
    }

    func testValidationRejectsAnEmptyName() {
        var provider = AssistantProviderPreset.openAI.makeProvider()
        provider.name = "   "
        XCTAssertThrowsError(try provider.validate()) { error in
            XCTAssertEqual(error as? AssistantProviderValidationError, .emptyName)
        }
    }

    func testMonogramUsesTheFirstTwoLettersOrDigits() {
        var provider = AssistantProviderPreset.lmStudio.makeProvider()
        XCTAssertEqual(provider.monogram, "LM")

        provider.name = "OpenAI"
        XCTAssertEqual(provider.monogram, "OP")

        provider.name = "42"
        XCTAssertEqual(provider.monogram, "42")

        provider.name = ""
        XCTAssertEqual(provider.monogram, "?")
    }
}
