import SwiftUI

/// Find & replace bar (Command-F).
///
/// AppKit's `NSTextFinder` bar is not exposed to SwiftUI, so the small
/// `EditorController` drives find, replace, and undo inside the text view.
/// Keeping it here also keeps the behavior covered by tests.
struct FindBarView: View {
    @ObservedObject var editor: EditorController
    @FocusState private var findFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            findRow
            replaceRow
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .controlSize(.small)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            if editor.suppressFindFocusOnAppear {
                editor.suppressFindFocusOnAppear = false
            } else {
                findFieldFocused = true
            }
        }
        .onChange(of: editor.focusRequest) { _, _ in findFieldFocused = true }
        .onChange(of: editor.statusMessage) { _, message in
            AccessibilityAnnouncer.announce(message)
        }
        .onExitCommand(perform: close)
    }

    private var findRow: some View {
        HStack(spacing: 8) {
            TextField("Find", text: Binding(
                get: { editor.findQuery },
                set: { editor.findQuery = $0 }
            ))
            .textFieldStyle(.roundedBorder)
            .focused($findFieldFocused)
            .accessibilityLabel("Find in note")
            .onSubmit { editor.findNext() }
            .onChange(of: editor.findQuery) { _, _ in editor.updateQuery() }
            .onExitCommand(perform: close)

            Text(matchSummary)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(minWidth: 56, alignment: .trailing)
                .help("Matches in this note")

            Button {
                editor.findPrevious()
            } label: {
                Image(systemName: "chevron.up")
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Previous Match")
            .accessibilityLabel("Previous Match")

            Button {
                editor.findNext()
            } label: {
                Image(systemName: "chevron.down")
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Next Match")
            .accessibilityLabel("Next Match")

            Spacer(minLength: 8)

            Button(action: close) {
                Image(systemName: "xmark")
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Close Find Bar")
            .accessibilityLabel("Close Find Bar")
        }
    }

    private var replaceRow: some View {
        HStack(spacing: 8) {
            TextField("Replace", text: Binding(
                get: { editor.replaceQuery },
                set: { editor.replaceQuery = $0 }
            ))
            .textFieldStyle(.roundedBorder)
            .accessibilityLabel("Replace with")
            .disabled(editor.isPreviewActive)
            .onSubmit { editor.replaceCurrent() }
            .onExitCommand(perform: close)

            Button("Replace") { editor.replaceCurrent() }
                .fixedSize()
                .disabled(editor.isPreviewActive)
            Button("Replace All") { editor.replaceAll() }
                .fixedSize()
                .keyboardShortcut("r", modifiers: [.command, .option])
                .help("Replace every match (Option-Command-R)")
                .disabled(editor.isPreviewActive)

            Toggle("Match Case", isOn: Binding(
                get: { editor.caseSensitive },
                set: { editor.caseSensitive = $0 }
            ))
            .toggleStyle(.checkbox)
            .fixedSize()
            .onChange(of: editor.caseSensitive) { _, _ in editor.updateQuery() }
            .help("Match Case")

            Spacer(minLength: 8)

            Text(editor.isPreviewActive ? "Switch to editing to replace" : editor.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 200, alignment: .trailing)
                .layoutPriority(-1)
                .accessibilityLabel(editor.isPreviewActive
                                    ? "Switch to editing to replace"
                                    : editor.statusMessage)
        }
    }

    private var matchSummary: String {
        guard !editor.findQuery.isEmpty else { return "" }
        guard editor.matchCount > 0 else { return "No matches" }
        if editor.currentMatchIndex > 0 {
            return "\(editor.currentMatchIndex) of \(editor.matchCount)"
        }
        return editor.matchCount == 1 ? "1 match" : "\(editor.matchCount) matches"
    }

    private func close() {
        editor.dismissFindBar()
    }
}
