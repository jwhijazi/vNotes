import AppKit
import SwiftUI

/// A small brand mark for a search provider. Marks from svglogos.dev keep
/// their brand colors; SerpApi has no mark there and uses its SF Symbol.
struct WebSearchProviderLogo: View {
    let provider: WebSearchProvider
    var size: CGFloat = 18

    var body: some View {
        Group {
            if let name = provider.logoName,
               let image = ProviderLogo.brandImage(named: name) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(1.5)
            } else {
                Image(systemName: provider.systemImage)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
                    .padding(size * 0.18)
            }
        }
        .frame(width: size, height: size)
        .background(
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .accessibilityHidden(true)
    }
}
