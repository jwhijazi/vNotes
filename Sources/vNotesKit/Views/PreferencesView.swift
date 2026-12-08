import AppKit
import SwiftUI

public struct PreferencesView: View {
    @EnvironmentObject private var store: NoteStore
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var themeStore = ThemeStore.shared
    @ObservedObject private var speech = SpeechService.shared
    @ObservedObject private var assistantStore: AssistantProviderStore
    @ObservedObject private var webStore: WebAccessStore
    @AppStorage(SettingsTab.storageKey) private var selectedTabRaw = SettingsTab.general.rawValue
    @State private var showResetConfirmation = false
    @State private var showRemoveModelConfirmation = false
    @State private var initialFocusCleared = false

    public init() {
        _assistantStore = ObservedObject(wrappedValue: AssistantProviderStore.shared)
        _webStore = ObservedObject(wrappedValue: WebAccessStore.shared)
    }

    /// Lets snapshot tests use temporary stores instead of the person's real
    /// settings.
    init(assistantStore: AssistantProviderStore, webStore: WebAccessStore = .shared) {
        _assistantStore = ObservedObject(wrappedValue: assistantStore)
        _webStore = ObservedObject(wrappedValue: webStore)
    }

    public var body: some View {
        NavigationSplitView {
            List(selection: tabSelection) {
                ForEach(SettingsTab.allCases) { tab in
                    Label(tab.title, systemImage: tab.systemImage)
                        .padding(.vertical, 3)
                        .tag(tab)
                }
            }
            .listStyle(.sidebar)
            .frame(width: 205)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .toolbar(removing: .sidebarToggle)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 720, idealWidth: 760, minHeight: 520, idealHeight: 620)
        .background(WindowAccessor { window in
            guard let window else { return }
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask.insert(.fullSizeContentView)
            guard !initialFocusCleared else { return }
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
            get: { currentTab },
            set: { selectedTabRaw = $0.rawValue }
        )
    }

    private var currentTab: SettingsTab {
        SettingsTab(rawValue: selectedTabRaw) ?? .general
    }

    @ViewBuilder
    private var detail: some View {
        switch currentTab {
        case .general: generalTab
        case .appearance: appearanceTab
        case .editor: editorTab
        case .speech: speechTab
        case .assistant: assistantTab
        case .shortcuts: shortcutsTab
        }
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

                SettingsActionButton(title: "Show in Finder", systemImage: "folder") {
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
                    SettingsActionButton(title: "Restore Defaults…",
                                         systemImage: "arrow.counterclockwise",
                                         isDestructive: true) {
                        showResetConfirmation = true
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
                footerText(themeStore.appearance.explanation)
            }

            Section {
                AccentGrid(themeStore: themeStore)
            } header: {
                Text("Accent")
            } footer: {
                footerText(themeStore.accent.explanation)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var appearanceSelection: Binding<Appearance> {
        Binding(
            get: { themeStore.appearance },
            set: { themeStore.appearance = $0 }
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
                footerText("Comfortable keeps prose near 700 points and centered. Turn it off for large tables or code.")
            }

            Section {
                Toggle("Style Markdown while typing", isOn: $prefs.useMarkdownStyling)
                    .controlSize(.small)
            } header: {
                Text("Markdown")
            } footer: {
                footerText("Dims syntax markers, bolds headings, and accents links while you type. Turn it off for plain text.")
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Speech

    private var speechTab: some View {
        Form {
            Section {
                speechModelRow
            } header: {
                Text("Voice Model")
            } footer: {
                footerText(speechModelFooter)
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

                LabeledContent("Sample") {
                    SettingsActionButton(
                        title: isPlayingSample ? "Stop Sample" : "Play Sample",
                        systemImage: isPlayingSample ? "stop.fill" : "play.fill"
                    ) {
                        if isPlayingSample {
                            speech.stop()
                        } else {
                            playVoiceSample()
                        }
                    }
                    .help("Play a short sample with this voice and speed")
                    .disabled(!speech.isInstalled)
                }
            } header: {
                Text("Voice")
            } footer: {
                footerText("The note is read from the cursor to the end. Markdown syntax is removed, and code blocks are skipped. Play Sample previews the voice and speed.")
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { speech.refreshState() }
        .onDisappear {
            if isPlayingSample {
                speech.stop()
            }
        }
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
            SettingsActionButton(title: "Download Voice Model…",
                                 systemImage: "arrow.down.circle") {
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
                SettingsActionButton(title: "Remove Voice Model…",
                                     systemImage: "trash",
                                     isDestructive: true) {
                    showRemoveModelConfirmation = true
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                SettingsActionButton(title: "Try Again…",
                                     systemImage: "arrow.clockwise") {
                    speech.downloadModels()
                }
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

    /// A sample started from Settings, rather than from a note.
    private var isPlayingSample: Bool {
        speech.isSpeaking && speech.speakingNoteURL == nil
    }

    private var voiceSample: String {
        let name = SpeechVoiceCatalog.voice(id: prefs.speechVoice)?.name ?? "selected"
        return "Hi, I'm \(name). This is how vNotes will read your notes aloud."
    }

    private func playVoiceSample() {
        speech.speak(voiceSample,
                     voice: prefs.speechVoice,
                     speed: Float(prefs.speechSpeed))
    }

    // MARK: - Assistant

    private var assistantTab: some View {
        AssistantSettingsView(store: assistantStore, webStore: webStore)
    }

    // MARK: - Shortcuts

    private var shortcutsTab: some View {
        Form {
            Section("File") {
                shortcutRow("New Note", "⌘N")
                shortcutRow("New Folder…", "⇧⌘N")
                shortcutRow("New Note with Assistant…", "⌥⌘N")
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
                shortcutRow("Show/Hide Assistant", "⌥⌘A")
                shortcutRow("Insert Table…", "⌃⌘T")
                shortcutRow("Show/Hide Sidebar", "⌃⌘S")
                shortcutRow("Show/Hide Inspector", "⌃⌘I")
                shortcutRow("Show/Hide Toolbar", "⌥⌘T")
                shortcutRow("Next Tab", "⌃⇥")
                shortcutRow("Previous Tab", "⌃⇧⇥")
            }

            Section("Assistant Selection") {
                shortcutRow("Ask Assistant", "Right-click")
                shortcutRow("Explain", "Right-click")
                shortcutRow("Summarize", "Right-click")
                shortcutRow("Improve Writing", "Right-click")
            }

            Section("App") {
                shortcutRow("Settings", "⌘,")
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Section footers read as descriptions, so they stay on the leading edge.
    /// macOS Form lays a footer out against the trailing edge when it is only
    /// a `Text`, even though the value rows above it are right-aligned.
    private func footerText(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(text)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// Four accent cards per row, with a small window preview.
private struct AccentGrid: View {
    @ObservedObject var themeStore: ThemeStore
    @State private var hovered: AccentChoice?

    private let columns = Array(
        repeating: GridItem(.flexible(minimum: 88), spacing: 8),
        count: 4
    )

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
            ForEach(AccentChoice.allCases) { choice in
                AccentCard(
                    choice: choice,
                    isSelected: themeStore.accent == choice,
                    isHovered: hovered == choice
                ) {
                    themeStore.accent = choice
                }
                .onHover { isHovered in
                    if isHovered {
                        hovered = choice
                    } else if hovered == choice {
                        hovered = nil
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AccentCard: View {
    let choice: AccentChoice
    let isSelected: Bool
    let isHovered: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview

                HStack(spacing: 4) {
                    Text(choice.displayName)
                        .font(.callout)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Palette.accentText)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? choice.swatchColor : Color.clear, lineWidth: 2)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("Use the \(choice.displayName) accent")
        .accessibilityLabel("\(choice.displayName) accent")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var background: Color {
        if isSelected {
            return Color.primary.opacity(0.05)
        }
        return isHovered ? Color.primary.opacity(0.04) : .clear
    }

    private var preview: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                previewLine(width: 18)
                previewLine(width: 12)
                previewLine(width: 16)
                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(width: 28)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                previewLine(width: 38)
                Capsule()
                    .fill(choice.swatchColor)
                    .frame(width: 46, height: 5)
                previewLine(width: 32)
                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(height: 46)
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.4), lineWidth: 0.5)
        )
        .accessibilityHidden(true)
    }

    private func previewLine(width: CGFloat) -> some View {
        Capsule()
            .fill(Color.secondary.opacity(0.24))
            .frame(width: width, height: 3)
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, appearance, editor, speech, assistant, shortcuts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .editor: return "Editor"
        case .speech: return "Speech"
        case .assistant: return "Assistant"
        case .shortcuts: return "Shortcuts"
        }
    }

    var systemImage: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintpalette"
        case .editor: return "textformat"
        case .speech: return "waveform"
        case .assistant: return "sparkles"
        case .shortcuts: return "keyboard"
        }
    }

    /// Where the selected tab is remembered, so the window reopens on it.
    static let storageKey = "vNotes.settingsTab"
}
