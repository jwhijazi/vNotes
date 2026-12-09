<p align="center">
  <img src="docs/images/app-icon.png" width="128" alt="vNotes app icon">
</p>

<h1 align="center">vNotes</h1>

<p align="center">
  <strong>A calm, fast Markdown notebook for macOS.</strong><br>
  Plain files on your Mac — no account, no cloud, no lock-in.
</p>

<p align="center">
  <a href="https://github.com/jwhijazi/vNotes/releases/latest"><img src="https://img.shields.io/github/v/release/jwhijazi/vNotes?style=for-the-badge" alt="Latest release"></a>
  <a href="https://github.com/jwhijazi/vNotes/releases/latest"><img src="https://img.shields.io/badge/macOS-15%2B%20%C2%B7%20Apple%20Silicon-555555?style=for-the-badge" alt="macOS 15 or later, Apple silicon"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue?style=for-the-badge" alt="MIT licence"></a>
  <a href="https://ko-fi.com/jwhijazi"><img src="https://img.shields.io/badge/Ko--fi-Support%20development-FF5F57?style=for-the-badge&logo=ko-fi&logoColor=white" alt="Buy me a Ko-fi"></a>
</p>

<p align="center">
  <img src="docs/images/demo.gif" width="840" alt="vNotes demo: typing Markdown with live styling, toggling the rendered preview, and listening to the note read aloud">
</p>

<p align="center">
  <a href="#download"><strong>Download vNotes</strong></a> ·
  <a href="#features">Features</a> ·
  <a href="#shortcuts">Shortcuts</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#support-vnotes">Support</a>
</p>

---

## Download

<p align="center">
  <a href="https://github.com/jwhijazi/vNotes/releases/latest"><img src="https://img.shields.io/badge/Download_for_macOS-vNotes--1.0.0--arm64.dmg-2ea44f?style=for-the-badge" alt="Download vNotes for macOS"></a>
</p>

- **Requires:** an Apple silicon Mac (M1 or later) running **macOS 15 (Sequoia)** or later
- **Size:** ~9 MB disk image · **Price:** free, open source (MIT)

### First launch (please read)

