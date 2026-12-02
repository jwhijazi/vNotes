# vNotes design brief

Owner: vNotes. This brief is the target for the mac-design refactor. It records the
structure, commands, states, and constraints before the views change.

## Purpose

vNotes is a fast Markdown note editor for macOS. People keep it open for hours, so
the window stays quiet: a library browser on the left, the note on the right, and
native macOS behavior everywhere.

**Feeling:** calm and quick. Calm comes from standard chrome, one accent, and no
decoration. Quick comes from instant selection, autosave, and keyboard paths for
every frequent action.

## Platform

- Minimum macOS 15. The project is built with SDK 27.
- No Liquid Glass, `glassEffect`, or `ToolbarSpacer`. Use the standard macOS 15
  sidebar, toolbar, materials, and controls. Gate any newer API behind
  `#available` only when it adds value.
- The skill's `.noInitialFocus()` and `.fitsContent()` helpers are not in SDK
  27.2. Implement them locally as `clearInitialFocus` (clear the first responder
  after a window or sheet appears) and `sizeWindowToContent`.
- Plain `.md` / `.txt` files and hidden tag sidecars remain compatible with the
  current library. No data format changes.

## Archetype

Two-column sidebar window:

```
┌──────────────────────────────┬──────────────────────────────────┐
│ toolbar: New Note            │ toolbar: preview, inspector      │
├──────────────────────────────┼──────────────────────────────────┤
│ Folders                      │                                  │
│   All Notes                  │  editor or Markdown preview      │
│   Work                       │                                  │
│ Tags                         │  find bar appears above          │
│   urgent                     │                                  │
│ Notes                        │                                  │
│   Weekly plan                │                                  │
│   Release notes              │                                  │
└──────────────────────────────┴──────────────────────────────────┘
```

- Sidebar: library filters and the filtered note list.
- Detail: one editor. No tab bar.
- Inspector: metadata for the current note, hidden by default or remembered.
- Status bar: word/character count and save state only.

## Information architecture

One navigation level in the sidebar, with two filter levels at most:

1. **Folders** — “All Notes” plus folders inside the library. Selecting one sets
   the active filter.
2. **Tags** — tag names with note counts. Selecting one filters by tag.
3. **Notes** — notes matching the active folder/tag/filter, newest modified
   first. A folder and a tag filter are mutually exclusive in the sidebar.
4. **Detail** — the selected note. Selecting another note saves the current one
   and replaces the editor content.
5. **Inspector** — folder, tags, file location, counts for the current note.

Search is library-wide and replaces the sidebar's filter sections with results.
The field sits at the top of the sidebar, above Folders, and Command-Option-F
focuses it. Find in the open note stays on Command-F and lives in its own bar.
Clearing search restores the previous filter and note selection.

Search results highlight the matched text in the accent and bold. The window
subtitle always names the current folder, tag, or result count.

### Entry points

- The restored app window and the last selected note.
- File > Open…, Finder “Open With”, and drag and drop of `.md` / `.txt` files.
- Settings: the gear row pinned at the bottom of the sidebar, and Command-comma.
- Read aloud: the speaker button in the detail column's toolbar.
- No quick-capture panel and no menu bar extra in this scope.

### Empty states

| Surface | State | Content |
|---|---|---|
| Sidebar | Library has no notes | “No Notes” + New Note |
| Sidebar | Filter has no notes | “No Notes in ‘Work’” + New Note + Show All Notes |
| Detail | No note selected | “Select a Note” + short hint + New Note |
| Sidebar | Search has no matches | `ContentUnavailableView.search(text:)` |
| Sidebar | Search is empty | “Type to Search Notes” |
| Inspector | Note has no tags | “No Tags Yet” + add field |
| History | No previous versions | Existing explanation, no action needed |

The first action is always visible. Filters appear only when the library has
content.

## Command map

Menus follow App, File, Edit, Format, View, Window, Help.

