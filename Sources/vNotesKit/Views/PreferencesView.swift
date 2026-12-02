import AppKit
import SwiftUI

public struct PreferencesView: View {
    public init() {}

    @EnvironmentObject private var store: NoteStore
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var themeStore = ThemeStore.shared
    @ObservedObject private var speech = SpeechService.shared
    @AppStorage(SettingsTab.storageKey) private var selectedTabRaw = SettingsTab.general.rawValue
    @State private var showResetConfirmation = false
    @State private var showRemoveModelConfirmation = false
    @State private var initialFocusCleared = false

    public var body: some View {
        TabView(selection: tabSelection) {
            generalTab
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)

            appearanceTab
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
                .tag(SettingsTab.appearance)

            editorTab
                .tabItem { Label("Editor", systemImage: "textformat") }
                .tag(SettingsTab.editor)

            speechTab
                .tabItem { Label("Speech", systemImage: "waveform") }
                .tag(SettingsTab.speech)

            shortcutsTab
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
                .tag(SettingsTab.shortcuts)
        }
        .frame(width: 520)
        .background(WindowAccessor { window in
            guard !initialFocusCleared, let window else { return }
            initialFocusCleared = true
            DispatchQueue.main.async {
                window.makeFirstResponder(nil)
            }
        })
        .confirmationDialog(
            "Restore all settings to their defaults?",
            isPresented: $showResetConfirmation
        ) {
            Button("Restore Defaults", role: .destructive) {
                prefs.resetToDefaults()
                themeStore.resetToDefault()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Appearance, typography, Markdown styling, reading width, saving, and status bar options return to their original values.")
        }
    }

