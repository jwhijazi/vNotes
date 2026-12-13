# vNotes design system

One page that says which token to use when. Every screen uses tokens, never
raw values. Change a value here and the whole app follows.

Design rules from `mac-design`. This page adds only what the app sets itself.

## Appearance

`Sources/vNotesKit/Models/Appearance.swift` holds the whole theme.

| Token | Use when |
|---|---|
| `Appearance.system` | The person wants vNotes to follow the Mac. The default. |
| `Appearance.light` | The person pinned vNotes to the light palette. |
| `Appearance.dark` | The person pinned vNotes to the dark palette. |
| `AccentChoice.system` | Follows the Mac accent. The default. |
| `AccentChoice.plum` | Deep violet brand accent. |
| `AccentChoice.garnet` | Muted wine brand accent, distinct from destructive red. |
| `ThemeStore.accent` | The current accent. Setting it persists and repaints. |
| `ThemeStore.shared` | Reading or writing the saved choice. One store, shared by every window. |
| `ThemeStore.appearance` | The current choice. Setting it persists and repaints the app. |
| `.applyAppearance(_:)` | On a scene, to force the saved choice. |
| `.themed()` | On a scene, to tint it with the app accent. |
| `Palette.accent` | Selection, links, caret, focus, active sidebar icon, drop target, read-aloud. Never a raw accent color. |
| `Palette.onAccent` | Text and symbols on an accent fill. Computed from the accent; never a fixed white. |
| `Palette.accentText` | Accent-colored text. Computed for contrast; deep shade in light, light shade in dark. |

The appearance lives in `UserDefaults` under `vnotes.appearance`; the accent
under `vnotes.accent`. Both are read before the first window draws, so a
relaunch comes up with the chosen palette and accent.

System follows the Mac. Light and Dark pin the app to one palette; the Mac can
still change and vNotes stays put.

No theme palettes. Plum, Garnet, Ocean, Forest, Amber, and Rose are accents,
not appearances; they never change the window, sidebar, editor, or text
background. One accent at a time.

## Color

The app keeps Apple's look. Almost everything is a system semantic color:

| Need | Use |
|---|---|
| Text | `.primary`, `.secondary`, `.tertiary` |
| Backgrounds | `Color(nsColor: .windowBackgroundColor)`, `.textBackgroundColor` |
| Label text | `Color(nsColor: .labelColor)` |
| Selection text | `Palette.onAccent` |
| Accent | `Palette.accent` |

Never hard-code a hex color. Never redefine a semantic color. A custom
surface in its neutral state is slightly translucent so it picks up the
desktop tint; a colored state is opaque.

### Accent

- One accent at a time; the system accent is the default. `ThemeStore.accent`
  persists the choice in `vnotes.accent`.
- Accent is for meaning only: selection, links, caret, focus, active sidebar
  icon, drop target, read-aloud. Never a quote bar, code fill, or background.
- `onAccent` is computed from luminance; `accentText` meets 4.5:1 against the
  current background. Neither is a fixed white.
- SwiftUI views read `Palette.accent` and `Palette.accentText`. AppKit views
  read `Palette.accentNSColor` and `AccentColor.text(for:isDark:)`, so the
  editor caret and Markdown links follow the same accent.
- Red is destructive or error. Brand Garnet and Rose stay clearly distinct from
  destructive red and are never status colors.
- A brand accent ships light, dark, and Increase Contrast variants, with System
  as the default choice.

### The one exception

`NoteInspectorView` reads `@Environment(\.colorScheme)` for its card fill. That
environment follows the saved appearance, so the branch stays correct in every
palette.

## Surfaces

| Token | Use |
|---|---|
| `Palette.accent.opacity(0.12)` | Drop target and tag chip fills. |
| `Color.white.opacity(0.06)` / `Color.black.opacity(0.04)` | Inspector card fill, by palette. |
| `.regularMaterial` | The one floating material, on the sidebar search field. |
| System material | Toolbar, sidebar, inspector, and sheets. No custom background behind them. |