| Command | Menu | Shortcut | Notes |
|---|---|---|---|
| New Note | File | ⌘N | Creates a note, selects it, focuses the editor |
| Open… | File | ⌘O | Open text/Markdown files |
| Open Recent | File | — | Names, plus Clear Menu |
| Show in Finder | File, context | — | Reveals the note file |
| Close Window | File | ⌘W | Standard window close |
| Save | File | ⌘S | Saves the current note now |
| Save As… | File | ⇧⌘S | Writes to a chosen file |
| Rename… | File, context | — | Names the note and its title line |
| Move To | File, context | — | Folder submenu, including No Folder |
| Move to Trash | File, context | Delete in list | Confirmation first |
| Version History… | File | — | Opens the history sheet |
| New Folder… | File, sidebar context | — | Names a folder |
| Undo / Redo | Edit | ⌘Z / ⇧⌘Z | Standard responder chain; names the action |
| Find… | Edit | ⌘F | Shows the in-note find bar |
| Find Next / Previous | Edit | ⌘G / ⇧⌘G | Moves through matches |
| Search Notes | sidebar field | ⌥⌘F | Focuses the library search field; opens the sidebar first when it is collapsed |
| Markdown Preview | Format | ⇧⌘R | Toggles rendered view |
| Show/Hide Sidebar | View | Control-⌘S | System `SidebarCommands` |
| Show/Hide Inspector | View | Control-⌘I | System `InspectorCommands` |
| Show/Hide Toolbar | View | ⌥⌘T | System `ToolbarCommands` |
| Settings… | App | ⌘, | Standard Settings scene |
| Add Tag | Inspector | — | Field, Return adds |
| Remove Tag | Inspector, context | — | Removes one tag |
| Remove Tag From All Notes | Tags context | — | Confirmation, then removes everywhere |

Toolbar and context-menu commands all have a menu bar item. Inapplicable items
stay visible and are disabled. Context menus show no shortcuts.

## Settings

The `Settings` scene, opened with Command-comma. Five tabs, each one grouped
`Form`, 520 pt wide, sized to its content.

| Tab | Holds | Symbol |
|---|---|---|
| General | Status bar, library location, saving, restore defaults | `gearshape` |
| Appearance | System / Light / Dark, Accent (System, Plum, Garnet) | `paintpalette` |
| Editor | Font size, monospaced font, reading width, Markdown styling | `textformat` |
| Speech | Voice model, voice, speed | `waveform` |
| Shortcuts | Every key command | `keyboard` |

Settings apply at once. There is no Save, Apply, or Cancel button. The window
reopens on the tab the person last used.

## Speech

vNotes reads the current note out loud with a neural voice (Kokoro-82M on
CoreML). The models are downloaded on demand from Settings > Speech, so the
shipped app stays small and the app works offline once the models are there.

| Thing | Rule |
|---|---|
| Where | A speaker button in the detail column's toolbar, next to Preview, and a Read Aloud item in each note's sidebar menu (right-click or •••). |
| What is read | From the caret to the end of the note. When the caret sits at the end, the whole note is read. In Markdown preview the whole note is read. |
| Markdown | The syntax is removed before reading. Headings keep their words, emphasis markers are dropped, links become their title. |
| Code | Fenced code blocks are skipped. Reading code aloud is noise. |
| While reading | The note body carries a soft accent ring, and the note's sidebar row shows an accent waveform instead of its document icon. |
| Stopping | The same button stops the speech. |
| No model | The button turns into a crossed-out speaker with a download badge. Clicking it opens Settings on the Speech tab. |
| Voices | 28 Kokoro voices, American and British English, with a speed from 0.5× to 2×. |
| Voice | The default is `af_heart`. The choice is saved in Settings. |

The speech is generated in chunks. The first audio plays while the rest is
still being made.

## Visual rules

**Feeling.** Energy comes from hierarchy, not extra palettes: one accent, a
comfortable reading measure, clear type, and a few meaningful states. The window
stays calm; the content carries the color.

**Color.**

