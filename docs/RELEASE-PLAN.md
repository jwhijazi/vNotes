# vNotes — Publish Plan (GitHub Releases v1.0.0 → v1.1.0)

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
| Release automation | Manual for v1.0.0 and v1.1.0; GitHub Actions after launch |
| Architecture | **Apple silicon (arm64) only** — KokoroCoreML and PhononCore are arm64-only; Intel support is backlog |
| Speech models | Kokoro 82M (Apache-2.0) is the English default; Phonon 40M (CC BY-NC 4.0, non-commercial) adds FR/DE/ES/PT/AR. Phonon zips are hosted on the `phonon-models-v1` prerelease and downloaded on demand. |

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
| 3 | Capture fresh visuals | ✅ Done — 2026-12-09 |
| 4 | README rewrite + Ko-fi wiring | ✅ Done — 2026-12-09 |
| 5 | Go public on GitHub | ✅ Done — 2026-12-09 |
| 6 | Publish Release v1.0.0 | ✅ Done — 2026-12-09 |
| 7 | After launch: automation & backlog | ⏳ Not started |
| 8 | Release v1.1.0: multilingual speech, highlight, web import | ✅ Done — 2026-12-13 |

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

- [x] `[You]` Capture from the **live app** (not snapshots — they flatten materials), saved into `docs/images/` with these exact names — 2026-12-09:
  - [x] `editor-light.png` — hero shot: demo note in the source editor, live Markdown styling visible
  - [x] `preview-light.png` — same note after ⇧⌘R (rendered view)
  - [x] `link-preview.png` — hover card over an HTTPS link (replaces stale one)
  - [x] `assistant-light.png` — Assistant panel (⌥⌘A) with a question + answer about the demo note (never capture an API-key field)
  - [x] `speech.png` — Settings ▸ Speech pane (assistant cropped the sheet from the full-window capture)
  - [x] *(optional)* `editor-dark.png` — same as hero, Dark appearance
- [x] `[You]` *(optional, high-value)* 20–30s screen recording saved as `docs/images/demo.mov`: type → ⇧⌘R preview → press Read Aloud — supplied (24s dark-mode demo), converted by assistant — 2026-12-09
- [x] `[Me]` Replace stale `docs/images/editor.png` + `link-preview.png`; resize/optimize all images (1800px PNGs; speech cropped to the Settings sheet); convert recording to `demo.gif` (960×634, 240 frames, 10 fps, 265 KB) via an AVFoundation exporter (no ffmpeg on this Mac). Originals (.tiff/.mov) + stale `editor.png` moved to `~/.Trash/vnotes-phase3-originals-2026-12-09/` — 2026-12-09

## Phase 4 — README rewrite + Ko-fi wiring

- [x] `[Me]` Rewrite `README.md`: centered hero + icon → badges (latest release, macOS 15+, MIT) → screenshot/GIF → **Download button** → Gatekeeper warning box → features (Write / Organize / Preview & Export / Read Aloud / Assistant / Privacy) → shortcuts → build from source → Support → Licence — 2026-12-09
  - Key fix: features rewritten from the *actual current app* (Assistant, Kokoro speech, export, images/tables) — drop the old "tabs" claims. All 8 image refs verified present; renders clean via pandoc.
- [x] `[Me]` Add `.github/FUNDING.yml` → `ko_fi: jwhijazi` (makes GitHub show the ♥ Sponsor button on the repo); YAML validated — 2026-12-09
- [x] `[Me]` Add `.github/ISSUE_TEMPLATE/` (bug + feature + `config.yml` with Ko-fi contact link) and a short `CONTRIBUTING.md` — 2026-12-09
- [x] `[You]` Ko-fi polish: update bio to mention vNotes; confirm **PayPal/Stripe is connected** in Ko-fi Settings → Payments — Jalal confirmed done 2026-12-09
- 🚪 **Approval gate:** Jalal reviews rendered README/preview → approve → commit + push

## Phase 5 — Go public on GitHub

- [x] `[You]` GitHub → repo Settings → change visibility to **Public** (only after Phases 1–4 are pushed — order matters) — 2026-12-09
- [x] `[You]` Set repo **About**: description + topics (`macos`, `swift`, `swiftui`, `markdown`, `notes-app`, `productivity`, `open-source`, `apple-silicon`) — API-confirmed 2026-12-09
- [x] `[Together]` Verify in an incognito/private window: README renders ✅, Ko-fi badges ✅ (2 rendered links), MIT licence detected ✅ (API `spdx_id: MIT` + sidebar), ♥ **Sponsor button live** ✅ (after enabling Settings ▸ General ▸ Features ▸ Sponsorships; logged-out fetch shows `showSponsorButton:true` + `sponsor-button` "Sponsor jwhijazi/vNotes") — 2026-12-09

## Phase 6 — Publish Release v1.0.0 (manual first time)

