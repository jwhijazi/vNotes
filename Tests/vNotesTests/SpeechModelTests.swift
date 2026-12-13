import XCTest
@testable import vNotesKit

final class SpeechModelTests: XCTestCase {
    func testCatalogOffersKokoroAndPhonon() {
        XCTAssertEqual(SpeechModelCatalog.all.count, 3)
        XCTAssertEqual(SpeechModelCatalog.defaultModelID, SpeechModelCatalog.kokoro.id)
        XCTAssertEqual(SpeechModelCatalog.kokoro.engine, .kokoro)
        XCTAssertTrue(SpeechModelCatalog.kokoro.supportsSpeed)
        XCTAssertEqual(SpeechModelCatalog.kokoro.languages.map(\.id), ["en"])

        XCTAssertEqual(SpeechModelCatalog.phononMultilingual.engine, .phonon)
        XCTAssertEqual(SpeechModelCatalog.phononMultilingual.languages.map(\.id),
                       ["en", "fr", "de", "es", "pt"])
        XCTAssertFalse(SpeechModelCatalog.phononMultilingual.supportsSpeed)

        XCTAssertEqual(SpeechModelCatalog.phononArabic.languages.map(\.id), ["ar"])
        XCTAssertFalse(SpeechModelCatalog.phononArabic.supportsSpeed)
    }

    func testPhononModelsHaveHostedZipAndChecksum() throws {
        for model in [SpeechModelCatalog.phononMultilingual, SpeechModelCatalog.phononArabic] {
            XCTAssertNotNil(model.downloadURL)
            XCTAssertEqual(model.downloadSHA256?.count, 64)
            XCTAssertGreaterThan(model.downloadSize, 0)
            XCTAssertEqual(model.license, "CC BY-NC 4.0")
            XCTAssertNotNil(model.licenseURL)
        }
    }

    func testPhononVoiceParsesLocaleAndName() {
        let french = SpeechVoice.phononVoice(id: "fr-FR · Coralie")
        XCTAssertEqual(french.id, "fr-FR · Coralie")
        XCTAssertEqual(french.name, "Coralie")
        XCTAssertEqual(french.accent, "French")
        XCTAssertEqual(french.language, "fr")
        XCTAssertEqual(french.languageCode, "fr")

        let arabic = SpeechVoice.phononVoice(id: "ar · Asma")
        XCTAssertEqual(arabic.name, "Asma")
        XCTAssertEqual(arabic.accent, "Arabic")
        XCTAssertEqual(arabic.languageCode, "ar")
    }

    func testKokoroVoicesShareTheEnglishLanguageCode() {
        XCTAssertEqual(SpeechVoiceCatalog.voice(id: "af_heart")?.languageCode, "en")
        XCTAssertEqual(SpeechVoiceCatalog.voice(id: "bf_alice")?.languageCode, "en")
    }
}

@MainActor
final class SpeechPreferencesTests: XCTestCase {
    private func makePreferences() -> (Preferences, UserDefaults, String) {
        let suite = "vNotesSpeechTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (Preferences(defaults: defaults), defaults, suite)
    }

    func testSwitchingModelsKeepsVoiceAndLanguage() {
        let (prefs, defaults, suite) = makePreferences()
        defer { defaults.removePersistentDomain(forName: suite) }

        prefs.speechModelID = SpeechModelCatalog.kokoro.id
        prefs.speechVoice = "af_heart"
        prefs.speechLanguage = "en"

        prefs.speechModelID = SpeechModelCatalog.phononArabic.id
        XCTAssertEqual(prefs.speechLanguage, "ar")
        prefs.speechVoice = "ar · Asma"

        prefs.speechModelID = SpeechModelCatalog.phononMultilingual.id
        XCTAssertEqual(prefs.speechLanguage, "en")
        prefs.speechLanguage = "fr"
        prefs.speechVoice = "fr-FR · Coralie"

        prefs.speechModelID = SpeechModelCatalog.kokoro.id
        XCTAssertEqual(prefs.speechVoice, "af_heart")
        XCTAssertEqual(prefs.speechLanguage, "en")

        prefs.speechModelID = SpeechModelCatalog.phononArabic.id
        XCTAssertEqual(prefs.speechVoice, "ar · Asma")
        XCTAssertEqual(prefs.speechLanguage, "ar")
    }

    func testLegacyKokoroVoiceIsMigrated() {
        let (_, defaults, suite) = makePreferences()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("bf_alice", forKey: "vnotes.speech.voice")
        let prefs = Preferences(defaults: defaults)
        XCTAssertEqual(prefs.speechModelID, SpeechModelCatalog.kokoro.id)
        XCTAssertEqual(prefs.speechVoice, "bf_alice")
    }

    func testUnknownStoredModelFallsBackToKokoro() {
        let (_, defaults, suite) = makePreferences()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("no-such-model", forKey: "vnotes.speech.model")
        let prefs = Preferences(defaults: defaults)
        XCTAssertEqual(prefs.speechModelID, SpeechModelCatalog.kokoro.id)
    }

    func testLanguageFallsBackWhenModelDoesNotSpeakIt() {
        let (prefs, defaults, suite) = makePreferences()
        defer { defaults.removePersistentDomain(forName: suite) }
        prefs.speechModelID = SpeechModelCatalog.kokoro.id
        prefs.speechLanguage = "fr"
        XCTAssertEqual(prefs.selectedSpeechLanguage, "en")
    }
}
