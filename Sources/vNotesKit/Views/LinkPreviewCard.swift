import SwiftUI

/// The small card shown when a link in the preview is hovered.
@MainActor
struct LinkPreviewCard: View {
    let url: URL
    let onSizeChange: (CGSize) -> Void

    @StateObject private var loader: LinkPreviewLoader
    @Environment(\.openURL) private var openURL

    init(url: URL, onSizeChange: @escaping (CGSize) -> Void) {
        self.url = url
        self.onSizeChange = onSizeChange
        _loader = StateObject(wrappedValue: LinkPreviewLoader(url: url))
    }

    init(url: URL,
         preview: LinkPreview,
         onSizeChange: @escaping (CGSize) -> Void = { _ in }) {
        self.url = url
        self.onSizeChange = onSizeChange
        _loader = StateObject(wrappedValue: LinkPreviewLoader(preview: preview))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
            Divider()
            HStack(spacing: 8) {
                Button("Open Link") { openURL(url) }
                    .buttonStyle(.bordered)
                Spacer(minLength: 8)
                Text(url.absoluteString)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: LinkPreviewSizeKey.self, value: proxy.size)
            }
        )
        .onPreferenceChange(LinkPreviewSizeKey.self) { size in
            onSizeChange(size)
        }
        .task { await loader.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch loader.state {
        case .loading:
            loading
        case .loaded(let preview):
            loaded(preview)
        case .unsupported:
            message("Preview unavailable for insecure links.", systemImage: "lock.slash")
        case .failed:
            message("Preview unavailable.", systemImage: "globe")
        }
    }

    private var loading: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text("Loading preview…")
                    .font(.callout)
                Text(url.absoluteString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private func loaded(_ preview: LinkPreview) -> some View {
        HStack(alignment: .top, spacing: 10) {
            thumbnail(preview.imageURL)
            VStack(alignment: .leading, spacing: 3) {
                if let site = preview.siteName {
                    Text(site)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(preview.title)
                    .font(.headline)
                    .lineLimit(2)
                if let description = preview.description {
                    Text(description)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
        }
    }

    private func message(_ text: String, systemImage: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tertiary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .font(.callout)
                Text(url.absoluteString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private func thumbnail(_ imageURL: URL?) -> some View {
        Group {
            if let imageURL {
                AsyncImage(url: imageURL) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Palette.accent.opacity(0.12))
            Image(systemName: "globe")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(Palette.accentText)
        }
    }
}

private struct LinkPreviewSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero

    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}