- [x] `[Me]` Build final release DMG + checksum; draft release notes (Highlights / Install + Gatekeeper / Requirements / Known limitations: ad-hoc) — clean rebuild at `1c0304f`: `vNotes-1.0.0-arm64.dmg` (8.8 MB, SHA-256 `7b4f9dc8…cb0`, `shasum -c` OK); `swift test` All tests passed; DMG mount/launch/⌘N smoke test passed (temp note removed, user's running instance untouched) — 2026-12-09
- [x] `[You]` Create tag + draft Release on GitHub, attach `vNotes-1.0.0-arm64.dmg` + `SHA256SUMS.txt`, publish — `v1.0.0` published 2026-12-09 (API: not draft, not prerelease; assets 9,253,911-byte DMG + checksums) — 2026-12-09
- [x] `[Together]` Smoke test as a stranger: follow README download link → install → right-click open → first note → quit/reopen — downloaded public assets, `shasum -c` OK and byte-identical to local build (`7b4f9dc8…cb0`, matches API digest), mounted + launched copied app, ⌘N created note file (temp cleaned) — 2026-12-09
- [x] `[You]` Post on Ko-fi ("vNotes 1.0 is out — free for macOS") and anywhere else — Jalal confirmed posted 2026-12-09

## Phase 7 — After launch (do not block v1.0.0 on these)

- [ ] `[Me]` GitHub Actions workflow: push tag `v*` → auto-test → auto-build DMG → attach to draft release (test on v1.0.1)
- [ ] Backlog: Apple Developer $99/yr notarization + Sparkle auto-update when downloads justify it

## Phase 8 — Release v1.1.0 (multilingual speech, highlight, web import)

- [x] `[Me]` Add Kokoro + Phonon speech models, the Settings model/language/voice picker, per-model install/remove, and the license footer. Phonon 40M multilingual and Arabic bundles are exported and hosted on the `phonon-models-v1` prerelease — 2026-12-13
- [x] `[Me]` Add `==highlight==` in the editor and preview, plus Format > Highlight (`⇧⌘H`) — 2026-12-13
- [x] `[Me]` Add New Note from Web Page… (`⇧⌘O`): HTTPS fetch and conversion, picture storage, Source line, and an optional Assistant pass — 2026-12-13
- [x] `[Me]` Add preview selection Assistant actions, read-position polish, and shortened window titles — 2026-12-13
- [x] `[Me]` Update `AGENTS.md` (local), `README.md`, `docs/BRIEF.md`, `design/DESIGN-SYSTEM.md`, `docs/GLOSSARY.md`, `THIRD_PARTY_NOTICES.md`, and the version to 1.1.0 — 2026-12-13
- [x] `[Me]` `swift test`: **479 passed, 7 skipped, 0 failures**. Gated Phonon engine tests (French/Arabic) and the hosted-download test passed — 2026-12-13
- [x] `[Together]` Build `vNotes-1.1.0-arm64.dmg`; verify checksum, codesign, plist version/minimum OS; mount and launch smoke test — 12,804,445 bytes (12 MB), SHA-256 `95c8f288…51476`; codesign valid, plist 1.1.0 / macOS 15.0, arm64; mounted and v1.1.0 launch verified; public asset checksum matched — 2026-12-13
- [x] `[You]` Publish `v1.1.0` with the DMG + `SHA256SUMS.txt`; confirm `phonon-models-v1` stays a prerelease — https://github.com/jwhijazi/vNotes/releases/tag/v1.1.0 published 2026-12-13; `latest` is v1.1.0; the model release remains a prerelease — 2026-12-13
- [ ] `[You]` Optional: refresh `docs/images/speech.png` with a clean Settings-window capture and announce the release

Release notes should call out multilingual on-device speech, `==highlight==`, New Note from Web Page…, preview polish, macOS 15+/Apple silicon, ad-hoc Gatekeeper instructions, and the on-demand model downloads.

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
| 2026-12-09 | Phase 3 started | Shot list issued to Jalal (hero editor, preview, link-preview card, Assistant, Speech; optional dark + GIF). Existing `docs/images/`: stale `editor.png` (2000×1424) + `link-preview.png` (784×544), both from Dec 2 — to be replaced. |
| 2026-12-09 | Phase 3 captures received, retake needed | All 6 shots + `demo.mov` (24s, 2654×1752) received as .tiff and inspected. Stills need one fix: the Phase-3 instruction text pasted at the demo note's bottom ("Press ⌘,… / How to shoot a window…") shows in editor/preview/link-preview/assistant/dark shots — Jalal to delete those 3 lines from the demo note and retake those 5 (hide Inspector ⌃⌘I for cleaner hero). `speech` shot is reusable with a crop to the Settings sheet. `demo.mov` is clean as-is (separate dark-mode demo: typing → ⇧⌘R preview → Read Aloud waveform) — will convert to GIF via AVFoundation (no ffmpeg on this Mac). |
| 2026-12-09 | Phase 3 retakes + processing done | Jalal deleted the instruction lines and retook 5 shots (Inspector hidden); all inspected clean. Finals in `docs/images/`: `editor-light/preview-light/link-preview/assistant-light/editor-dark.png` (1800px, ~900 KB each), `speech.png` (cropped 1505×1237, 148 KB), `demo.gif` (960×634, 240 frames @10fps looping, 265 KB). Stale `editor.png` deleted; .tiff/.mov originals in `~/.Trash/vnotes-phase3-originals-2026-12-09/`. **Awaiting approval to commit + push.** |
| 2026-12-09 | Phase 3 approved & pushed | Jalal approved the gate; committed and pushed to `origin/main`. Phase 3 ✅ Done. |
| 2026-12-09 | Phase 4 docs done (pending Jalal) | New `README.md` (hero icon `docs/images/app-icon.png` generated from the built `.icns`, demo GIF, download + Gatekeeper warning, feature sections with fresh screenshots, shortcuts, licence), `.github/FUNDING.yml` (`ko_fi: jwhijazi`), issue templates + `config.yml`, `CONTRIBUTING.md`. Verified: all image/link targets exist, pandoc renders clean, YAML parses. Ko-fi bio supplied to Jalal — his paste + PayPal/Stripe check still pending. **Awaiting approval to commit + push.** |
| 2026-12-09 | Ko-fi updated by Jalal | Bio pasted mentioning vNotes; PayPal/Stripe confirmed connected. |
| 2026-12-09 | Phase 4 approved & pushed | Jalal said "kofi done, commit this phase"; committed and pushed to `origin/main`. Phase 4 ✅ Done. |
| 2026-12-09 | Pre-Phase 5 cleanup | Per Jalal's decision: `AGENTS.md` untracked (`git rm --cached`) + gitignored — agent instructions stay local; `CONTRIBUTING.md` covers public contributors. Tracked-file audit + full-history secret scan otherwise clean. |
| 2026-12-09 | Phase 5 visibility flipped + verified (Sponsor pending) | Jalal set repo Public + About/topics. Logged-out API confirms: `private:false`, MIT (`spdx_id: MIT`), description + 8 topics, community profile detects README/LICENSE/CONTRIBUTING; rendered page shows README images + 2 Ko-fi links. GitHub ♥ Sponsor button absent (`showSponsorButton:false`) — GitHub docs require Settings ▸ General ▸ Features ▸ Sponsorships enabled; handed back to Jalal to toggle. |
| 2026-12-09 | Phase 5 Sponsor button verified | Jalal enabled Sponsorships (existing `FUNDING.yml` with `ko_fi: jwhijazi` confirmed unchanged on `main`). Logged-out refetch: `showSponsorButton:true`, heart icon + `sponsor-button` "Sponsor jwhijazi/vNotes" present. Phase 5 ✅ Done. |
| 2026-12-09 | Phase 6 build + smoke test done | Final clean rebuild at `1c0304f` (the commit to tag `v1.0.0`): DMG 8.8 MB + `SHA256SUMS.txt` verify OK; codesign valid, arm64, plist 1.0.0 / macOS 15.0; `swift test` All tests passed; isolated DMG-copy launch + ⌘N note creation verified (temp `Untitled 17.md` removed). Release notes drafted for Jalal — **awaiting his tag/publish on GitHub**. |
| 2026-12-09 | Phase 6 published + stranger-verified | Jalal published `v1.0.0` (2026-12-09T18:54Z). Public assets downloaded fresh: DMG SHA-256 `7b4f9dc8…cb0` matches `SHA256SUMS.txt`, the local build, and the GitHub asset digest; mounted, launched, ⌘N note creation verified (temp cleaned). Only remaining Phase 6 task: Jalal's Ko-fi announcement post. |
| 2026-12-09 | Phase 6 complete | Jalal posted the Ko-fi announcement. Phase 6 ✅ Done — **vNotes 1.0.0 is publicly released**. Remaining plan items are Phase 7 (post-launch backlog, optional). |
| 2026-12-13 | v1.1.0 features complete | Kokoro + Phonon 40M speech (EN/FR/DE/ES/PT/AR, on-demand Core ML bundles, per-model voice/language, license footer), `==highlight==`, New Note from Web Page…, preview selection/read-position polish, shortened window titles. `swift test`: 479 passed, 7 skipped, 0 failures; gated Phonon engine and hosted-download tests passed. Phonon models hosted on `phonon-models-v1`. |
| 2026-12-13 | v1.1.0 release prep | `VERSION` → 1.1.0; README badge/artifact table/shortcuts/features and release plan updated. Awaiting release build, DMG verification, and publish. |
| 2026-12-13 | v1.1.0 built + published | Commit `de9d43c` pushed to `main`. Release build succeeded (one pre-existing Sendable warning in `DragPayload.swift`). DMG 12,804,445 bytes, SHA-256 `95c8f288…51476`, codesign valid, plist 1.1.0/macOS 15, arm64. Mounted DMG and launched the v1.1.0 app copy; public asset downloaded and checksum matched. `v1.1.0` is the latest release; `phonon-models-v1` stays a prerelease. Optional speech screenshot/announcement remains. |
