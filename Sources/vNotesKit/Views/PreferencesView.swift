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

    private var speechModel: SpeechModel {
        prefs.selectedSpeechModel
    }

    private var speechLanguage: String {
        prefs.selectedSpeechLanguage
    }

    private var availableVoices: [SpeechVoice] {
        let voices = speech.voices(for: speechModel)
        guard speechModel.languages.count > 1 else { return voices }
        return voices.filter { $0.languageCode == speechLanguage }
    }

    /// The state this pane shows. `SpeechService.state` belongs to one model;
    /// reading the selected model directly avoids a flash when the picker
    /// changes.
    private var modelState: SpeechService.State {
        guard speech.activeModelID == speechModel.id else {
            return speech.isInstalled(speechModel) ? .ready : .notInstalled
        }
        return speech.state
    }

    private var speechTab: some View {
        Form {
            Section {
                Picker("Model", selection: $prefs.speechModelID) {
                    ForEach(SpeechModelCatalog.all) { model in
                        Text(model.name).tag(model.id)
                    }
                }
                .disabled(speech.isDownloading)

                speechModelRow
            } header: {
                Text("Voice Model")
            } footer: {
                footerText(speechModelFooter)
            }

            Section {
                if speechModel.languages.count > 1 {
                    Picker("Language", selection: languageBinding) {
                        ForEach(speechModel.languages) { language in
                            Text(language.name).tag(language.id)
                        }
                    }
                }

                if availableVoices.isEmpty {
                    LabeledContent("Voice") {
                        Text(speech.isInstalled(speechModel)
                             ? "No voices in this model"
                             : "Download the model first")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker("Voice", selection: voiceBinding) {
                        ForEach(availableVoices) { voice in
                            Text("\(voice.name) · \(voice.accent)")
                                .tag(voice.id)
                        }
                    }
                    .disabled(!speech.isInstalled(speechModel))
                }

                if speechModel.supportsSpeed {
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
                    .disabled(!speech.isInstalled(speechModel))
                }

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
                    .help(speechModel.supportsSpeed
                          ? "Play a short sample with this voice and speed"
                          : "Play a short sample with this voice")
                    .disabled(!speech.isInstalled(speechModel) || availableVoices.isEmpty)
                }
            } header: {
                Text("Voice")
            } footer: {
                footerText(voiceFooter)
            }

            Section {
                LabeledContent("License") {
                    if let url = speechModel.licenseURL {
                        Link(speechModel.license, destination: url)
                    } else {
                        Text(speechModel.license)
                    }
                }
            } header: {
                Text("Model License")
            } footer: {
                footerText(licenseFooter)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            speech.refreshState(for: speechModel)
            ensureSelectedVoice()
        }
        .onChange(of: prefs.speechModelID) { _, _ in
            speech.stop()
            speech.refreshState(for: speechModel)
            ensureSelectedVoice()
        }
        .onChange(of: prefs.speechLanguage) { _, _ in
            ensureSelectedVoice()
        }
        .onChange(of: speech.state) { _, _ in
            ensureSelectedVoice()
        }
        .onDisappear {
            if isPlayingSample {
                speech.stop()
            }
        }
        .confirmationDialog(
            "Remove \(speechModel.name)?",
            isPresented: $showRemoveModelConfirmation
        ) {
            Button("Remove Model", role: .destructive) {
                speech.remove(speechModel)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("vNotes will no longer read notes with this model. You can download it again at any time.")
        }
    }

    private var languageBinding: Binding<String> {
        Binding(
            get: { speechLanguage },
            set: { newValue in
                prefs.speechLanguage = newValue
                if let first = speech.voices(for: speechModel)
                    .first(where: { $0.languageCode == newValue }) {
                    prefs.speechVoice = first.id
                }
            }
        )
    }

    private var voiceBinding: Binding<String> {
        Binding(
            get: {
                if availableVoices.contains(where: { $0.id == prefs.speechVoice }) {
                    return prefs.speechVoice
                }
                return availableVoices.first?.id ?? ""
            },
            set: { prefs.speechVoice = $0 }
        )
    }

    @ViewBuilder
    private var speechModelRow: some View {
        switch modelState {
        case .notInstalled:
            SettingsActionButton(title: "Download Model…",
                                 systemImage: "arrow.down.circle") {
                speech.download(speechModel)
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
                SettingsActionButton(title: "Remove Model…",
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
                    speech.download(speechModel)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var speechModelFooter: String {
        switch modelState {
        case .notInstalled:
            return "\(speechModel.name) is \(downloadSizeText). It is downloaded once and kept on your Mac, so vNotes itself stays small."
        case .downloading:
            return "Downloading \(speechModel.name)."
        case .preparing:
            return "Loading \(speechModel.name)."
        case .ready, .speaking:
            if speechModel.isPhonon {
                return "\(speechModel.summary). Core ML keeps a compiled copy beside the bundle, so it takes about twice its download size on disk. vNotes reads notes without a network connection."
            }
            return "\(speechModel.summary). The model is on your Mac; vNotes reads notes without a network connection."
        case .failed:
            return "\(speechModel.name) could not be downloaded."
        }
    }

    private var voiceFooter: String {
        if !speech.isInstalled(speechModel) {
            return "Download the model to choose a voice."
        }
        if speechModel.supportsSpeed {
            return "The note is read from the cursor to the end. Markdown syntax is removed, and code blocks are skipped. Play Sample previews the voice and speed."
        }
        return "The note is read from the cursor to the end. Markdown syntax is removed, and code blocks are skipped. Phonon sets its speaking pace in the model file; choose a Kokoro voice to use the Speed slider."
    }

    private var licenseFooter: String {
        switch speechModel.engine {
        case .kokoro:
            return "Kokoro-82M is licensed Apache 2.0. The model is downloaded from the kokoro-coreml project."
        case .phonon:
            return "Phonon 40M is by Gradium and licensed CC BY-NC 4.0, for non-commercial use. Voices come from gradium/phonon-voices (Apache 2.0)."
        }
    }

    private var downloadSizeText: String {
        ByteCountFormatter.string(fromByteCount: speechModel.downloadSize, countStyle: .file)
    }

    /// The size of the downloaded model on disk.
    private var modelSizeText: String {
        let total = speech.modelSize(speechModel)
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
        let name = availableVoices.first(where: { $0.id == prefs.speechVoice })?.name
            ?? "this voice"
        switch speechLanguage {
        case "fr":
            return "Bonjour, je m'appelle \(name). Voici comment vNotes lira vos notes."
        case "de":
            return "Hallo, ich bin \(name). So liest vNotes deine Notizen vor."
        case "es":
            return "Hola, soy \(name). Así leerá vNotes tus notas."
        case "pt":
            return "Olá, eu sou \(name). É assim que o vNotes vai ler as suas notas."
        case "ar":
            return "مرحباً، هكذا سيقرأ vNotes ملاحظاتك."
        default:
            return "Hi, I'm \(name). This is how vNotes will read your notes aloud."
        }
    }

    private func playVoiceSample() {
        let voice = availableVoices.first(where: { $0.id == prefs.speechVoice })?.id
            ?? availableVoices.first?.id
            ?? ""
        guard !voice.isEmpty else { return }
        speech.speak(voiceSample,
                     model: speechModel,
                     voice: voice,
                     language: speechLanguage,
                     speed: Float(prefs.speechSpeed))
    }

    /// Keeps the voice picker on a voice the installed model actually has.
    private func ensureSelectedVoice() {
        let voices = availableVoices
        guard !voices.isEmpty else { return }
        if !voices.contains(where: { $0.id == prefs.speechVoice }) {
            prefs.speechVoice = voices[0].id
        }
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
                shortcutRow("New Note from Web Page…", "⇧⌘O")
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
                shortcutRow("Highlight", "⇧⌘H")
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