The toolbar has no custom background. Let the system material show; on macOS 26
it is Liquid Glass, on macOS 15 it is the standard material. Never glass on
content.

## Inspector

The inspector is a `List` with one row containing the card stack. Keep it a
`List`, not a plain `ScrollView`: on macOS 26, AppKit-backed controls (`Picker`,
`TextField`) inside a SwiftUI `ScrollView` in the inspector can stop receiving
clicks even though they draw and respond to accessibility actions.

The folder control is a borderless menu with a folder icon, the folder name in
`.primary`, and a chevron in `.secondary`. Never style it as an accent pill or
a tag chip.

## Radius

| Token | Use |
|---|---|
| 8 | Search field, drop target, history clip. |
| 10 | Inspector card. |

Inner corners stay concentric: inner radius = outer radius - inset.

## Spacing

4 pt grid. 20 pt window margins, 8 pt between related controls, 20 pt between
groups, 32 pt between sections.

## Type

macOS text styles only. Large Title 26, Title 22/17/15, Headline 13 bold,
Body 13, Callout 12, Subheadline 11, Caption 10. Nothing under 10 pt. No custom
font. Document headings map to this scale; never a raw multiple of body size.

## Highlight

`==text==` is the one inline highlight. It is content, not chrome.

| Token | Use |
|---|---|
| `MarkdownHighlightStyle.fill` | Background behind highlighted text in the editor and preview. Warm amber at low opacity, resolved per appearance. |

- One tone, with light, dark, and Increase Contrast values. Never the accent.
- Markers are `.tertiaryLabelColor` in the source editor and hidden in the preview.
- HTML export writes `<mark>` with the light tone. Plain text drops the highlight.
- No color picker, no font colors, no per-highlight palette.

## Reading surface

| Token | Use ||---|---|
| 680–720 pt | Prose measure. Full width stays available for tables and code. |
| 3 pt | Extra leading in the source editor. |
| Markdown blank line | Paragraph and heading separation in the preview. |
| `NSColor.tertiaryLabelColor` | Quote bar and other neutral syntax marks. |
| `vNotesCodeBackground` | Code block fill. Never the accent. |

The accent stays on links, selection, and focus. Quote bars and code blocks are
neutral surfaces. Settings > Editor > Use a comfortable reading width turns the
measure off for large tables and code.

## Source editor

`MarkdownStyler` changes attributes only. The string, undo, find, and copy stay
plain text. It skips marked text (IME) and restyles when the text, font, accent,
or `useMarkdownStyling` changes.

| Token | Use |
|---|---|
| `useMarkdownStyling` | Settings > Editor toggle. Default on, saved in `vnotes.markdownStyling`. |
| `.tertiaryLabelColor` | Markdown markers, fences, list markers, and rules. |
| Bold base font | Heading text, at the same point size as body. |
| `AccentColor.text(for:isDark:)` | Link titles, underlined. |
| `.secondaryLabelColor` | Image alt text; never underlined. |
| `.tertiaryLabelColor` | Image syntax, `![` and `](path)`. |
| Monospaced base font | Inline code and fenced code. |
| 6–8% label background | Inline code fill. |
| `CodeBlockStyle` | Fenced code panel: 8 pt radius, 12 pt side inset, 10 pt top and bottom, 18 pt from the text around it. The editor and preview share it. |
| `.secondaryLabelColor` | Blockquote text. |

No rainbow syntax. One accent, one muted marker color, and the person's own
type size.

## Search

| Token | Use |
|---|---|
| `.primary` | Result title. |
| `.secondary` | Snippet base and line number. |
| `Palette.accentText` + bold | Matched term in a snippet. |
| `SidebarSearchField` | The one search control, pinned at the top of the sidebar. |

Search is reached from the sidebar field, Edit > Search Notes…, or
Option-Command-F. There is no magnifier in the detail toolbar: the detail
toolbar holds only the three actions on the open note (Preview, Export, and
Read Aloud), as one group with `.controlSize(.small)`.

The toolbar subtitle is always present: the current folder, `#tag`, All Notes, or
the search result count.