- System backgrounds and semantic text colors. Text is `.primary`, `.secondary`,
  or `.tertiary`; no fixed white, black, or gray in chrome.
- One accent at a time. The default is the system accent, so vNotes follows the
  Mac. Appearance stays System, Light, Dark; System is the default. No full
  themes and no tinted window, sidebar, editor, or text backgrounds.
- Accent is for meaning: selection, links, caret, focus, active sidebar icon,
  drop target, and read-aloud. It is never a decorative fill.
- Accent text uses a deep shade in light mode and a light shade in dark mode.
  Text and symbols on an accent fill use a computed on-accent color, never a
  fixed white.
- Red is destructive or error, and a status color always comes with a word.
  Tags share the one accent; no per-tag colors.
- Accent is a Settings > Appearance choice: System, Plum, Garnet. System
  follows the Mac; Plum and Garnet tint vNotes only. Garnet stays clearly
  distinct from destructive red and is never a status color. Every accent
  ships light, dark, and Increase Contrast variants.
- Brand color belongs in the app icon, the About panel, and the shared
  empty-state badge.

**Type.**

- macOS text styles only: Large Title 26, Title 22/17/15, Headline 13 bold,
  Body 13, Callout 12, Subheadline 11, Caption 10. Nothing under 10 pt.
- Document headings map to the same scale; never a raw multiple of body size.
- The source editor styles Markdown while typing: markers dimmed to tertiary,
  headings bold at the same size, code monospaced, and links in the accent.
  Settings > Editor can turn it off for plain text. No rainbow syntax.

**Reading surface.**

- Prose gets a readable measure (about 680–720 pt). The source editor adds
  3 pt of leading; the preview keeps the Markdown's blank-line separation.
  Settings > Editor can turn the measure off for large tables and code.
- Quote bars and code blocks use neutral surfaces (tertiary label and the code
  fill), not accent fills. The accent stays on links, selection, and focus.

**Layout and chrome.**

- 4 pt grid: 20 pt window margins, 8 pt between related controls, 20 pt between
  groups.
- Note selection stays native: the `List` owns selection, keyboard navigation,
  and VoiceOver. System keeps the native selection pill; Plum and Garnet fill
  the selected note row with the accent.
- No custom background behind the toolbar, sidebar, or sheets. Let the system
  material show.
- Sidebar note rows show the title, folder, and one trailing edited date
  (Today, Yesterday, 3d, or a short date). On hover the date yields to the •••
  menu. Never stack an excerpt, folder, and date.
- Empty states share `EmptyStateBadge` and one action. Use
  `ContentUnavailableView` where it fits; the sidebar and inspector reuse the
  badge anatomy.
- SF Symbols only, monochrome, with `.help` and an accessibility label.
- Icon-only controls get a 20 × 20 pt minimum hit area.
- No control is focused when the window or a sheet opens. Only a note being
  created or explicitly switched to focuses the editor.
- Sheets size to their content and scroll only when taller than the screen.
- System transitions only. No new custom animation without a named motion token
  and a Reduce Motion check. The speaking ring and waveform are the documented
  exceptions.

## Preview and links

- The preview is a read-only text view. Links open in the browser, text is
  selectable, and the reading width and type scale apply.
- Hovering an http(s) link for 0.35 s shows a card with the page title,
  description, site, and an Open Link button.
- Only HTTPS is fetched, with an ephemeral cookie-free session, an 8 s timeout,
  a 1 MB cap, and a 40-entry cache. No HTML is executed. HTTP links show an
  insecure-link message instead.
- The card is 360 pt wide, with a 56 pt thumbnail, title, up to three description
  lines, and the URL. Loading and error states keep the same anatomy.

## Out of scope

- Custom color themes and tinted window, sidebar, or editor backgrounds.
- Per-tag colors and more than one accent at a time.
- Cloud sync.
- Quick capture, menu bar extra, and global shortcuts.
- Custom window tabs; the sidebar note list is the navigation.
- Changing the Markdown dialect or the library file format.
