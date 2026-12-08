import AppKit
import SwiftUI

/// A neutral ticket beside a provider name. It is decorative: the name is
/// always shown in text, so the mark never carries meaning alone.
///
/// Bundled marks are monochrome templates, so they follow light, dark, and
/// Increase Contrast. Providers without an asset fall back to two letters.
struct ProviderMark: View {
    let provider: AssistantProvider

    var body: some View {
        Group {
            if let logoName = provider.logoName,
               let image = ProviderLogo.image(named: logoName) {
                Image(nsImage: image)
                    .resizable()
                    .renderingMode(.template)
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(.secondary)
                    .padding(3)
            } else {
                Text(provider.monogram)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(width: 20, height: 20)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .accessibilityHidden(true)
    }
}

/// A small logo for a menu label. Falls back to the preset's SF Symbol.
struct ProviderLogoIcon: View {
    let name: String?
    let fallbackSymbol: String

    var body: some View {
        if let name, let image = ProviderLogo.image(named: name) {
            Image(nsImage: image)
                .resizable()
                .renderingMode(.template)
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 14, height: 14)
        } else {
            Image(systemName: fallbackSymbol)
        }
    }
}

/// Loads the bundled provider SVGs once. The marks are template images, so
/// the app tint controls them and no per-theme asset is needed.
@MainActor
enum ProviderLogo {
    private static var cache: [String: NSImage] = [:]
    private static var brandCache: [String: NSImage] = [:]

    static func image(named name: String) -> NSImage? {
        if let cached = cache[name] {
            return cached
        }

        guard let url = url(named: name),
              let image = NSImage(contentsOf: url) else {
            return nil
        }

        image.isTemplate = true
        cache[name] = image
        return image
    }

    /// Loads a bundled brand mark in its original colors. Search provider
    /// logos are multi-color marks, so they must not be template images.
    static func brandImage(named name: String) -> NSImage? {
        if let cached = brandCache[name] {
            return cached
        }

        guard let url = url(named: name),
              let image = NSImage(contentsOf: url) else {
            return nil
        }

        image.isTemplate = false
        brandCache[name] = image
        return image
    }

    private static func url(named name: String) -> URL? {
        Bundle.module.url(forResource: name,
                          withExtension: "svg",
                          subdirectory: "Logos")
            ?? Bundle.module.url(forResource: name, withExtension: "svg")
    }
}
