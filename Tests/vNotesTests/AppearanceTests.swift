import AppKit
import XCTest
@testable import vNotesKit

/// The saved appearance choice: it survives a relaunch, it reads the Mac when
/// the person picks System, and it can go back to the default.
@MainActor
final class AppearanceTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suite = "vNotesAppearanceTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testDefaultsToSystem() {
        let defaults = makeDefaults()
        let store = ThemeStore(defaults: defaults)
        XCTAssertEqual(store.appearance, .system)
        XCTAssertNil(store.colorScheme, "System must let the Mac decide")
    }

    func testPinnedAppearanceForcesItsScheme() {
        let defaults = makeDefaults()
        let store = ThemeStore(defaults: defaults)

        store.appearance = .dark
        XCTAssertEqual(store.colorScheme, .dark)

        store.appearance = .light
        XCTAssertEqual(store.colorScheme, .light)
    }

    func testChoiceSurvivesARelaunch() {
        let defaults = makeDefaults()
        ThemeStore(defaults: defaults).appearance = .dark

        let relaunched = ThemeStore(defaults: defaults)
        XCTAssertEqual(relaunched.appearance, .dark)
    }

    func testUnknownStoredValueFallsBackToSystem() {
        let defaults = makeDefaults()
        defaults.set("chartreuse", forKey: "vnotes.appearance")
        XCTAssertEqual(ThemeStore(defaults: defaults).appearance, .system)
    }

    func testResetToDefaultFollowsTheMacAgain() {
        let defaults = makeDefaults()
        let store = ThemeStore(defaults: defaults)
        store.appearance = .dark
        store.resetToDefault()
        XCTAssertEqual(store.appearance, .system)
        XCTAssertEqual(ThemeStore(defaults: defaults).appearance, .system)
    }

    func testEveryAppearanceHasANameAndASymbol() {
        for appearance in Appearance.allCases {
            XCTAssertFalse(appearance.displayName.isEmpty)
            XCTAssertFalse(appearance.explanation.isEmpty)
            XCTAssertFalse(appearance.systemImage.isEmpty)
        }
    }

    func testDefaultAccentIsSystem() {
        XCTAssertEqual(ThemeStore(defaults: makeDefaults()).accent, .system)
    }

    func testAccentSurvivesARelaunch() {
        let defaults = makeDefaults()
        ThemeStore(defaults: defaults).accent = .garnet

        XCTAssertEqual(ThemeStore(defaults: defaults).accent, .garnet)
    }

    func testResetRestoresSystemAccent() {
        let store = ThemeStore(defaults: makeDefaults())
        store.accent = .plum
        store.resetToDefault()

        XCTAssertEqual(store.accent, .system)
    }

    func testEveryAccentHasANameAndExplanation() {
        for accent in AccentChoice.allCases {
            XCTAssertFalse(accent.displayName.isEmpty)
            XCTAssertFalse(accent.explanation.isEmpty)
        }
    }

    func testBrandAccentsMeetContrastInEveryAppearance() {
        let appearances: [(NSAppearance.Name, Bool)] = [
            (.aqua, false),
            (.darkAqua, true),
            (.accessibilityHighContrastAqua, false),
            (.accessibilityHighContrastDarkAqua, true)
        ]

        for accent in AccentChoice.allCases where accent != .system {
            for (name, isDark) in appearances {
                let base = resolved(accent.baseNSColor, appearance: name)
                let onAccent = AccentColor.onAccent(for: base)
                let text = AccentColor.text(for: base, isDark: isDark)
                let background = AccentColor.windowBackground(isDark: isDark)

                XCTAssertGreaterThanOrEqual(
                    AccentColor.contrastRatio(onAccent, against: base), 4.5,
                    "\(accent.displayName) on-accent text in \(name.rawValue)"
                )
                XCTAssertGreaterThanOrEqual(
                    AccentColor.contrastRatio(text, against: background), 4.5,
                    "\(accent.displayName) accent text in \(name.rawValue)"
                )
            }
        }
    }

    private func resolved(_ color: NSColor, appearance name: NSAppearance.Name) -> NSColor {
        guard let appearance = NSAppearance(named: name) else { return color }
        var resolved = color
        appearance.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB) ?? color
        }
        return resolved
    }

    func testOnAccentUsesDarkTextOnLightAccents() {
        XCTAssertEqual(AccentColor.onAccent(for: .systemYellow), .black)
        XCTAssertEqual(AccentColor.onAccent(for: .systemGreen), .black)
    }

    func testOnAccentUsesLightTextOnDarkAccents() {
        XCTAssertEqual(AccentColor.onAccent(for: .systemBlue), .white)
        XCTAssertEqual(AccentColor.onAccent(for: .systemRed), .white)
        XCTAssertEqual(AccentColor.onAccent(for: .systemPurple), .white)
    }

    func testAccentTextMeetsContrastInBothModes() {
        let accents: [NSColor] = [.systemBlue, .systemYellow, .systemGreen, .systemRed, .systemPurple]
        let lightBackground = AccentColor.windowBackground(isDark: false)
        let darkBackground = AccentColor.windowBackground(isDark: true)
        for accent in accents {
            let light = AccentColor.text(for: accent, isDark: false)
            let dark = AccentColor.text(for: accent, isDark: true)
            XCTAssertGreaterThanOrEqual(
                AccentColor.contrastRatio(light, against: lightBackground), 4.5,
                "\(accent) is not readable as text in light mode"
            )
            XCTAssertGreaterThanOrEqual(
                AccentColor.contrastRatio(dark, against: darkBackground), 4.5,
                "\(accent) is not readable as text in dark mode"
            )
        }
    }

    func testAccentTextIsDeepInLightAndLightInDark() {
        let accent = NSColor.systemBlue
        let base = AccentColor.relativeLuminance(of: accent)
        let light = AccentColor.text(for: accent, isDark: false)
        let dark = AccentColor.text(for: accent, isDark: true)

        XCTAssertLessThan(AccentColor.relativeLuminance(of: light), base)
        XCTAssertGreaterThan(AccentColor.relativeLuminance(of: dark), base)
    }
}
