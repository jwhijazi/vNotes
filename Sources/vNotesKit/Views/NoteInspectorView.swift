import AppKit
import SwiftUI

/// Metadata for the current note: folder, tags, counts, and file location.
struct NoteInspectorView: View {
    @EnvironmentObject private var store: NoteStore

    var body: some View {
        if let document = store.selectedDocument {
            NoteInspectorContent(document: document)
                .environmentObject(store)
        } else {
            VStack(spacing: 8) {
                EmptyStateBadge(systemImage: "doc.text")
                Text("No Note Selected")
                    .font(.headline)
                    .foregroundStyle(Color(nsColor: .labelColor))
                Text("Select a note in the sidebar.")
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(20)
        }
    }
}

private struct NoteInspectorContent: View {
    @EnvironmentObject private var store: NoteStore
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var themeStore = ThemeStore.shared
    @ObservedObject var document: NoteDocument
    @State private var newTag = ""

    var body: some View {
        // A List, not a plain ScrollView. On macOS 26, AppKit-backed controls
        // (the folder Picker and the tag TextField) inside a SwiftUI ScrollView
        // can stop receiving clicks in the inspector; the hit test falls
        // through to the scroll view. The List keeps the cards and scrolling.
        List {
            VStack(alignment: .leading, spacing: 20) {
                section("Note") {
                    row("Title") {
                        Text(document.displayTitle)
                            .lineLimit(1)
                    }

                    Divider()

                    row("Folder") {
                        folderMenu
                    }
                }

                section("Tags") {
                    tagsEditor
                        .padding(.vertical, 6)
                }

                section("Details") {
                    row("Words") {
                        Text("\(document.wordCount)")
                            .monospacedDigit()
                    }

                    Divider()

                    row("Characters") {
                        Text("\(document.characterCount)")
                            .monospacedDigit()
                    }
                }

                section("File") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Location")
                            .foregroundStyle(.primary)
                        if let url = document.fileURL {
                            Text(url.path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                                .help(url.path)
                        } else {
                            Text("Not saved")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)

                    Button("Show in Finder") {
                        guard let url = document.fileURL else { return }
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .disabled(document.fileURL == nil)
                    .padding(.vertical, 6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func row<Content: View>(_ title: String,
                                    @ViewBuilder value: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .foregroundStyle(.primary)
            Spacer(minLength: 12)
            value()
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 6)
    }

    private func section<Content: View>(_ title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var cardBackground: Color {
        colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)
    }

    private var folderMenu: some View {
        Menu {
            Button("No Folder") { store.move(document, to: nil) }
            Divider()
            ForEach(store.folders()) { folder in
                Button {
                    store.move(document, to: folder.url)
                } label: {
                    if store.folder(of: document) == folder.url {
                        Label(folder.name, systemImage: "checkmark")
                    } else {
                        Text(folder.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "folder")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(store.folder(of: document)?.lastPathComponent ?? "No Folder")
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Folder")
        .accessibilityValue(store.folder(of: document)?.lastPathComponent ?? "No Folder")
    }

    private var tagsEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            if document.tags.isEmpty {
                Text("No Tags")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                TagFlowLayout(spacing: 4) {
                    ForEach(document.tags, id: \.self) { tag in
                        tagChip(tag)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                TextField("Add Tag", text: $newTag)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("New tag")
                    .onSubmit(addTag)
                Button("Add", action: addTag)
                    .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tagChip(_ tag: String) -> some View {
        HStack(spacing: 4) {
            Text(tag)
                .font(.callout)
                .lineLimit(1)
                .foregroundStyle(.primary)

            Button {
                store.removeTag(tag, from: document)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Remove tag \(tag)")
            .accessibilityHint("Removes this tag from the note")
        }
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(Capsule().fill(Palette.accent.opacity(0.12)))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func addTag() {
        let tag = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty else { return }
        store.addTag(tag, to: document)
        newTag = ""
    }
}

/// Lays chips out left-to-right and wraps whole chips onto new rows. Unlike an
/// HStack it never squeezes a chip, so tag text stays on a single line.
private struct TagFlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widestRow: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + spacing + size.width > maxWidth {
                widestRow = max(widestRow, x)
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += (x == 0 ? 0 : spacing) + size.width
            rowHeight = max(rowHeight, size.height)
        }

        widestRow = max(widestRow, x)
        let width = proposal.width ?? widestRow
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + spacing + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
