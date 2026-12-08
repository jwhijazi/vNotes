# vNotes — Publish Plan (GitHub Release v1.0.0)

> Live tracker for taking vNotes public: MIT-licensed, free ad-hoc `.dmg`
> on GitHub Releases, Ko-fi support for `jwhijazi`.
>
> **How to use this file:** when a task finishes, change `- [ ]` to
> `- [x]` and add the date completed in the Progress log at the bottom.
> When every task in a phase is done, mark the phase `Done` in the
> status table. Nothing is committed or pushed without explicit
> approval (see `AGENTS.md` approval rules).

## Decisions (locked)

| Decision | Choice |
|---|---|
| Licence | **MIT** |
| Distribution | **Free, ad-hoc signed DMG** (Gatekeeper instructions; no $99/yr Apple Developer / notarization for v1) |
| Downloads | GitHub Releases on `github.com/jwhijazi/vNotes` |
| Support | Ko-fi: <https://ko-fi.com/jwhijazi> (`.github/FUNDING.yml`) |
| Release automation | Manual for v1.0.0; GitHub Actions after launch |
| Architecture | **Apple silicon (arm64) only for v1** — universal build fails inside KokoroCoreML on x86_64 under SDK 27 (`Float16`); Intel support is backlog |

## Legend

- `[You]` — only Jalal can do it
- `[Me]` — assistant does it
- `[Together]` — assistant does it, Jalal reviews/approves before it lands
- 🚪 **Approval gate** — stop, show the diff/results, wait for explicit approval to commit/push

## Status

| Phase | Name | Status |
|---|---|---|
| 0 | Decisions | ✅ Done — 2026-12-08 |
| 1 | Clean & audit the repo | ✅ Done — 2026-12-08 |
| 2 | Harden the release build (local) | ✅ Done — 2026-12-08 |
| 3 | Capture fresh visuals | ⏳ Not started |
| 4 | README rewrite + Ko-fi wiring | ⏳ Not started |
| 5 | Go public on GitHub | ⏳ Not started |
| 6 | Publish Release v1.0.0 | ⏳ Not started |
| 7 | After launch: automation & backlog | ⏳ Not started |

---

## Phase 0 — Decisions

- [x] Licence: **MIT** — 2026-12-08
- [x] Distribution: **ad-hoc signed DMG, free** (Gatekeeper instructions instead of $99/yr notarization) — 2026-12-08
- [x] Ko-fi handle confirmed: **jwhijazi** (page verified live) — 2026-12-08

## Phase 1 — Clean & audit the repo (before anything goes public)

- [x] `[Me]` Remove scratch files: `11389`, `11446`, `Pasted ....tiff`, `repomix-output.xml` (moved to `~/.Trash/vnotes-phase1-cleanup-2026-12-08/`, recoverable); `ai_plan.md` untracked (`git rm --cached`) + added to `.gitignore`, kept locally — 2026-12-08
- [x] `[Me]` Create `LICENSE` (MIT, © Jalal Hijazi) — 2026-12-08
- [x] `[Me]` Fix `LSMinimumSystemVersion` 14.0 → **15.0** in `Scripts/Info.plist` to match `Package.swift` — 2026-12-08
- [x] `[Me]` Secrets audit: no real keys/tokens in tracked files (patterns + keyword sweep; only variable plumbing and dummy test values like `"sk-test"`) — 2026-12-08
- [x] `[Me]` Run `swift test` — **428 passed, 3 skipped (speech, off by default), 0 failures** — 2026-12-08
- 🚪 **Approval gate:** show diff → Jalal approves → commit + push

## Phase 2 — Harden the release build (locally first)

- [x] `[Me]` Update `Scripts/build.sh`: output versioned DMG + generate `SHA256SUMS.txt` — name is `vNotes-1.0.0-arm64.dmg` (arch from `uname -m`) after the universal-build decision below — 2026-12-08
- [x] `[Me]` Update the DMG's `Read me.txt`: drag to Applications, **right-click → Open first time** (ad-hoc/Gatekeeper), `xattr -cr` fallback, Apple silicon + macOS 15+, where notes live, MIT/GitHub + Ko-fi links (also fixed quoted-heredoc bug that printed a literal `$VERSION`) — 2026-12-08
- [x] `[Together]` Clean build `./Scripts/build.sh release` → mount DMG → install & launch fresh → create/edit/restart a note — DMG verified (contents, checksum, codesign, plist 1.0.0/macOS 15); app copied from DMG to an isolated dir and launched; ⌘N created a real note file + sidecar (temp removed after); synthetic typing did not land in the editor (automation focus), so typed-content persistence rests on the test suite — 2026-12-08
- 🚪 **Approval gate:** show diff + test results → Jalal approves

## Phase 3 — Capture fresh visuals