Find in the open note uses the source editor while editing and the preview's
rendered `NSTextView` in Markdown preview. Replace is editing-only: in preview
the replace field and buttons disable, and the bar says "Switch to editing to
replace".

## Preview and links

`MarkdownPreviewTextView` is a read-only `NSTextView`. `MarkdownRenderer` sets
the `.link` attribute for http, https, and mailto, so links open in the browser.
The preview keeps the same reading measure and 3 pt leading as the editor.

`LinkPreviewCard` is the hover card:

| Token | Use |
|---|---|
| 360 pt | Card width, with 16 pt padding. |
| 56 pt | Thumbnail: `og:image`, else the accent globe. |
| `.headline` / `.callout` / `.caption` | Title, description, site, and URL. |
| `.bordered` | Open Link button. |
| `LinkPreviewLoader` | Loading, loaded, unsupported, or failed. |

The fetch is HTTPS only, ephemeral, cookie-free, 8 s, 1 MB, and caches 40
previews. It starts after 0.35 s over the link and never executes HTML. HTTP
links get an insecure-link message instead.

## Pictures

| Element | Use |
|---|---|
| `.Note.assets/` | Hidden folder beside the note. Never shown in the library. |
| 2048 px | Long-edge cap when a picture is stored. Larger files scale down. |
| Reading measure | Maximum drawn width in preview and PDF. |
| `.tertiaryLabelColor` | Image syntax markers in the source editor. |
| `.secondaryLabelColor` | Alt text in the source editor; missing-file placeholder in preview. |
| Accent, underlined | The `Remote image` placeholder: a click-to-save action. |
| 8 pt radius | HTML export image and placeholder block. |
| 4–6% label fill | HTML placeholder block only; never accent. |

Rules:

- Pictures are content, never chrome. No accent fill, border, or shadow.
- Local files only. A missing file shows `Image not found: <alt> — Locate
  file…` and opens a picker that copies the chosen file beside the note. An
  unreadable file says `Image can't be opened: <alt>`. A remote URL shows
  `Remote image: <alt>` in the link style; clicking it downloads once (HTTPS,
  8 s, 15 MB), stores the picture, and rewrites the link. Never fetch on open,
  on preview, or on scroll.
- HTML export embeds local pictures as data URIs. A remote placeholder stays a
  real link, so a browser can load it if the reader clicks and is online.
- The source editor styles the line as text: muted syntax, secondary alt, no
  underline, and no inline thumbnail.
- The preview alt text is the attachment's accessibility description.
  Right-click a drawn picture for Open Image, Reveal in Finder, and Copy
  Image. The remote placeholder shows a “Click to save beside the note”
  tooltip.

## Tables

| Element | Use |
|---|---|
| Preview table | `NSTextTable`, 6 pt cell padding, 1 pt border at 18% label color, header fill at 7% label color. |
| Table sheet | Editable grid with a bold header row, a 1.5 pt accent focus ring, and borderless row/column menus. |
| Markdown | Pipe table with padded columns and a left, center, or right alignment row. |

Tables are neutral content, never accent-filled. The sheet and preview use system
fields, borders, and text colors so light, dark, and Increase Contrast follow
the window.

## Settings

One window with a full-height sidebar of six panes on the left and one grouped
`Form` on the right. There is no title bar header: the traffic lights sit over
the sidebar and the content runs to the top edge. The window opens on the pane
last used (`vNotes.settingsTab`) and stays resizable.

| Pane | Holds | Symbol |
|---|---|---|
| General | Status bar, library, saving, restore defaults | `gearshape` |
| Appearance | System / Light / Dark, Accent (System, Plum, Garnet, Ocean, Forest, Amber, Rose) | `paintpalette` |
| Editor | Font size, monospaced font, reading width, Markdown styling | `textformat` |
| Speech | Voice model, language, voice, speed, sample | `waveform` |
| Assistant | Providers, default provider, web search | `sparkles` |
| Shortcuts | Every key command | `keyboard` |

Rules that apply to every pane:

- The sidebar is a `List` with `.listStyle(.sidebar)` and one labeled row per
  pane, with a few points of vertical padding so the rows breathe. The detail
  pane fills the rest of the window.
