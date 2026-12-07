# AGENTS.md

## Approval rules

- Never run `git commit`, `git commit --amend`, `git push`, or open a PR until
  the user explicitly approves. Make the change, run the relevant checks, report
  the diff, and wait.
- Do not rewrite history, force-push, or delete branches without explicit
  approval.

## Workflow

- After changing the app, always rebuild and launch it with `./Scripts/run.sh`
  so the person sees the new build. Do this without asking, once the change is
  verified.

## Before large or UI-facing changes

- Read the relevant bama skill(s) in `.agents/skills/<name>/SKILL.md` first:
  `swift-swiftui` for Swift code, `design-system` and `ux-design` for UI,
  `test-mac-app` for tests, `app-icon` for icons, `os-integrations` for system
  APIs.
- For macOS look-and-feel, also read `.opencode/skills/mac-design/SKILL.md`
  when it is present.
- Then read `docs/BRIEF.md` and `design/DESIGN-SYSTEM.md`. They are the design
  contract for layout, states, type, color, and interaction.
- These skill directories are local and gitignored. If they are missing in a
  fresh clone, ask the user to restore them; do not invent their conventions.
- `docs/BRIEF.md` records intent and can lag the code. When they conflict, the
  code wins. For example, the brief bans `ToolbarSpacer`, but `ContentView`
  uses one behind `#available(macOS 26)`.
- The README still mentions tabs; the current UI is one editor per window.
  Trust the brief and the code over the older README feature list.

## Project shape

- SwiftPM only (`Package.swift`); there is no `.xcodeproj`. Use `swift build`,
  `swift test`, and the scripts in `Scripts/`.
- `Sources/vNotes` is the `@main` SwiftUI/AppKit shell. All testable models,
  services, editor plumbing, and views live in `Sources/vNotesKit`.
- Put new logic in `vNotesKit` with tests. Keep `Sources/vNotes` limited to
  app/scene wiring.
- `TextViewRepresentable` intentionally wraps `NSTextView` for native undo,
  find/replace, spell checking, and selection. Do not replace it with SwiftUI
  `TextEditor`.
- Minimum macOS is 15, built with Swift 6. `Preferences.shared`,
  `ThemeStore.shared`, `Palette`, and `NoteStore` are `@MainActor`; annotate
  tests and helpers that touch them.

## User data

- The real library is `~/Library/Application Support/vNotes/Notes`; version
  history is `~/Library/Application Support/vNotes/History`.
- Notes are plain `.md` / `.txt`. Tags live in a hidden sidecar such as
  `.Note.md.vnotes.json`. Never store metadata by modifying note text, and do
  not change the file format.
- Unit tests and snapshots must use a temporary `LibraryStore(rootURL:)`, never
  the real library.
- `./Scripts/run.sh` launches the real app against the real library and the
  real `com.vnotes.app` defaults. For live verification, create a clearly named
  temporary note, then remove it and restore any changed defaults.
- Snapshot tests reset `Preferences` and restore them in `tearDown`; a crashed
  test run can leave those defaults changed.

## Commands

- Full suite: `swift test`
- One test or suite: `swift test --filter UISnapshotTests.testEditorLightAndDark`
  or `swift test --filter LinkPreviewParserTests`
- Speech engine tests (downloads about 100 MB, skipped by default):
  `VNOTES_RUN_SPEECH_TESTS=1 swift test --filter SpeechEngineTests`
- Debug app bundle and launch: `./Scripts/run.sh`. Do not use
  `swift run vNotes` for UI verification; the script creates the real `.app`
  bundle with `Info.plist`, resources, and ad-hoc signing.
- Release app and DMG: `./Scripts/build.sh release` produces
  `build/vNotes.app` and `build/vNotes.dmg`.
- There is no lint, formatter, or CI configuration; `swift test` is the gate.

## Snapshots

- UI snapshot tests write `build/ui-*-light.png` and `build/ui-*-dark.png`.
  Review both appearances after visual changes.
- The capture helper can fall back to offscreen rendering, which flattens
  system materials. Verify toolbar, sidebar, and material changes in a live
  window, not only in snapshots.
- `build/`, `.build/`, and generated images are gitignored; do not commit them.

## Design guardrails

- Keep one accent at a time: System, Plum, or Garnet. They are accents, not
  full themes. Never change window, sidebar, editor, or text backgrounds.
- Use semantic macOS colors and the tokens in `design/DESIGN-SYSTEM.md`; never
  hard-code hex colors or bypass `Palette`.
- Use system materials and standard macOS controls. Do not add custom chrome,
  decorative gradients, or per-tag colors.
