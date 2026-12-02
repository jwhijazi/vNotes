import AppKit
import SwiftUI

/// The strip of open notes above the editor.
///
/// A tab is a note, not a saved window state. Selecting one keeps the other
/// notes open, so unsaved text and their scroll positions stay where they were.
struct NoteTabBar: View {
    @EnvironmentObject private var store: NoteStore
    @State private var isPlusHovered = false

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { proxy in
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
                .onChange(of: store.currentDocument?.id) { _, id in
                    guard let id else { return }
                    proxy.scrollTo(id, anchor: .center)
                }
            }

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
            .padding(.trailing, 8)
        }
        .frame(height: 34)
        .background(Color(nsColor: .windowBackgroundColor))
    }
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
