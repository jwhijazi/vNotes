# vNotes Assistant — v1 plan

## Goal

Let people use their own AI provider inside vNotes to do two things:

1. **Generate a new note** from a topic they describe.
2. **Ask questions about the note they are reading**, and use the answer.

The person brings the provider. vNotes ships no model and no key, and works
with local providers (Ollama, LM Studio) and cloud providers (OpenAI,
Anthropic, Grok, DeepSeek, MiniMax, OpenCode, or any OpenAI-compatible
endpoint).

v1 is deliberately simple: chat and generate. No autonomous agent, no tools,
no library-wide reasoning.

## Decisions already made

| Decision | Choice |
|---|---|
| Panel placement | Right-side panel, replacing the Inspector while active |
| Name in the UI | Assistant |
| v1 scope | Chat + generate only |
| System instruction | Built into the app, the same for every provider, not editable in v1 |
| Provider marks | Bundled marks where permitted, always with the provider name in text |

---

## 1. The Assistant panel

A right-side panel that opens on the Assistant, not the note metadata. Only one
right panel is visible at a time: opening the Assistant hides the Inspector;
closing the Assistant restores the Inspector if it was open before.

### Layout, top to bottom

- **Header:** the active provider and model, a **Local** or **Cloud** badge, and
  a **New Chat** button.
- **Context row:** the note being asked about, and what part of it is being
  sent: `Selection · 42 words`, `Whole note · 812 words`, or
  `Whole note · shortened to 6,000 words`.
- **Conversation:** prompts and answers as plain text blocks. No bubbles, no
  gradients, no special AI color. Markdown in an answer renders as it does in
  the preview.
- **Answer actions:** Copy, Insert at Caret, Replace Selection, Create Note.
  They appear only on a finished answer.
- **Composer:** multi-line prompt field, Send button, and Stop while an answer
  is streaming.

### Behaviour

- A selection is the default context. With no selection, the whole note is
  used. A small control lets the person switch between **Selection** and
  **Whole Note**.
- The context chip always says what will be sent, in words.
- Very long notes are shortened to about 6,000 words and the chip says so.
  There is no silent truncation.
- Answers stream into the panel. The note is never written to while the answer
  is streaming.
- Switching notes stops an in-flight answer and says so. An answer must never
  land on a note it was not asked about.
- The conversation belongs to the note and lasts for the session. It is not
  saved to disk in v1 and is gone when the window closes.
- The panel never edits a note on its own. Insert and Replace are explicit
  clicks, and each is one undoable edit.
- If no note is open, the panel explains that the Assistant answers about an
  open note, and the composer is disabled.

### Selection actions

Right-click a selection in the editor:

- **Ask Assistant**
- **Explain**
- **Summarize**
- **Improve Writing**

Each opens the panel with that request and the selection as context. The
result is a normal answer with the same actions; nothing is applied
automatically.

---

## 2. New Note with Assistant

A sheet, not the panel, so it can be wide and focused.

### Flow

1. The person opens **New Note with Assistant…** (File menu, sidebar, or the
   toolbar plus menu).
2. They type a topic, choose an optional folder, and choose **Short**,
   **Medium**, or **Long**.
3. They press **Generate**.
4. The sheet shows an **editable title** and **editable body**, with **Edit /
   Preview**, **Regenerate**, and **Create Note**. Preview renders the Markdown,
   including tables, before the note is created.
5. **Create Note** writes a normal note to the chosen folder, opens it in a new
   tab, and selects it. Cancel writes nothing.

### Rules

- Nothing is written to the library until **Create Note**.
- The draft is fully editable before it becomes a note. The person is never
  handed a note they did not see.
- The note is created with the app's normal title convention and becomes a
  normal note afterwards: autosave, history, tags, export.
- **Create Note** is disabled while the title or body is empty.
- **Create Note from Answer** in the panel opens this same sheet, prefilled
  with the answer as the body and a suggested title. There is one creation
  path, and the person always confirms.
- No tags are generated in v1.

---

## 3. Providers and Settings

A sixth Settings tab, **Assistant** (`sparkles`), with a provider list and an
add/edit sheet. This changes the "five tabs" statement in the brief.

### Provider setup

Presets that fill the base URL for you:

| Preset | Runs |
|---|---|
| Ollama | On this Mac |
| LM Studio | On this Mac |
| OpenAI | Cloud |
| Anthropic | Cloud |
| Grok | Cloud |
| DeepSeek | Cloud |
| MiniMax | Cloud |
| OpenCode | Cloud |
| Custom | Either |

