# Contributing to vNotes

Thanks for your interest! Contributions of all sizes are welcome — bug reports, documentation, tests, and code.

## Getting set up

Requires **macOS 15+**, an Apple silicon Mac, and **Xcode 16+** (Swift 6). The project is SwiftPM-only (`Package.swift`); there is no `.xcodeproj`.

```bash
git clone https://github.com/jwhijazi/vNotes.git
cd vNotes
swift build            # build the package
swift test             # unit + UI snapshot tests — this is the gate
./Scripts/run.sh       # debug app bundle + launch
```

## Ground rules

- **Logic lives in `vNotesKit`** (`Sources/vNotesKit`); `Sources/vNotes` is only the `@main` app/scene wiring. New logic should come with tests.
- **`TextViewRepresentable` wraps a real `NSTextView` on purpose** — native undo, find/replace, and spell checking depend on it. Please don't replace it with SwiftUI's `TextEditor`.
- **Notes are plain `.md`/`.txt` files.** Tags live in hidden sidecars; never store metadata by modifying note text, and don't change the library file format.
- **Tests must never touch the real library.** Use a temporary `LibraryStore(rootURL:)` in unit tests, never `~/Library/Application Support/vNotes`.
- **Keep the Mac look native:** system materials and standard controls, semantic colors via `Palette` (no hard-coded hex), one accent at a time — see `docs/BRIEF.md` and `design/DESIGN-SYSTEM.md`.
- **Voice models are not source.** Do not commit model weights or zips; Kokoro and Phonon download on demand. Phonon 40M is CC BY-NC 4.0 (non-commercial), and its voices are Apache 2.0 — see `THIRD_PARTY_NOTICES.md`.
- **For UI changes**, include screenshots in both Light and Dark appearances.

## Pull requests

1. Fork, branch from `main`, and keep changes focused.
2. Run `swift test` — all tests must pass. Add tests for new behavior.
3. Describe what changed and why; attach before/after screenshots for visual changes.
4. By contributing, you agree your work is under the project's MIT licence.

## Reporting bugs

Use the bug-report template. Please include your vNotes and macOS versions — and **never attach private notes or API keys** (redact screenshots and logs).