- The window is 720 pt wide at minimum, 760 by 620 by default. The detail pane
  scrolls only when its content is taller than the window.
- Actions are borderless `Label` buttons: a symbol plus text on a transparent
  background. Destructive actions use `Color(nsColor: .systemRed)`. The one
  exception is the single primary action in an empty state.
- Settings apply at once. No Save, Apply, or Cancel.
- Two to five non-visual choices are radio buttons; beyond that a menu `Picker`.
- Accent uses a visual grid, max four cards per row. Each card is a mini window
  preview with the accent selection bar, the accent name, and an accent border
  plus checkmark when selected. Never use an accent-filled card.
- Help text goes in the section footer, never in a row label. Section footers
  align leading; `LabeledContent` values align trailing.
- A label says what the setting does, as a statement.
- Trailing values line up. Use `LabeledContent`.
- No control has a focus ring when the window opens.

## Window tabs

`NoteTabBar` sits above the editor in the detail column, one tab per open note.

| Token | Use |
|---|---|
| 34 pt | Tab strip height, on `windowBackgroundColor`. |
| 26 pt | Tab height, with a 7 pt continuous radius. |
| 120–220 pt | Tab width range. Titles truncate at the tail. |
| `Color.primary.opacity(0.08)` | Active tab fill. A 1 pt `Color.primary.opacity(0.12)` border. |
| `Palette.accent` | Document icon on the active tab only. |
| `.callout` | Tab title. Active is medium weight and `.primary`; the rest are `.secondary`. |
| 20 × 20 pt | Close button hit area. It appears on the active tab and on hover. |

The plus button at the trailing edge creates a note. The strip scrolls
horizontally; it never wraps or shrinks tabs below 120 pt. When tabs overflow,
borderless scroll chevrons appear in the leading and trailing corners while
the pointer is inside a 48 pt corner zone. They scroll by one tab width, are
disabled at their end of the strip, and are hidden otherwise. While a note is
read aloud, its tab swaps the document icon for the accent waveform, matching
the sidebar row.

## Sidebar

The sidebar is a `List` with `.listStyle(.sidebar)`. Three sections: Folders,
Tags, Notes. One navigation level, at most two filter levels.

| Row | Use |
|---|---|
| `filterRow(title:systemImage:count:…)` | Folders and tags. A 16 pt icon, the label, and the count on the trailing edge. |
| `noteRow(_:)` | Notes in the current filter. |
| `settingsRow` | The gear row pinned at the bottom of the sidebar. |

Rules:

- The sidebar toolbar holds the two creation actions, New Note
  (`square.and.pencil`) and New Folder… (`folder.badge.plus`), in one
  `ToolbarItemGroup(placement: .primaryAction)`. Both mirror the File menu
  (⌘N and ⇧⌘N) and the sidebar context menu; the folder button opens the
  shared `NamingSheet`. Keep them one group so the toolbar stays at three
  groups in total.
- The Settings row sits in `.safeAreaInset(edge: .bottom)` so it stays put
  while the list scrolls, below a `Divider`.
- A borderless button inherits the scene tint, which colors it with the
  accent. The Settings row sets its colors explicitly:
  `Color(nsColor: .secondaryLabelColor)` for the icon and
  `Color(nsColor: .labelColor)` for the label.
- Every row carries an accessibility name and a `.help` string. VoiceOver
  reads the row name; the tooltip is the same string.
- The count is `.monospacedDigit()` so the column does not jitter.
- Note rows show the title, folder, and one trailing edited date. On hover the
  date yields to the ••• menu; never stack an excerpt, folder, and date.
- Active filter icons use `Palette.accent`; inactive icons use `.secondary`.
- The `List` owns selection, keyboard navigation, and VoiceOver. System keeps
  the native selection pill; every brand accent fills the selected note row
  with `Palette.accent`.

## Empty states