Each provider has a name, a kind, a base URL, an API key when needed, and a
default model. **Test Connection** reports success or a plain-language reason
in the same place.

### Models

- The model list is fetched from the provider after a successful connection.
- The person picks a default provider and a default model for the Assistant.
- If the list cannot be fetched, the person can type a model name by hand.
- A provider row shows its default model and a **Local** or **Cloud** badge.

### Provider marks

A small provider mark makes the list easier to scan, without turning the
window into a logo wall.

- **Where they appear:** the Add Provider preset list, each saved provider row
  in Settings, the model picker, and the Assistant panel header.
- **Treatment:** one official mark in a fixed 20 pt slot, drawn as a
  monochrome template so it follows light, dark, and Increase Contrast. The
  provider name always sits beside it in text, so the mark is never the only
  identifier.
- **Fallback:** custom providers and unknown providers use a neutral two-letter
  monogram. The preset menu uses the provider's SF Symbol when no asset exists.
- **Accessibility:** the mark is decorative. VoiceOver reads the provider name,
  not "logo", and the row keeps its existing accessibility label.
- **Licensing:** the marks come from SVG Logos, built on the CC0
  `gilbarbara/logos` collection. Every bundled mark is credited with its source
  and trademark owner in `THIRD_PARTY_NOTICES.md`. A provider with no
  permission gets the fallback, never a scraped or recreated logo.
- **No network fetch:** marks ship with the app. vNotes never downloads a logo
  at runtime, so the UI works offline and leaks nothing.
- **No endorsement:** the settings text says vNotes "works with" these
  providers. A logo never implies partnership or sponsorship.
- **Custom provider:** uses the fallback monogram, since there is no brand to
  show.

### Keys and privacy

- API keys are stored securely in the macOS Keychain, never in the notes
  library, preferences files, logs, or exports.
- A saved key is never shown again. The editor says a key is saved, lets the
  person type a replacement, and offers **Remove Key**. Opening the editor
  never reads the key, so it never asks for the login password.
- vNotes never logs prompts, note content, or answers.
- The first time a note is sent to a **cloud** provider, the person confirms
  once. Local providers never ask.
- Conversations are not stored on disk in v1.
- Ollama and LM Studio are labelled **On this Mac**, and the settings text says
  plainly that nothing leaves the computer with them.

---

## 4. The built-in instruction

Every request carries one instruction, built into vNotes and the same for every
provider. It is not editable in v1; it is what makes the Assistant behave like
a writing assistant instead of a generic chatbot. The instruction is not shown
in the panel, and it is never written into a note.

### Base instruction

> You are the Assistant in vNotes, a Markdown notes app for macOS. You are a
> helpful assistant focused on documents, notes, and writing. Always answer in
> Markdown: headings, paragraphs, lists, tables, links, and fenced code where
> they help. Never return HTML. Never wrap an entire answer in a single code
> fence. When note text is provided as context, base your answer on it and do
> not invent details that are not there. If the context does not contain the
> answer, say so plainly. Keep the writing clear and concise.

### Chat task

Appended when the person asks about a note:

> Answer the person's question about the open note below. Return only the
> answer, in Markdown.

### Generate task

Appended when the person asks for a new note:

> Write a complete, well-structured Markdown note about the topic below. Start
> with one level-one heading as the title. Use short sections and lists where
> they help. Do not add a table of contents. Do not wrap the note in a code
> fence. Return only the note.

The chosen length is added as a plain instruction: **Short** about 150–250
words, **Medium** about 400–600, **Long** about 800–1,200.

### Output rules

- Every answer is Markdown text. Generated notes are saved as `.md` files;
  chat answers stay in the panel until the person inserts, copies, or creates
  a note from them.
- An answer never renders as raw HTML, and the whole answer is never one code
  block.
- Markdown that the person inserts into a note is stored as plain Markdown, so
  the preview, export, and read aloud all treat it like any other note text.
- If the provider ignores the instruction and returns plain text, vNotes still
  shows it as text; it does not pretend the answer was Markdown.

---

## 5. Rules that always hold

- Every request carries the built-in instruction, and every answer is
  Markdown.
- The Assistant never changes a note or creates one without an explicit click.
- Insert and Replace are single undoable actions.
- The context chip always matches what is actually sent.
- No API key ever appears in the library, defaults, logs, or exports.
- No prompt or answer is written into the note automatically.
- A provider is always named in text beside its mark; a mark is never the only
  identifier, and no mark is fetched at runtime.
- Cloud means network; Local means on this Mac. The UI never blurs the line.
- One accent, native controls, system materials. No "AI" styling, no custom
  chrome, no decorative gradients.
