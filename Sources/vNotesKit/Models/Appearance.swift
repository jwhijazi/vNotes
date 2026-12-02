import SwiftUI
import AppKit

/// The appearance the person picked in Settings > Appearance.
///
/// `system` follows the Mac, so the app changes when the Mac changes.
/// `light` and `dark` pin the app to one palette. [HIG Dark Mode]
public enum Appearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    /// The name shown in Settings.
    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// A short line explaining what this choice does.
    public var explanation: String {
        switch self {
        case .system:
            return "vNotes follows the light or dark appearance of your Mac, and changes with it."
        case .light:
            return "vNotes always uses the light appearance, even when your Mac is in dark mode."
        case .dark:
            return "vNotes always uses the dark appearance, even when your Mac is in light mode."
        }
    }

    /// The SF Symbol that stands for this choice in Settings.
    public var systemImage: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon.stars"
        }
    }

    /// The color scheme to force on the app's scenes, or `nil` to follow the
    /// Mac.
    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// The accent the person picked in Settings > Appearance.
///
/// `system` follows the Mac. The brand accents are vNotes-only colors and never
/// change the window, sidebar, editor, or text backgrounds.
public enum AccentChoice: String, CaseIterable, Identifiable {
    case system
    case plum
    case garnet
    case ocean
    case forest
    case amber
    case rose

    public var id: String { rawValue }

    /// The name shown in Settings.
    public var displayName: String {
        switch self {
        case .system: return "System"
        case .plum: return "Plum"
        case .garnet: return "Garnet"
        case .ocean: return "Ocean"
        case .forest: return "Forest"
        case .amber: return "Amber"
        case .rose: return "Rose"
        }
    }

    /// A short line explaining what this choice does.
    public var explanation: String {
        switch self {
        case .system:
            return "Follows the accent color you chose for your Mac."
        case .plum:
            return "A deep violet accent for selection, links, and the caret."
        case .garnet:
            return "A muted wine accent, kept distinct from destructive red."
        case .ocean:
            return "A deep blue-green accent for selection, links, and the caret."
        case .forest:
            return "A calm green accent for selection, links, and the caret."
        case .amber:
            return "A warm gold accent for selection, links, and the caret."
        case .rose:
            return "A soft rose accent, kept distinct from destructive red."
        }
    }

    /// The accent fill. System follows the Mac; the brand accents ship light,
    /// dark, and Increase Contrast variants.
    public var baseNSColor: NSColor {
        switch self {
        case .system:
            return .controlAccentColor
        case .plum:
            return Self.dynamicColor(name: "vNotesPlumAccent",
                                     light: 0x7A4FD0,
                                     dark: 0x7C5CE0,
                                     highContrastLight: 0x5B2FB0,
                                     highContrastDark: 0xC4B5FD)
        case .garnet:
            return Self.dynamicColor(name: "vNotesGarnetAccent",
                                     light: 0x8E3B50,
                                     dark: 0xB25C70,
                                     highContrastLight: 0x6E2438,
                                     highContrastDark: 0xE0A0B0)
        case .ocean:
            return Self.dynamicColor(name: "vNotesOceanAccent",
                                     light: 0x1F6F8B,
                                     dark: 0x5FB3D0,
                                     highContrastLight: 0x15536A,
                                     highContrastDark: 0x9AD8EA)
        case .forest:
            return Self.dynamicColor(name: "vNotesForestAccent",
                                     light: 0x2F6B4F,
                                     dark: 0x6FB890,
                                     highContrastLight: 0x1F4F39,
                                     highContrastDark: 0xA6E0BE)
        case .amber:
            return Self.dynamicColor(name: "vNotesAmberAccent",
                                     light: 0xD99A2B,
                                     dark: 0xE0AE4A,
                                     highContrastLight: 0x7A5200,
                                     highContrastDark: 0xF2D27A)
        case .rose:
            return Self.dynamicColor(name: "vNotesRoseAccent",
                                     light: 0xA84A6A,
                                     dark: 0xD98AA5,
                                     highContrastLight: 0x7F2F4C,
                                     highContrastDark: 0xF2B3C5)
        }
    }

