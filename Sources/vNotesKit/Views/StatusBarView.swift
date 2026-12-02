import AppKit
import SwiftUI

/// Bottom bar: word count, save state, and a transient operation message.
struct StatusBarView: View {
    @EnvironmentObject private var store: NoteStore

    var body: some View {
        HStack(spacing: 8) {
            if let document = store.selectedDocument {
                DocumentStatusView(document: document)
            } else {
                Text("No note open")
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if !store.statusMessage.isEmpty {
                Text(store.statusMessage)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: store.statusMessage) { _, message in
            AccessibilityAnnouncer.announce(message)
        }
    }
}

private struct DocumentStatusView: View {
    @ObservedObject var document: NoteDocument
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        HStack(spacing: 8) {
            if prefs.showWordCount {
                Text("\(document.wordCount) words")
                    .monospacedDigit()
                separator
                Text("\(document.characterCount) characters")
                    .monospacedDigit()
            }

            if document.isDirty {
                if prefs.showWordCount { separator }
                Text("Unsaved changes")
                    .foregroundStyle(.orange)
            } else {
                if prefs.showWordCount { separator }
                Text(document.lastSavedAt.map {
                    "Saved \($0.formatted(date: .omitted, time: .shortened))"
                } ?? "Saved")
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var separator: some View {
        Text("·")
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}