- Errors are words, not status codes or JSON.
- Switching notes cancels an in-flight request.

---

## 6. Commands and shortcuts

Proposed, pending your approval:

| Command | Where | Shortcut |
|---|---|---|
| New Note with Assistant… | File, sidebar, sidebar `•••`, toolbar | ⌥⌘N |
| Show/Hide Assistant | View, toolbar | ⌥⌘A |
| Ask Assistant | Editor context menu | — |
| Explain / Summarize / Improve Writing | Editor context menu | — |

These are added to **Settings > Shortcuts** and to the command map in
`docs/BRIEF.md`. They are disabled while Markdown preview is active, except
Show/Hide Assistant.

---

## 7. Empty and error states

| Situation | What the person sees |
|---|---|
| No provider configured | "Add a provider to start." + **Open Assistant Settings** |
| No note open | "Open a note to ask about it." Composer disabled. |
| Local provider not running | "Can't reach Ollama at localhost:11434. Is it running?" |
| Wrong key | "The provider rejected the key. Update it in Assistant Settings." |
| Rate limited | "The provider is rate limiting. Try again in a moment." |
| Offline | "You're offline. Cloud providers need a connection; local providers still work." |
| Missing model | "That model isn't available. Pick another in Assistant Settings." |
| Long note | Context chip: "shortened to 6,000 words" |
| Empty answer | "The provider returned an empty answer. Try again." |
| Stopped | "Stopped." The partial answer stays, marked as stopped. |
| Switched notes mid-answer | "Stopped when you switched notes." |

---

## 8. Build order

Each step ends in something I can show you in the running app.

1. **Provider setup.** Settings tab, add/edit/remove, presets, local vs cloud,
   provider marks, Keychain storage, test connection, default provider and
   model.
2. **Generate a note.** Built-in instruction, New Note with Assistant sheet,
   draft, regenerate, create, and the note opens normally.
3. **Assistant panel.** Right-side layout, context row, streaming chat, stop,
   new chat, per-note session, Markdown answers.
4. **Use the answer.** Copy, insert at caret, replace selection, create note
   from answer, and the selection actions.
5. **Commands and states.** Menus, shortcuts, toolbar, sidebar entries, all
   empty and error states.
6. **Documentation and verification.** Update the brief and design system;
   verify with one local provider and one cloud provider.

---

## 9. Definition of done

- [ ] A local provider (Ollama or LM Studio) can be added, tested, and used.
- [ ] A cloud provider can be added, tested, and used.
- [ ] A custom OpenAI-compatible endpoint works with a base URL and key.
- [ ] The key survives a relaunch and is never visible in plain text after
      saving.
- [ ] Editing a saved provider never reads the key or prompts for the login
      password.
- [ ] Every request carries the built-in instruction, whichever provider is
      active.
- [ ] Every answer renders as Markdown and never as raw HTML.
- [ ] Generating a note writes nothing until **Create Note**.
- [ ] The Assistant answers about a selection and about a whole note.
- [ ] Insert, Replace, and Create Note from Answer all work and are undoable.
- [ ] Switching notes stops an in-flight answer.
- [ ] Long notes are shortened with a visible notice.
- [ ] Provider marks appear in Settings and the Assistant header, always with
      the provider name, with a symbol fallback and no runtime download.
- [ ] Every error state above shows words, not a raw error.
- [ ] Light and dark appearances look native and unchanged in character.
- [ ] `swift test` passes, including new tests for the Assistant's rules.
- [ ] The brief, design system, and shortcut list are updated.

---

## 10. Out of scope for v1

- Tool calling, or an assistant that creates, edits, or searches notes on its
  own.
- Library-wide context, semantic search, or embeddings.
- Saved conversation history.
- Streaming directly into the note, inline completion, or automatic rewriting.
- Auto-tagging, auto-titling existing notes, or note summarization on a
  schedule.
- Images, audio, attachments, or file uploads.
- Cost tracking, token dashboards, or usage limits.
- Editing the built-in instruction, custom system prompts, or per-provider
  personas.
- Sync of Assistant settings between Macs.

## 11. Small choices I will make unless you say otherwise

- The conversation is per note and per session, in memory only.
- The first cloud send is confirmed once per provider.
- The panel replaces the Inspector; closing it restores the Inspector.
- The draft sheet is one sheet reused by both "New Note" and "Create Note from
  Answer".
- `⌥⌘N` and `⌥⌘A` as the two shortcuts.
- Provider marks are monochrome templates, not full-color brand marks.
