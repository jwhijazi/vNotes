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
│ toolbar: New Note            │ toolbar: preview, export, read aloud │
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
- Detail: a tab strip for open notes and one editor. The active tab is the note
  in the editor.
- Inspector: metadata for the current note, hidden by default or remembered.
- Status bar: word/character count and save state only.

## Information architecture

One navigation level in the sidebar, with two filter levels at most:

1. **Folders** — “All Notes” plus folders inside the library. Selecting one sets
   the active filter.
2. **Tags** — tag names with note counts. Selecting one filters by tag.
3. **Notes** — notes matching the active folder/tag/filter, newest modified
   first. A folder and a tag filter are mutually exclusive in the sidebar.
4. **Detail** — the active tab. Selecting another note opens it in a tab and
   makes it active; opening a note that is already open selects its tab instead
   of reading the file again. Closing a tab saves it.
5. **Inspector** — folder, tags, file location, counts for the current note.

Search is library-wide and replaces the sidebar's filter sections with results.
The field sits at the top of the sidebar, above Folders, and Command-Option-F
focuses it (also Edit > Search Notes…). There is no magnifier in the detail
toolbar; the sidebar field is the one search control. Find in
the open note stays on Command-F and lives in its own bar. It searches the
source while editing and the rendered text in Markdown preview; replace stays
editing-only.
Clearing search restores the previous filter and note selection.

Search results highlight the matched text in the accent and bold. The window
subtitle always names the current folder, tag, or result count.

### Entry points

- The restored app window and its open tabs, with the last active tab selected.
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
| New Note | File | ⌘N | Creates a note in a new tab, selects it, focuses the editor |
| Open… | File | ⌘O | Open text/Markdown files in tabs |
| Open Recent | File | — | Names, plus Clear Menu |
| Open in New Window | File, context | — | Selects the existing tab when the note is already open; otherwise opens a new window |
| Show in Finder | File, context | — | Reveals the note file |
| Close Tab | File | ⌘W | Saves and closes the active tab, then selects its neighbor |
| Close Other Tabs | File | — | Keeps only the active tab |
| Close Window | File | ⇧⌘W | Standard window close |
| Next Tab | View | ⌃⇥ | Cycles through open tabs |
| Previous Tab | View | ⌃⇧⇥ | Cycles through open tabs |
| Save | File | ⌘S | Saves the current note now |
| Save As… | File | ⇧⌘S | Writes to a chosen file |
| Export As | File, note menus, toolbar | — | PDF (preview styling), HTML (semantic), or Plain Text; PDF and HTML are light |
| Rename… | File, context | — | Names the note and its title line |
| Move To | File, context | — | Folder submenu, including No Folder |
| Move to Trash | File, context | Delete in list | Confirmation first |
| Version History… | File | — | Opens the history sheet |
| New Folder… | File, sidebar context, toolbar | ⇧⌘N | Names a folder |
| New Note with Assistant… | File | ⌥⌘N | Opens the generated-note sheet; nothing is saved until Create Note |
| New Note from Web Page… | File, sidebar menu | ⇧⌘O | Asks for an HTTPS address, converts the article to Markdown, saves its pictures beside the note, and adds a source line. Nothing is saved until Create Note |
| Undo / Redo | Edit | ⌘Z / ⇧⌘Z | Standard responder chain; names the action |
| Find… | Edit | ⌘F | Shows the in-note find bar |
| Find Next / Previous | Edit | ⌘G / ⇧⌘G | Moves through matches |
| Search Notes | sidebar field, Edit menu | ⌥⌘F | Focuses the library search field; opens the sidebar first when it is collapsed |
| Markdown Preview | Format | ⇧⌘R | Toggles rendered view |
| Highlight | Format, editor context | ⇧⌘H | Wraps or removes `==text==` around the selection. Editing only |
| Show/Hide Assistant | View, toolbar | ⌥⌘A | Shows the Assistant in place of the Inspector |
| Insert Table… | Format, editor context menu | ⌃⌘T | Opens the table sheet; right-click inside a table opens Edit Table… |
| Insert Image… | Format | ⇧⌘I | Copies the picture into `.Note.assets/` beside the note, asks for a description, and inserts `![alt](path)` at the caret. Editing only |
| Insert Network Image… | Format | — | Asks for an HTTPS image link and a description, downloads it once, stores it beside the note, and inserts the local line at the caret. Editing only |
| Clean Up Unused Images… | Format | — | Moves pictures the note no longer uses to the Trash, after a confirmation |
| Show/Hide Sidebar | View | Control-⌘S | System `SidebarCommands` |
| Show/Hide Inspector | View | Control-⌘I | System `InspectorCommands` |
| Show/Hide Toolbar | View | ⌥⌘T | System `ToolbarCommands` |
| Settings… | App | ⌘, | Standard Settings scene |
| Save Remote Image to Note | Preview | — | Click the `Remote image` placeholder; downloads once, stores it beside the note, rewrites the link. HTTPS only |
| Locate Missing Image | Preview | — | Click the missing placeholder, choose the file; it is copied beside the note and the link rewritten |
| Clean Up Unused Images in Library… | Format | — | Scans every note and moves unreferenced pictures to the Trash, after a confirmation |
| Add Tag | Inspector | — | Field, Return adds |
| Remove Tag | Inspector, context | — | Removes one tag |
| Remove Tag From All Notes | Tags context | — | Confirmation, then removes everywhere |

