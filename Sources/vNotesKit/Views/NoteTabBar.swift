import AppKit
import SwiftUI

/// The strip of open notes above the editor.
///
/// A tab is a note, not a saved window state. Selecting one keeps the other
/// notes open, so unsaved text and their scroll positions stay where they were.
struct NoteTabBar: View {
    @EnvironmentObject private var store: NoteStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPlusHovered = false
    @State private var isLeftCornerHovered = false
    @State private var isRightCornerHovered = false
    @State private var scrollPosition = ScrollPosition(idType: UUID.self, x: 0)
    @State private var scrollOffset: CGFloat = 0
    @State private var maxScrollOffset: CGFloat = 0

    /// How far into a corner the pointer must travel before its arrow shows.
    private let cornerRevealWidth: CGFloat = 48
    private let scrollStep: CGFloat = 220

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 4) {
                ZStack(alignment: .leading) {
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) {
                            ForEach(store.openDocuments) { document in
                                NoteTab(
                                    document: document,
                                    isSelected: document.id == store.currentDocument?.id,
                                    onSelect: { store.selectDocument(document) },
                                    onClose: { store.close(id: document.id) }
                                )
                                .id(document.id)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }
                    .scrollIndicators(.never)
                    .scrollPosition($scrollPosition)
                    .onScrollGeometryChange(for: CGFloat.self) { geometry in
                        geometry.contentOffset.x
                    } action: { _, offset in
                        scrollOffset = offset
                    }
                    .onScrollGeometryChange(for: CGFloat.self) { geometry in
                        max(0, geometry.contentSize.width - geometry.containerSize.width)
                    } action: { _, maxOffset in
                        maxScrollOffset = maxOffset
                    }
                    .onChange(of: store.currentDocument?.id) { _, id in
                        guard let id else { return }
                        scrollPosition.scrollTo(id: id, anchor: .center)
                    }
                    .onAppear {
                        guard let id = store.currentDocument?.id else { return }
                        scrollPosition.scrollTo(id: id, anchor: .center)
                    }

                    scrollArrow(.left)
                        .padding(.leading, 4)
                        .opacity(showsLeftArrow ? 1 : 0)
                        .allowsHitTesting(showsLeftArrow)
                }

                plusButton

                scrollArrow(.right)
                    .padding(.trailing, 4)
                    .opacity(showsRightArrow ? 1 : 0)
                    .allowsHitTesting(showsRightArrow)
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    isLeftCornerHovered = location.x < cornerRevealWidth
                    isRightCornerHovered = location.x > proxy.size.width - cornerRevealWidth
                case .ended:
                    isLeftCornerHovered = false
                    isRightCornerHovered = false
                }
            }
        }
        .frame(height: 34)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var hasOverflow: Bool {
        maxScrollOffset > 0.5
    }

    private var showsLeftArrow: Bool {
        hasOverflow && isLeftCornerHovered
    }

    private var showsRightArrow: Bool {
        hasOverflow && isRightCornerHovered
    }

    private var plusButton: some View {
        Button {
            store.newNote()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isPlusHovered ? Color.primary.opacity(0.06) : Color.clear)
        )
        .onHover { isPlusHovered = $0 }
        .help("New Note (Command-N)")
        .accessibilityLabel("New Note")
    }

    private func scrollArrow(_ direction: ScrollDirection) -> some View {
        Button {
            scrollTabs(by: direction == .left ? -scrollStep : scrollStep)
        } label: {
            Image(systemName: direction == .left ? "chevron.left" : "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
        )
        .disabled(direction == .left ? !canScrollLeft : !canScrollRight)
        .help(direction == .left ? "Scroll tabs left" : "Scroll tabs right")
        .accessibilityLabel(direction == .left ? "Scroll tabs left" : "Scroll tabs right")
    }

    private var canScrollLeft: Bool {
        hasOverflow && scrollOffset > 0.5
    }

    private var canScrollRight: Bool {
        hasOverflow && scrollOffset < maxScrollOffset - 0.5
    }

    private func scrollTabs(by delta: CGFloat) {
        let target = min(max(scrollOffset + delta, 0), maxScrollOffset)
        guard abs(target - scrollOffset) > 0.5 else { return }

        if reduceMotion {
            scrollPosition.scrollTo(x: target)
        } else {
            withAnimation(.smooth) {
                scrollPosition.scrollTo(x: target)
            }
        }
    }
}

private enum ScrollDirection {
    case left, right
}

private struct NoteTab: View {
    @EnvironmentObject private var store: NoteStore
    @ObservedObject private var speech = SpeechService.shared
    @ObservedObject var document: NoteDocument
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isSelected: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    private var isSpeaking: Bool {
        guard let url = document.fileURL?.standardizedFileURL,
              let speaking = speech.speakingNoteURL?.standardizedFileURL else { return false }
        return url == speaking
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onSelect) {
                HStack(spacing: 6) {
                    Image(systemName: isSpeaking ? "waveform" : "doc.text")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isSpeaking || isSelected ? Palette.accent : Color.secondary)
                        .symbolEffect(.variableColor.iterative.reversing,
                                      isActive: isSpeaking && !reduceMotion)

                    Text(document.displayTitle)
                        .font(.callout)
                        .fontWeight(isSelected ? .medium : .regular)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .layoutPriority(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isSpeaking ? "Reading aloud: \(document.displayTitle)" : document.displayTitle)
            .accessibilityLabel(isSpeaking
                                ? "\(document.displayTitle), reading aloud"
                                : "\(document.displayTitle) tab")
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isHovered || isSelected ? 1 : 0)
            .allowsHitTesting(isHovered || isSelected)
            .help("Close “\(document.displayTitle)”")
            .accessibilityLabel("Close \(document.displayTitle)")
        }
        .padding(.leading, 8)
        .padding(.trailing, 2)
        .frame(height: 26)
        .frame(minWidth: 120, maxWidth: 220, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(background)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(border, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Close Tab") { onClose() }

            Button("Close Other Tabs") {
                store.closeOtherTabs(keeping: document)
            }
            .disabled(store.openDocuments.count < 2)

            if let url = document.fileURL {
                Divider()
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
        }
    }

    private var background: Color {
        if isSelected {
            return Color.primary.opacity(0.08)
        }
        return isHovered ? Color.primary.opacity(0.06) : .clear
    }

    private var border: Color {
        isSelected ? Color.primary.opacity(0.12) : .clear
    }
}
