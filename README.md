# vNotes

A small, fast Markdown note editor for macOS — TextEdit's simplicity with a
tab bar, Markdown rendering, autosave, version history and search across notes.

![vNotes editor](docs/images/editor.png)

![Hover link preview](docs/images/link-preview.png)

## Requirements

- macOS 15 (Sequoia) or newer
- Xcode 16+ / Swift 5.9+ (the package is built with Swift Package Manager)

## Build it

```bash
./Scripts/build.sh release
```

That produces two things in `build/`:

| Artifact | What it is |
| --- | --- |
| `build/vNotes.app` | The app bundle, ad-hoc code signed so it runs locally |
| `build/vNotes.dmg` | A disk image with the app and an `/Applications` link |

The script builds a universal binary (Apple Silicon + Intel) when the
toolchain supports it, renders the app icon, writes `Info.plist` and creates
the `.dmg`. Open the `.dmg` and drag vNotes into your Applications folder.

For a quick development loop:

```bash
./Scripts/run.sh          # builds a debug bundle and launches it
swift test                # runs the unit + UI snapshot tests
```

## Features

- **Tabs** — one window, one tab per open note; opening another note adds a tab
  instead of replacing the current one.
- **Markdown** — write plain Markdown, toggle a styled preview (⇧⌘R).
- **Live Markdown styling** — markers dim, headings bold, links follow the accent, and code is monospaced while you type. Turn it off in Settings > Editor.
- **Clickable links and hover previews** — preview links open in your browser; hover one for a compact card with its title, description, site, and Open Link button.
- **Search highlighting** — matched text is accent-bold in results, and the toolbar always shows your folder, tag, or result count.
- **Accent colors** — follow your Mac, or choose Plum, Garnet, Ocean, Forest, Amber, or Rose in Settings > Appearance.
- **Two ways to open notes** — a built-in library *and* File ▸ Open for any
  `.txt` / `.md` file on disk. Drag & drop files onto the window too.
- **Autosave** — saves while you type (configurable delay), with a dot on the
  tab showing unsaved changes.
- **Version history** — every save of a changed note keeps the previous
  version; restore any of them from Notes ▸ Version History.
- **Find & Replace** — ⌘F opens the find bar, with match case and replace all.
- **Search all notes** — ⌥⌘F searches every note in the library and jumps to
  the match.
- **Folders** — file notes into folders inside the library; the Organize panel
  lists them and lets you move notes between them. **Drag a note onto a
  folder to file it there.**
- **Tags** — tag any note with as many labels as you like and filter by them.
  Tags live in a hidden sidecar file, so the note itself stays pure Markdown.
- **Rename notes** — right-click a note in the Organize panel, or use
  Organize ▸ Rename Note… The file keeps its extension; its text and tags do
  not change.
- **Word count** — live, in the status bar.

### Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘N | New note |
| ⌘O | Open file… |
| ⌘S / ⇧⌘S | Save / Save As… |
| ⌘W | Close note |
| ⌘F / ⌘G | Find / find next |
| ⌥⌘F | Search all notes |
| ⌥⌘O | Show the Organize panel |
| — | Drag a note onto a folder to file it |
| ⇧⌘R | Toggle Markdown preview |
| ⌘Z / ⇧⌘Z | Undo / redo |

## Where your notes live

```
~/Library/Application Support/vNotes/Notes     the note library (folders inside)
~/Library/Application Support/vNotes/History   previous versions
```

Both are plain `.md` / `.txt` files — back them up, sync them or edit them in
any other editor.

Tags are stored next to each note in a hidden sidecar, e.g. `Note.md` gets
`.Note.md.vnotes.json` next to it. The note file itself is never modified, so
it stays readable by any other Markdown editor.

```
~/Library/Application Support/vNotes/Notes/
  Work/
    Sprint 12.md
    .Sprint 12.md.vnotes.json
  Ideas.md
  .Ideas.md.vnotes.json
```

## Project layout

```
Package.swift
Icon/
  AppIcon.icon/      Icon Composer source (icon.json + SVG layers)
Sources/
  vNotes/            the @main SwiftUI app (window, scenes, app delegate)
  vNotesKit/         models, services, AppKit editor and SwiftUI views
    Models/          NoteDocument, NoteStore, Preferences
    Services/        library, folders, tags, snapshots, search, Markdown renderer
    Editor/          NSTextView bridge and the find/replace controller
    Views/           tabs, editor area, find bar, search, organize panel, history, settings
Tests/vNotesTests/   unit tests + offscreen window snapshots
Scripts/             build.sh, run.sh, Info.plist
tools/               make_icon.sh, icon_review.sh, icon_sheet.swift
```

### Why a library target

Everything except the `@main` entry point lives in `vNotesKit`, so the models,
the Markdown renderer and the search engine can be unit tested without
launching the app.

### Why `NSTextView` instead of SwiftUI's `TextEditor`

SwiftUI's `TextEditor` on macOS does not expose native find/replace, a real
undo stack or spell checking. `TextViewRepresentable` wraps a real
`NSTextView`, so ⌘F, ⌘Z and the red squiggles behave the way macOS users
expect. The SwiftUI layer handles the chrome around it.

## Notes on the build

- The app is signed **ad-hoc**, which is enough to run it locally. To
  distribute it to other machines you need an Apple Developer certificate and
  notarisation.
- `Info.plist` declares the app as a plain-text/Markdown editor so vNotes can
  appear in Finder's "Open With" menu.