Toolbar and context-menu commands all have a menu bar item. Inapplicable items
stay visible and are disabled. Context menus show no shortcuts.

## Settings

The `Settings` scene, opened with Command-comma. A full-height sidebar lists six
panes and the right pane is one grouped `Form` that fills the window. There is
no title bar header; the content runs to the top edge. The window is resizable,
720 pt wide at minimum and 760 by 620 by default.

| Pane | Holds | Symbol |
|---|---|---|
| General | Status bar, library location, saving, restore defaults | `gearshape` |
| Appearance | System / Light / Dark, Accent (System, Plum, Garnet, Ocean, Forest, Amber, Rose) | `paintpalette` |
| Editor | Font size, monospaced font, reading width, Markdown styling | `textformat` |
| Speech | Voice model, language, voice, speed, sample | `waveform` |
| Assistant | Providers, default provider, web search | `sparkles` |
| Shortcuts | Every key command | `keyboard` |

Settings apply at once. There is no Save, Apply, or Cancel button. The window
reopens on the pane the person last used, and the sidebar always stays visible.
Pane actions are borderless symbol-and-text buttons; destructive ones are red.

## Speech

vNotes reads the current note out loud with an on-device neural voice.
Kokoro-82M is the English default; Phonon 40M adds French, German, Spanish,
Portuguese, and Arabic. The models are downloaded on demand from
Settings > Speech, so the shipped app stays small and the app works offline
once the models are there.

| Thing | Rule |
|---|---|
| Where | A speaker button in the detail column's toolbar, next to Preview, and a Read Aloud item in each note's sidebar menu (right-click or •••). |
| What is read | From the caret to the end of the note. When the caret sits at the end, the whole note is read. In Markdown preview the whole note is read. |
| Markdown | The syntax is removed before reading. Headings keep their words, emphasis markers are dropped, links become their title. |
| Code | Fenced code blocks are skipped. Reading code aloud is noise. |
| While reading | The note's sidebar row and its tab show an accent waveform instead of the document icon. On a selected row the waveform uses the on-accent color so it stays visible. |
| Stopping | The same button stops the speech. |
| Model | One active model at a time: Kokoro 82M (English, 28 voices), Phonon 40M Multilingual (English, French, German, Spanish, Portuguese; 20 voices), or Phonon 40M Arabic (6 voices). Kokoro is the default. |
| Language | Settings > Speech shows a Language picker for the multilingual Phonon model; Kokoro and Arabic have one language. The choice is saved per model. |
| Voice | Kokoro defaults to `af_heart`; Phonon defaults to the first voice of the chosen language. The choice is saved per model. |
| Speed | Kokoro only, 0.5×–2×. Phonon bakes its pace into the model file, so its Settings pane has no Speed slider. |
| No model | The selected model is missing: the button turns into a crossed-out speaker with a download badge. Clicking it opens Settings on the Speech tab. |
| Licenses | Kokoro-82M is Apache 2.0. Phonon 40M is CC BY-NC 4.0 (non-commercial); Phonon voices are Apache 2.0. Settings shows the license and links. |

The speech is generated in chunks. The first audio plays while the rest is
still being made. The Kokoro model is about 100 MB; the Phonon bundles are about
90–94 MB, and each downloads only when picked in Settings. Core ML keeps a
compiled copy beside a Phonon bundle, so it takes about twice that on disk after
the first use.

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
- Accent is a Settings > Appearance choice: System plus six brand accents
  (Plum, Garnet, Ocean, Forest, Amber, Rose). System follows the Mac; the brand
  accents tint vNotes only. Garnet and Rose stay clearly distinct from
  destructive red and are never status colors. Every accent ships light, dark,
  and Increase Contrast variants.
- Accent is shown as a four-column preview grid, at most four cards per row.
  Each card previews the accent in a small window; the selected card gets an
  accent border and checkmark, never a filled accent card.
- Brand color belongs in the app icon, the About panel, and the shared
  empty-state badge.

**Type.**

- macOS text styles only: Large Title 26, Title 22/17/15, Headline 13 bold,
  Body 13, Callout 12, Subheadline 11, Caption 10. Nothing under 10 pt.
