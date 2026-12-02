import SwiftUI

/// Rolling previous versions of a note.
struct HistoryView: View {
    @EnvironmentObject private var store: NoteStore
    @ObservedObject var document: NoteDocument
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Snapshot?
    @State private var pendingDelete: Snapshot?

    init(document: NoteDocument, initialSelection: Snapshot? = nil) {
        self.document = document
        _selection = State(initialValue: initialSelection)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Version History")
                    .font(.title3)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            Divider()

            if snapshots.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                    Text("No earlier versions yet")
                        .font(.body)
                        .foregroundStyle(.secondary)
                    Text("vNotes keeps a copy of the previous version each time you save a note that changed.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    List(snapshots, selection: $selection) { snapshot in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(snapshot.formattedDate)
                                .font(.callout.weight(.medium))
                            Text(ByteCountFormatter.string(fromByteCount: Int64(snapshot.byteCount), countStyle: .file))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .tag(snapshot)
                        .accessibilityElement(children: .combine)
                    }
                    .frame(minWidth: 190, idealWidth: 220)

                    preview
                }
                .frame(minWidth: 520, minHeight: 320)
            }
        }
        .frame(width: 640, height: 420)
        .onExitCommand { dismiss() }
        .confirmationDialog("Delete Version?",
                            isPresented: Binding(
                                get: { pendingDelete != nil },
                                set: { if !$0 { pendingDelete = nil } }
                            ),
                            titleVisibility: .visible) {
            Button("Delete Version", role: .destructive) {
                guard let snapshot = pendingDelete else { return }
                store.delete(snapshot)
                if selection == snapshot { selection = nil }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) {
                pendingDelete = nil
            }
        } message: {
            if let snapshot = pendingDelete {
                Text("Delete the version from \(snapshot.formattedDate)? This cannot be undone.")
            }
        }
        .vNotesNoInitialFocus()
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let snapshot = selection {
                ScrollView {
                    Text(SnapshotStore.text(of: snapshot))
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Version preview")

                HStack {
                    Button("Restore This Version") {
                        store.restore(snapshot, into: document)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Delete Version", role: .destructive) {
                        pendingDelete = snapshot
                    }

                    Spacer()
                }
            } else {
                Text("Select a version to preview it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(16)
    }

    private var snapshots: [Snapshot] {
        store.snapshots(for: document)
    }
}