    /// The color shown in the Settings swatch.
    public var swatchColor: Color { Color(nsColor: baseNSColor) }

    private static func dynamicColor(name: NSColor.Name,
                                     light: UInt32,
                                     dark: UInt32,
                                     highContrastLight: UInt32,
                                     highContrastDark: UInt32) -> NSColor {
        NSColor(name: name) { appearance in
            switch appearance.bestMatch(from: [.accessibilityHighContrastDarkAqua,
                                               .accessibilityHighContrastAqua,
                                               .darkAqua,
                                               .aqua]) {
            case .accessibilityHighContrastDarkAqua:
                return NSColor(hex: highContrastDark)
            case .accessibilityHighContrastAqua:
                return NSColor(hex: highContrastLight)
            case .darkAqua:
                return NSColor(hex: dark)
            default:
                return NSColor(hex: light)
            }
        }
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

/// The saved appearance and accent choices.
///
/// The choices live in `UserDefaults` so they apply before the first window
/// draws. `ThemeStore.shared` is the one place that reads and writes them.
@MainActor
public final class ThemeStore: ObservableObject {
    public static let shared = ThemeStore()

    private static let key = "vnotes.appearance"
    private static let accentKey = "vnotes.accent"

    private let defaults: UserDefaults

    /// The current choice. Setting it writes to disk and repaints the app.
    @Published public var appearance: Appearance {
        didSet {
            guard appearance != oldValue else { return }
            defaults.set(appearance.rawValue, forKey: Self.key)
        }
    }

    /// The current accent. Setting it writes to disk and repaints the app.
    @Published public var accent: AccentChoice {
        didSet {
            guard accent != oldValue else { return }
            defaults.set(accent.rawValue, forKey: Self.accentKey)
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let raw = defaults.string(forKey: Self.key) ?? Appearance.system.rawValue
        appearance = Appearance(rawValue: raw) ?? .system
        let accentRaw = defaults.string(forKey: Self.accentKey) ?? AccentChoice.system.rawValue
        accent = AccentChoice(rawValue: accentRaw) ?? .system
    }

    /// The scheme the app's scenes should use.
    public var colorScheme: ColorScheme? { appearance.colorScheme }

    /// Puts the app back to following the Mac.
    public func resetToDefault() {
        appearance = .system
        accent = .system
    }
}

/// The color tokens the app's own parts read.
///
/// The app keeps Apple's look, so these start from the system colors and
/// only name the few values the app sets itself. [HIG Color]
@MainActor
public enum Palette {
    /// The chosen accent, used for selection, links, and filled controls.
    ///
    /// System follows the accent the person chose for their Mac; the brand
    /// accents tint vNotes only.
    public static var accent: Color { Color(nsColor: accentNSColor) }

    /// The chosen accent as an AppKit color, for text views that cannot read a
    /// SwiftUI `Color`.
    public static var accentNSColor: NSColor { ThemeStore.shared.accent.baseNSColor }

    /// Text and symbols drawn on an accent fill.
    ///
    /// Computed from the accent's luminance: yellow, green, mint, orange, and
    /// teal get dark text; blue, red, purple, and indigo get light text. Never
    /// a fixed white.
    public static var onAccent: Color {
        Color(nsColor: AccentColor.onAccent(for: accentNSColor))
    }

    /// Accent-colored text. A deep shade in light mode, a light shade in dark,
    /// adjusted to meet 4.5:1 against the window background.
    ///
    /// Reads the app's effective appearance. A view that forces its own scheme
    /// should call `AccentColor.text(for:isDark:)` with its environment.
    public static var accentText: Color {
        let isDark = NSApp?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return Color(nsColor: AccentColor.text(for: accentNSColor, isDark: isDark))
    }
}

/// The color math behind `Palette.onAccent` and `Palette.accentText`.
///
/// Split out so tests can check the contrast rules with known colors instead
/// of whichever accent the person running the tests has chosen.
enum AccentColor {
    /// Black or white, whichever reads better on `accent`.
    ///
    /// A 0.3 luminance line puts blue, red, purple, and indigo on white text,
    /// and yellow, green, mint, orange, and teal on black text.
    static func onAccent(for accent: NSColor) -> NSColor {
        relativeLuminance(of: accent) > 0.3 ? .black : .white
    }

    /// A text shade of `accent` against the light or dark window background.
    ///
    /// The accent is mixed toward black in light mode and toward white in dark
    /// mode until it clears 4.5:1. A second pass keeps the result on the deep
    /// side in light mode and the light side in dark mode even when the base
    /// accent already passes.
    static func text(for accent: NSColor, isDark: Bool) -> NSColor {
        let background = windowBackground(isDark: isDark)
        let targetLuminance: CGFloat = isDark ? 0.35 : 0.18
        guard let base = accent.usingColorSpace(.sRGB) else {
            return isDark ? .white : .black
        }

        var color = base
        var amount: CGFloat = 0
        while contrastRatio(color, against: background) < 4.5 && amount < 1 {
            amount += 0.05
            color = mixed(base, with: isDark ? .white : .black, amount: amount)
        }

        if isDark, relativeLuminance(of: color) < targetLuminance {
            color = mixed(base, with: .white, amount: 0.35)
        } else if !isDark, relativeLuminance(of: color) > targetLuminance {
            color = mixed(base, with: .black, amount: 0.35)
        }
        return color
    }

    /// The system window background, resolved in the requested appearance.
    static func windowBackground(isDark: Bool) -> NSColor {
        let name: NSAppearance.Name = isDark ? .darkAqua : .aqua
        guard let appearance = NSAppearance(named: name) else {
            return isDark ? .black : .white
        }
        var resolved = isDark ? NSColor.black : NSColor.white
        appearance.performAsCurrentDrawingAppearance {
            resolved = NSColor.windowBackgroundColor.usingColorSpace(.sRGB) ?? resolved
        }
        return resolved
    }

    static func contrastRatio(_ color: NSColor, against background: NSColor) -> CGFloat {
        let first = relativeLuminance(of: color)
        let second = relativeLuminance(of: background)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    static func relativeLuminance(of color: NSColor) -> CGFloat {
        guard let rgb = color.usingColorSpace(.sRGB) else { return 0 }
        func linear(_ component: CGFloat) -> CGFloat {
            component <= 0.03928
                ? component / 12.92
                : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb.redComponent)
            + 0.7152 * linear(rgb.greenComponent)
            + 0.0722 * linear(rgb.blueComponent)
    }

    private static func mixed(_ color: NSColor, with target: NSColor, amount: CGFloat) -> NSColor {
        guard let base = color.usingColorSpace(.sRGB),
              let target = target.usingColorSpace(.sRGB) else { return color }
        let t = min(max(amount, 0), 1)
        return NSColor(
            srgbRed: base.redComponent + (target.redComponent - base.redComponent) * t,
            green: base.greenComponent + (target.greenComponent - base.greenComponent) * t,
            blue: base.blueComponent + (target.blueComponent - base.blueComponent) * t,
            alpha: 1
        )
    }
}

public extension View {
    /// Tints the scene with the app's accent color.
    @MainActor
    func themed() -> some View {
        tint(Palette.accent)
    }

    /// Forces the app's saved appearance onto this view, when the person
    /// pinned the app to light or dark instead of following the Mac.
    func applyAppearance(_ appearance: Appearance) -> some View {
        preferredColorScheme(appearance.colorScheme)
    }
}