Use `ContentUnavailableView` (or a pane's equivalent) with one action and the
shared `EmptyStateBadge`: a 48 pt circle at 12% accent with a 22 pt monochrome
symbol in the accent's text shade. The badge is decorative; the action keeps the
accent. No entrance animation.

## Motion

System transitions only. No custom animation in the app. SwiftUI honors
Reduce Motion on its own. A new animation needs a named token and a Reduce
Motion check before it lands. The sidebar and tab waveforms are the documented
exceptions; both hold still when Reduce Motion is on.

## Speech

Two engines share one service. Kokoro-82M is the English default; Phonon 40M
adds French, German, Spanish, Portuguese, and Arabic. Models live in
Application Support, not in the app bundle, so the shipped app stays small.

| Token | Use |
|---|---|
| `SpeechModelCatalog.all` | Kokoro 82M, Phonon 40M Multilingual, and Phonon 40M Arabic, in Settings order. |
| `SpeechModel` | One model: engine, languages, zip URL and checksum, size, license, and directory. |
| `SpeechService.shared` | The one speech service. It owns the active model, the player, and the download. |
| `SpeechService.State` | The active model's state: `notInstalled`, `downloading`, `preparing`, `speaking`, `ready`, `failed`. |
| `SpeechVoiceCatalog.all` | Kokoro's 28 fixed voices, in Settings order. |
| `SpeechVoiceCatalog.defaultVoiceID` | `af_heart`. |
| `PhononBridge.availableVoices(at:)` | Phonon voices read from the installed `bundle.json`. |
| `MarkdownSpeech.prose(from:)` | Turns note Markdown into prose. The syntax is removed, the words stay. |
| `KokoroBridge` / `PhononBridge` | The only files that import their engine packages. |

Rules:

- Settings > Speech has a Model picker, one Download/Remove row for the active
  model, a Language picker only for the multilingual model, a Voice picker
  filtered to that language, and a license row. The Speed slider appears only
  for Kokoro; Phonon's pace is fixed in the export and its footer says so.
- Phonon bundles arrive as zips. Verify the catalog SHA-256, unpack with UTF-8
  paths, and install with `PhononModels`. Never ship a model in the app.
- The read-aloud button sits in the detail column's toolbar, over the column
  it acts on. The same action sits in a note's sidebar menu under the name
  Read Aloud, and reads that note even when it is not the open one. While that
  note is being read, the item reads Stop Reading.
- The button is disabled only when no note is open. It is never disabled for a
  missing voice model.
- The button shows `speaker.wave.2` when idle, `stop.fill` while speaking, and
  `speaker.slash` when the selected voice model is missing.
- A missing voice model adds a small accent badge (`arrow.down.circle.fill`)
  to the button's top-right corner, and the tooltip says the model downloads
  in Settings. Clicking the button opens Settings on the Speech tab, so the
  button never dead-ends.
- Markdown is stripped before the text reaches the voice. A reader should not
  hear "asterisk asterisk".
- While the note is read, the note's sidebar row and its tab swap their document
  icon for an accent `waveform`. Both mark the same thing: this is the note
  being read.
- A selected sidebar row uses `Palette.onAccent` for the waveform, so it stays
  visible on the system selection pill and on any brand accent row fill.
- The waveform uses the variable-color symbol effect. With Reduce Motion on, it
  stops animating.
- There is no ring or glow around the note body while it is read.
- Fenced code blocks are skipped. Code read aloud is noise.
- Kokoro is about 100 MB; the Phonon bundles are about 90–94 MB, and about
  twice that on disk after Core ML compiles them. Downloads happen in Settings,
  never silently, and the person can remove them again.
- Kokoro is Apache 2.0. Phonon 40M is CC BY-NC 4.0 (non-commercial) and its
  voices are Apache 2.0. Settings shows the license and links; the full text
  lives in `THIRD_PARTY_NOTICES.md`.

## Icon

The app icon is an Icon Composer document at `Icon/AppIcon.icon`, compiled by
`tools/make_icon.sh`. SF Symbols only in the UI,
monochrome, each with a `.help` and an accessibility label. Icon-only
controls get a 20 × 20 pt minimum hit area. Brand color belongs in the app
icon, the About panel, and the shared empty-state badge, never in chrome.