> [!IMPORTANT]
> vNotes is **ad-hoc signed, not notarized by Apple** (it's free — no $99/yr developer programme behind it yet). macOS may warn that the app "cannot be opened" or comes from an unidentified developer the first time you launch it.
>
> **Fix (once only):** in Finder, **Control-click (right-click) vNotes** in your Applications folder → **Open** → confirm **Open**.
>
> Or, in Terminal: `xattr -cr /Applications/vNotes.app`

Then drag `vNotes` from the disk image into **Applications** and you're set.

## Features

### Write

Native macOS editing — real undo, find & replace, and spell checking (the editor is built on `NSTextView`, not a web view). Live Markdown styling dims the markers and bolds headings while you type, and renders links, lists, tables, and code inline. Autosave keeps every keystroke safe, with the previous version kept in history.

<p align="center">
  <img src="docs/images/editor-light.png" width="840" alt="vNotes editor with live Markdown styling">
</p>

### Preview & links

One shortcut (`⇧⌘R`) flips between source and a clean rendered preview — headings, tables, and images included. Hover any HTTPS link for a preview card with the page's title, description, and site. (Link fetching is HTTPS-only, cookie-free, and capped — nothing executes.)

<p align="center">
  <img src="docs/images/preview-light.png" width="840" alt="vNotes rendered Markdown preview">
</p>

<p align="center">
  <img src="docs/images/link-preview.png" width="640" alt="Hovering a link shows a preview card with page title, site, and Open Link button">
</p>

### Organize

A library on the left: folders (drag a note onto a folder to file it), tags with counts, and search across every note (`⌥⌘F`) with highlighted matches. Notes are plain `.md` / `.txt` files — tags live in a small hidden sidecar next to each note, so the note itself stays pure Markdown readable anywhere.

### Read aloud

vNotes can read a note to you with an on-device neural voice (Kokoro-82M on CoreML). The model (~110 MB) downloads once from Settings ▸ Speech and then works fully offline: 28 American and British voices, 0.5×–2× speed, Markdown syntax stripped and code blocks skipped before reading.

<p align="center">
  <img src="docs/images/speech.png" width="560" alt="Settings Speech pane: on-device voice model, voice picker, speed, and sample playback">
</p>

### Assistant — bring your own AI provider

Ask questions about the note you're reading (a selection, or the whole note), or generate a new note from a topic — vNotes never writes anything without your click, and every insert is a single undoable edit. Use a **local** provider (LM Studio or Ollama, "On this Mac" — nothing leaves your computer) or a **cloud** one (OpenAI, Anthropic, Grok, DeepSeek, MiniMax, OpenCode, or any OpenAI-compatible endpoint). API keys live in the macOS Keychain, never in your notes, logs, or exports — and conversations aren't saved to disk.

<p align="center">
  <img src="docs/images/assistant-light.png" width="840" alt="Assistant panel answering a question about the open note using a local LM Studio model">
</p>

### More

- **Images** — insert a picture (or an HTTPS image link) and vNotes stores it beside the note in a hidden `.Note.assets/` folder; missing images can be relocated, unused ones cleaned up
- **Tables** — insert and edit Markdown tables visually (`⌃⌘T`)
- **Export** — PDF (preview styling), HTML (semantic, local images embedded), or plain text
- **Version history** — restore any previous version of a note
- **Open anywhere** — File ▸ Open, drag & drop, or Finder's *Open With* for any `.md` / `.txt` file
- **Appearance** — follow your Mac, pick Light/Dark, and choose one of six accents (System, Plum, Garnet, Ocean, Forest, Amber, Rose)
- **Dark mode** — fully native, follows the system

<p align="center">
  <img src="docs/images/editor-dark.png" width="840" alt="vNotes editor in Dark Mode">
</p>

## Your notes stay yours

```
~/Library/Application Support/vNotes/Notes/     your note library (.md/.txt files)
~/Library/Application Support/vNotes/History/   previous versions
```

Both are plain files: back them up, sync them with iCloud/Dropbox/your tool of choice, or edit them in any other editor. vNotes adds no account, no cloud sync, and no tracking — and when a cloud AI provider or link preview is involved, that only happens when *you* ask for it.

Tags are stored next to each note in a hidden sidecar, e.g. `Sprint 12.md` gets `.Sprint 12.md.vnotes.json` beside it. The note file itself is never modified with metadata.

## Shortcuts

| Shortcut | Action |
|---|---|
| ⌘N | New note |
| ⌥⌘N | New note with Assistant… |
| ⌘O | Open file… |
| ⌘S / ⇧⌘S | Save / Save As… |
| ⌘W / ⇧⌘W | Close tab / close window |
| ⌃⇥ / ⌃⇧⇥ | Next / previous tab |
| ⌘F / ⌘G | Find in note / find next |
| ⌥⌘F | Search all notes |
| ⇧⌘R | Toggle Markdown preview |
| ⌥⌘A | Show/hide Assistant |
| ⌃⌘T | Insert table… |
| ⇧⌘I | Insert image… |
| ⌃⌘S / ⌃⌘I | Show/hide sidebar / inspector |
| ⌘, | Settings |

## Build from source

Requires macOS 15+, Xcode 16+ (Swift 6). The app is SwiftPM-only — no Xcode project needed.

```bash
git clone https://github.com/jwhijazi/vNotes.git
cd vNotes
swift test                  # unit + UI snapshot tests
./Scripts/run.sh            # debug build + launch
./Scripts/build.sh release  # release app + disk image
```

`build.sh release` produces in `build/`:

| Artifact | What it is |
|---|---|
| `vNotes.app` | The app bundle (ad-hoc signed) |
| `vNotes-1.0.0-arm64.dmg` | Disk image with the app and an `/Applications` link |
| `SHA256SUMS.txt` | Checksum of the disk image |

The disk image is Apple-silicon-only for v1 (the Kokoro speech dependency doesn't compile for Intel under the current SDK yet — Intel support is on the roadmap).

## Support vNotes

vNotes is free and open source, built and maintained by one person. If it earns a place in your day, a coffee on Ko-fi helps keep it independent and free:

<p align="center">
  <a href="https://ko-fi.com/jwhijazi"><img src="https://img.shields.io/badge/Buy%20me%20a%20Ko--fi-FF5F57?style=for-the-badge&logo=ko-fi&logoColor=white" alt="Buy me a Ko-fi"></a>
</p>

No pressure — the app is yours either way. ⭐ on the repo and bug reports are just as welcome.

## Project layout

```
Sources/
  vNotes/          the @main SwiftUI app (window/scene wiring only)
  vNotesKit/       models, services, AppKit editor, and views
    Models/        NoteDocument, NoteStore, Preferences, speech voices
    Services/      library, folders, tags, snapshots, search, Markdown, speech
    Editor/        NSTextView bridge, live Markdown styling, find/replace
    Assistant/     BYO-provider chat, note generation, Keychain secrets
    Web/           link previews, web-page fetching for the Assistant
    Views/         sidebar, tabs, editor, preview, history, settings
Tests/vNotesTests/ unit tests + offscreen UI snapshots
Scripts/           build.sh, run.sh, Info.plist
```

### Why `NSTextView` instead of SwiftUI's `TextEditor`?

SwiftUI's `TextEditor` on macOS doesn't expose native find/replace, a real undo stack, or system spell checking. `TextViewRepresentable` wraps a genuine `NSTextView`, so ⌘F, ⌘Z, and the red squiggles behave exactly as Mac users expect — the SwiftUI layer handles the chrome around it.

## Licence

MIT — see [LICENSE](LICENSE). Third-party components and provider marks are credited in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) (speech weights: Apache-2.0; provider logos: CC0 collection, trademarks belong to their owners — vNotes is not endorsed by any provider it connects to).