- Document headings map to the same scale; never a raw multiple of body size.
- The source editor styles Markdown while typing: markers dimmed to tertiary,
  headings bold at the same size, code monospaced, and links in the accent.
  Settings > Editor can turn it off for plain text. No rainbow syntax.

**Highlighting.**

- `==text==` draws one warm, muted highlight behind the text. The markers
  close on the same line; an unmatched `==` stays literal, and `==` inside
  code stays literal.
- One tone only, with light, dark, and Increase Contrast variants. It is
  content, not the accent, and there is no color picker. Font colors and a
  highlight palette stay out of scope.
- The source editor shows the same background and dims the markers. The
  preview hides the markers. HTML export writes `<mark>`; plain text drops
  the highlight; Read Aloud drops the markers.
- Format > Highlight (⇧⌘H) toggles the markers around the selection. With no
  selection it inserts a pair and puts the caret between them.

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
  and VoiceOver. System keeps the native selection pill; every brand accent
  fills the selected note row with the accent.
- No custom background behind the toolbar, sidebar, or sheets. Let the system
  material show.
- Sidebar note rows show the title, folder, and one trailing edited date
  (Today, Yesterday, 3d, or a short date). On hover the date yields to the •••
  menu. Never stack an excerpt, folder, and date.
- The detail column starts with a 34 pt tab strip on the window background. A
  tab is a rounded 26 pt row with a document icon, the note title, and a close
  button. The active tab uses a neutral fill, a 1 pt border, and an accent icon;
  it never uses an accent-filled row. A plus button at the trailing edge creates
  a note. The strip scrolls horizontally when there are many tabs; hover
  chevrons in the leading and trailing corners scroll it by one tab width and
  stay hidden otherwise.
- Empty states share `EmptyStateBadge` and one action. Use
  `ContentUnavailableView` where it fits; the sidebar and inspector reuse the
  badge anatomy.
- SF Symbols only, monochrome, with `.help` and an accessibility label.
- Icon-only controls get a 20 × 20 pt minimum hit area.
- No control is focused when the window or a sheet opens. Two exceptions: a
  note being created or explicitly switched to focuses the editor, and the
  naming sheet (New Folder, Rename, Add Tag) focuses and keeps focus on its one
  text field, because typing the name is the sheet's only job.
- Sheets size to their content and scroll only when taller than the screen.
- System transitions only. No new custom animation without a named motion token
  and a Reduce Motion check. The sidebar and tab waveform are the documented
  exceptions.

## Web page import

New Note from Web Page… (⇧⌘O, and the sidebar menu) opens one sheet: a Web
Address field, an optional Read Only the Important Parts toggle, Cancel, and
Create Note. Nothing reaches the library until the import finishes.

- Fetch: HTTPS only, an ephemeral cookie-free session, manual redirect checks,
  15 s, 2 MB. HTTP addresses say "Use an HTTPS link."
- Convert: the article region becomes Markdown. Headings, paragraphs,
  emphasis, nested lists, quotes, code, tables, links, and pictures are kept;
  navigation, scripts, forms, and page chrome are dropped. Relative addresses
  resolve against the final URL and `<base href>`. The document title becomes
  the note title, and a matching first heading is removed.
- Pictures: up to 20 HTTPS pictures, 15 MB each, download once and are stored
  in `.Note.assets/`. A failed picture stays a remote link.
- Source: every imported note ends with `Source: [Page Title](URL)`.
- Assistant: the toggle is off on every import. When on, the page text goes to
  the configured provider, previewed in the sheet, and the model keeps the
  facts and links. A provider failure keeps the page's own conversion.
- Progress names the step: loading, reading with the provider, saving
  pictures. Cancel creates nothing. Pages with no readable text fail inline.

## Preview and links

- The preview is a read-only text view. Links open in the browser, text is
  selectable, and the reading width and type scale apply. Selected preview
  text is the Assistant's selection context: Ask Assistant, Explain, and
  Summarize sit in its context menu, and Replace stays editing-only. Preview
  offsets are rendered offsets, never source offsets.
- Pictures are Markdown image lines pointing at a hidden `.Note.assets/`
  folder beside the note. They draw at their own size, capped to 2048 px on
  the long edge when stored and to the reading measure when drawn. Local files
  only: a missing file shows `Image not found: <alt> — Locate file…`, an
  unreadable file shows `Image can't be opened: <alt>`, and a remote URL shows
  `Remote image: <alt>` as a clickable action. Clicking it downloads the file
  once, stores it beside the note, and rewrites the link. HTML export embeds
  local pictures as a data URI and leaves a remote placeholder as a real link.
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
- Automatic remote image fetching. Pictures download only during an explicit
  New Note from Web Page import, or when the person saves one beside an open
  note.
- Quick capture, menu bar extra, and global shortcuts.
- Native macOS window tabs; vNotes has its own note tab strip.
- Changing the Markdown dialect beyond the documented `==text==` highlight, or
  changing the library file format.