- [ ] `[You]` Capture from the **live app** (not snapshots — they flatten materials): editor (light), Markdown preview, Assistant panel, Read Aloud/Speech settings, link-preview card
- [ ] `[You]` *(optional, high-value)* 20–30s screen recording: type → ⇧⌘R preview → press Read Aloud (assistant advises on crop/compress for GitHub)
- [ ] `[Me]` Replace stale `docs/images/editor.png` + `link-preview.png`; resize/optimize all images

## Phase 4 — README rewrite + Ko-fi wiring

- [ ] `[Me]` Rewrite `README.md`: centered hero + icon → badges (latest release, macOS 15+, MIT) → screenshot/GIF → **Download button** → Gatekeeper warning box → features (Write / Organize / Preview & Export / Read Aloud / Assistant / Privacy) → shortcuts → build from source → Support → Licence
  - Key fix: features rewritten from the *actual current app* (Assistant, Kokoro speech, export, images/tables) — drop the old "tabs" claims
- [ ] `[Me]` Add `.github/FUNDING.yml` → `ko_fi: jwhijazi` (makes GitHub show the ♥ Sponsor button on the repo)
- [ ] `[Me]` Add `.github/ISSUE_TEMPLATE/` (bug + feature) and a short `CONTRIBUTING.md`
- [ ] `[You]` Ko-fi polish: update bio to mention vNotes; confirm **PayPal/Stripe is connected** in Ko-fi Settings → Payments (test coffee — verify payouts work *before* announcing)
- 🚪 **Approval gate:** Jalal reviews rendered README/preview → approve → commit + push

## Phase 5 — Go public on GitHub

- [ ] `[You]` GitHub → repo Settings → change visibility to **Public** (only after Phases 1–4 are pushed — order matters)
- [ ] `[You]` Set repo **About**: description ("A calm, fast Markdown note editor for macOS — plain files, no account, works offline") + topics (`macos`, `swift`, `markdown`, `notes`)
- [ ] `[Together]` Verify in an incognito/private window: README renders, Ko-fi badge + Sponsor button work, MIT licence detected in sidebar

## Phase 6 — Publish Release v1.0.0 (manual first time)

- [ ] `[Me]` Build final release DMG + checksum; draft release notes (Highlights / Install + Gatekeeper / Requirements / Known limitations: ad-hoc)
- [ ] `[You]` Create tag + draft Release on GitHub, attach `vNotes-1.0.0.dmg` + `SHA256SUMS.txt`, publish
- [ ] `[Together]` Smoke test as a stranger: follow README download link → install → right-click open → first note → quit/reopen
- [ ] `[You]` Post on Ko-fi ("vNotes 1.0 is out — free for macOS") and anywhere else

## Phase 7 — After launch (do not block v1.0.0 on these)

- [ ] `[Me]` GitHub Actions workflow: push tag `v*` → auto-test → auto-build DMG → attach to draft release (test on v1.0.1)
- [ ] Backlog: Apple Developer $99/yr notarization + Sparkle auto-update when downloads justify it

---

## Progress log

| Date | Item | Notes |
|---|---|---|
| 2026-12-08 | Plan created | Decisions locked: MIT, ad-hoc, Ko-fi `jwhijazi`. Ko-fi page verified live. |
| 2026-12-08 | Phase 1 tasks done | Scratch → Trash (recoverable); `ai_plan.md` untracked + gitignored; `LICENSE` (MIT) added; `LSMinimumSystemVersion` → 15.0; secrets audit clean; `swift test`: 428 passed, 3 skipped, 0 failures. **Awaiting approval to commit + push.** |
| 2026-12-08 | Phase 1 approved & pushed | Jalal approved the gate; committed and pushed to `origin/main`. Phase 1 ✅ Done. |
| 2026-12-08 | Phase 2 architecture decision | Universal build fails inside KokoroCoreML on x86_64 under SDK 27 (`Float16` errors; x86_64 deprecated for macOS 27.2 target). Jalal chose: **ship Apple-silicon-only v1** (`vNotes-1.0.0-arm64.dmg`, disclosed in Read-me/README); Intel = backlog. |
| 2026-12-08 | Phase 2 tasks done | Clean release build OK (`vNotes-1.0.0-arm64.dmg`, 8.8 MB, `SHA256SUMS.txt` verifies, codesign valid, plist 1.0.0 / min macOS 15.0); DMG contents + Read-me verified mounted; isolated launch OK, live ⌘N created note file + sidecar (temp `Untitled 15.md` removed; older `work/Untitled 15.md` untouched; user's running instance left alone); `swift test` **All tests passed** (428 passed, 3 skipped; one transient `AssistantChatStoreTests` timeout flake under full-suite load — passed isolated and on full rerun). **Awaiting approval to commit + push.** |
| 2026-12-08 | Phase 2 approved & pushed | Jalal approved the gate; committed and pushed to `origin/main`. Phase 2 ✅ Done. |