    private var tabSelection: Binding<SettingsTab> {
        Binding(
            get: { SettingsTab(rawValue: selectedTabRaw) ?? .general },
            set: { selectedTabRaw = $0.rawValue }
        )
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
            Section("Status Bar") {
                Toggle("Show word count in status bar", isOn: $prefs.showWordCount)
                    .controlSize(.small)
            }

            Section("Library") {
                LabeledContent("Location") {
                    Text(store.library.notesURL.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                }

                Button("Show in Finder") {
                    NSWorkspace.shared.open(store.library.notesURL)
                }
            }

            Section("Saving") {
                Toggle("Save automatically while typing", isOn: $prefs.autosaveEnabled)
                    .controlSize(.small)

                sliderRow(
                    "Save after",
                    value: $prefs.autosaveDelay,
                    range: 0.5...10,
                    step: 0.5,
                    valueText: String(format: "%.1f s", prefs.autosaveDelay)
                )
                .disabled(!prefs.autosaveEnabled)

                sliderRow(
                    "Keep a version every",
                    value: $prefs.snapshotInterval,
                    range: 5...3600,
                    step: 5,
                    valueText: prefs.snapshotInterval >= 3600
                        ? "1 h"
                        : "\(Int(prefs.snapshotInterval)) s"
                )
            }

            Section("Reset") {
                HStack {
                    Spacer()
                    Button("Restore Defaults…", role: .destructive) {
                        showResetConfirmation = true
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(height: 550, alignment: .top)
    }

    // MARK: - Appearance

    private var appearanceTab: some View {
        Form {
            Section {
                Picker("Appearance", selection: appearanceSelection) {
                    ForEach(Appearance.allCases) { option in
                        Label {
                            Text(option.displayName)
                        } icon: {
                            Image(systemName: option.systemImage)
                        }
                        .tag(option)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
            } header: {
                Text("Appearance")
            } footer: {
                Text(themeStore.appearance.explanation)
            }

            Section {
                Picker("Accent", selection: accentSelection) {
                    ForEach(AccentChoice.allCases) { choice in
                        Label {
                            Text(choice.displayName)
                        } icon: {
                            Circle()
                                .fill(choice.swatchColor)
                                .frame(width: 10, height: 10)
                                .overlay(Circle().strokeBorder(.quaternary, lineWidth: 0.5))
                        }
                        .tag(choice)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
            } header: {
                Text("Accent")
            } footer: {
                Text(themeStore.accent.explanation)
            }
        }
        .formStyle(.grouped)
        .frame(height: 400, alignment: .top)
    }

    private var appearanceSelection: Binding<Appearance> {
        Binding(
            get: { themeStore.appearance },
            set: { themeStore.appearance = $0 }
        )
    }

    private var accentSelection: Binding<AccentChoice> {
        Binding(
            get: { themeStore.accent },
            set: { themeStore.accent = $0 }
        )
    }

    // MARK: - Editor

    private var editorTab: some View {
        Form {
            Section {
                LabeledContent("Font size") {
                    HStack(spacing: 8) {
                        Slider(value: $prefs.fontSize, in: 10...26, step: 1) {
                            Text("Font size")
                        }
                        .labelsHidden()
                        .frame(width: 180)

                        Text("\(Int(prefs.fontSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }
                }

                Toggle("Use monospaced font", isOn: $prefs.useMonospacedFont)
                    .controlSize(.small)

                Toggle("Use a comfortable reading width", isOn: $prefs.useComfortableReadingWidth)
                    .controlSize(.small)
            } header: {
                Text("Typography")
            } footer: {
                Text("Comfortable keeps prose near 700 points and centered. Turn it off for large tables or code.")
            }

            Section {
                Toggle("Style Markdown while typing", isOn: $prefs.useMarkdownStyling)
                    .controlSize(.small)
            } header: {
                Text("Markdown")
            } footer: {
                Text("Dims syntax markers, bolds headings, and accents links while you type. Turn it off for plain text.")
            }
        }
        .formStyle(.grouped)
        .frame(height: 360, alignment: .top)
    }

    // MARK: - Speech

    private var speechTab: some View {
        Form {
            Section {
                speechModelRow
            } header: {
                Text("Voice Model")
            } footer: {
                Text(speechModelFooter)
            }

            Section {
                Picker("Voice", selection: $prefs.speechVoice) {
                    ForEach(SpeechVoiceCatalog.all) { voice in
                        Text("\(voice.name) · \(voice.accent)")
                            .tag(voice.id)
                    }
                }
                .disabled(!speech.isInstalled)

                LabeledContent("Speed") {
                    HStack(spacing: 8) {
                        Slider(value: $prefs.speechSpeed, in: 0.5...2.0, step: 0.05) {
                            Text("Speed")
                        }
                        .labelsHidden()
                        .frame(width: 180)

                        Text(speedLabel)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                .disabled(!speech.isInstalled)
            } header: {
                Text("Voice")
            } footer: {
                Text("The note is read from the cursor to the end. Markdown syntax is removed, and code blocks are skipped.")
            }
        }
        .formStyle(.grouped)
        .frame(height: 420, alignment: .top)
        .onAppear { speech.refreshState() }
        .confirmationDialog(
            "Remove the voice model?",
            isPresented: $showRemoveModelConfirmation
        ) {
            Button("Remove Voice Model", role: .destructive) {
                speech.removeModels()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("vNotes will no longer read notes aloud. You can download the model again at any time.")
        }
    }

    @ViewBuilder
    private var speechModelRow: some View {
        switch speech.state {
        case .notInstalled:
            Button("Download Voice Model…") {
                speech.downloadModels()
            }
        case .downloading(let progress):
            HStack(spacing: 8) {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                Text(progress, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
            }
        case .preparing:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Preparing the voice…")
                    .foregroundStyle(.secondary)
            }
        case .ready, .speaking:
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Size on disk") {
                    Text(modelSizeText)
                        .foregroundStyle(.secondary)
                }
                Button("Remove Voice Model…", role: .destructive) {
                    showRemoveModelConfirmation = true
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Try Again…") { speech.downloadModels() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var speechModelFooter: String {
        switch speech.state {
        case .notInstalled:
            return "The voice model is about 100 MB. It is downloaded once and kept on your Mac, so vNotes itself stays small."
        case .downloading:
            return "Downloading the voice model."
        case .preparing:
            return "Loading the voice model."
        case .ready, .speaking:
            return "The voice model is on your Mac. vNotes reads notes without a network connection."
        case .failed:
            return "The voice model could not be downloaded."
        }
    }

    /// The size of the downloaded models on disk.
    private var modelSizeText: String {
        let url = speech.modelDirectory
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: url,
                                             includingPropertiesForKeys: [.fileSizeKey],
                                             options: [.skipsHiddenFiles]) else {
            return "—"
        }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            let values = try? file.resourceValues(forKeys: [.fileSizeKey])
            total += Int64(values?.fileSize ?? 0)
        }
        guard total > 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    private var speedLabel: String {
        let speed = prefs.speechSpeed
        if abs(speed - 1.0) < 0.03 { return "Normal" }
        return String(format: "%.2f×", speed)
    }

    // MARK: - Shortcuts

    private var shortcutsTab: some View {
        Form {
            Section("File") {
                shortcutRow("New Note", "⌘N")
                shortcutRow("New Folder…", "⇧⌘N")
                shortcutRow("Open…", "⌘O")
                shortcutRow("Close Tab", "⌘W")
                shortcutRow("Close Window", "⇧⌘W")
                shortcutRow("Save", "⌘S")
                shortcutRow("Save As…", "⇧⌘S")
            }

            Section("Edit") {
                shortcutRow("Find…", "⌘F")
                shortcutRow("Find Next", "⌘G")
                shortcutRow("Find Previous", "⇧⌘G")
                shortcutRow("Replace All", "⌥⌘R")
                shortcutRow("Search Notes…", "⌥⌘F")
            }

            Section("View") {
                shortcutRow("Markdown Preview", "⇧⌘R")
                shortcutRow("Show/Hide Sidebar", "⌃⌘S")
                shortcutRow("Show/Hide Inspector", "⌃⌘I")
                shortcutRow("Show/Hide Toolbar", "⌥⌘T")
                shortcutRow("Next Tab", "⌃⇥")
                shortcutRow("Previous Tab", "⌃⇧⇥")
            }

            Section("App") {
                shortcutRow("Settings", "⌘,")
            }
        }
        .formStyle(.grouped)
        .frame(height: 640, alignment: .top)
    }

    private func shortcutRow(_ name: String, _ shortcut: String) -> some View {
        LabeledContent(name) {
            Text(shortcut)
                .font(.body.monospaced())
                .foregroundStyle(.secondary)
        }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String
    ) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Slider(value: value, in: range, step: step) {
                    Text(title)
                }
                .labelsHidden()
                .frame(width: 180)

                Text(valueText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }
}

enum SettingsTab: String {
    case general, appearance, editor, speech, shortcuts

    /// Where the selected tab is remembered, so the window reopens on it.
    static let storageKey = "vNotes.settingsTab"
}
