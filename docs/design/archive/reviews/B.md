# Design review — Agent B
Screens: Account, AccountCurrency, AccountTheme, AccountReset, AccountFaq, AccountPrivacy, AccountOnline, NotificationSettings, Export, LoadingState, ErrorState, SuccessState, DownloadQr

Method: read each screen's HTML, screenshotted light+dark via `design/tools/shot.sh` (4 groups), reviewed against `AGENT_BRIEF.md`, `tokens.css`, and the impeccable critique/audit checklists (Nielsen heuristics, cognitive load, anti-patterns, a11y/contrast/touch-target rules).

---

## P0 — Blocking / breaks the design contract

1. **Missing logo on the three screens the brief explicitly names.** `AGENT_BRIEF.md` lists "Account/About, ... AccountOnline, DownloadQr" as required logo placements. None of `Account.html`, `AccountOnline.html`, or `DownloadQr.html` render the SplitMate mark anywhere.
   - Fix: `Account.html` has no "About" row at all — add one under Help (or a footer lockup) with the mark. `AccountOnline.html` top bar has room next to "Account V2+V3"; simplest is a small mark in the header or an "About SplitMate" row under Help. `DownloadQr.html` has a large empty area below the Copy link/Share buttons (see screenshot) — the mark belongs there, centered, ~56–72px, using the exact brief snippet.

2. **SuccessState: snackbar overlaps and hides the primary CTA.** `SuccessState.html` (a `Main`-list screen with an "Expense added · Beach shack dinner" toast) positions the snackbar at `bottom:84px`, which sits directly on top of "Start a new group" — the button text is fully obscured in both light and dark screenshots.
   - Fix: raise the snackbar further (e.g. `bottom: 148px` or above the CTA + 12px gap), or anchor snackbars to the bottom nav only on screens without a floating bottom CTA. Token-wise no color issue, just position math.

3. **Placeholder/dev copy shipped as visible UI text on DownloadQr.** `[QR generated from app link]` and `[splitmate app link]` render as literal bracketed strings inside the QR tile and under it. These read as broken/unfinished to a user, not as intentional copy.
   - Fix (copy clarity, not meaning-change — allowed by brief): replace with real-looking placeholder copy, e.g. swap the bracket caption for nothing (the QR icon already communicates itself) and show a real-looking link string styled as a link, not a bracket-wrapped token.

---

## P1 — Major

4. **Settings toggles use native `<input type="checkbox">`/`<input type="radio">` instead of a switch/selected-row pattern, and they render with no visible checked state.** `NotificationSettings.html`'s 6 rows are all `checked=""` in source (i.e. "All on", matching the `AccountOnline` summary text), but every screenshot (light + dark) shows plain empty squares — no checkmark. Same for the radio dots in `AccountCurrency`/`AccountTheme`/`Export`: the `checked` row is visually indistinguishable from the unchecked ones.
   - This contradicts Nielsen #1 (visibility of system status) directly: a user can't tell what's on.
   - Fix: don't rely on bare native control styling. Build a custom switch component (pill track + circle thumb, using `--brand`/`--surface-3`) for on/off settings, and a custom filled-dot radio (a ring in `--border-strong` that fills with `--brand` when selected) for single-choice lists. This is also more correct UX: mobile settings screens use switches for booleans, not checkboxes (Match Between System and Real World).
   - Also flag to eng: even if this turns out to be a preview-tool quirk, `accent-color` alone is not enough contrast/affordance at 22px — verify on a real device either way.

5. **Currency/Theme sheet rows aren't fully tappable.** In `AccountCurrency.html` and `AccountTheme.html`, each row is a flex `<div>` with a separate `<label for="...">` (text only) and `<input>` as siblings — the blank space between the label text and the radio (most of the 48–52px row) is dead space, not part of the tap target. Compare `NotificationSettings.html` and `Export.html`, which correctly wrap the whole row in `<label>`.
   - Fix: wrap each currency/theme row in a single `<label>` (matching the other two screens' pattern) so the entire 48–52px row toggles the radio. This is also a touch-target consistency issue across your own 4 screens.

6. **Loading skeleton blocks are nearly invisible against the page background.** `LoadingState.html`'s avatar placeholder and the "wider" text-line placeholder both use `background: var(--surface)`, which in light mode is `#FFFFFF` against a `#F7F6F2` page — ~1.05:1 contrast, essentially invisible (confirmed in the light screenshot: the skeleton rows barely read as anything). Dark mode is only slightly better (`#191A1D` on `#111214`).
   - Fix: use `--surface-2`/`--surface-3` for skeleton blocks (still neutral, but visible), or add a 1px `--border` outline. This directly undermines "loading" as a system-status signal — right now it mostly reads as an empty page.

7. **Raw `rgba(0,0,0,…)` scrims used everywhere instead of a token — cross-screen, not just yours.** `AccountCurrency`, `AccountTheme`, `AccountReset`, `AccountFaq`, `AccountPrivacy` all use `background: rgba(0,0,0,0.6)` for the sheet/dialog scrim, in direct violation of "never write a raw hex or rgb color" in `AGENT_BRIEF.md`. This is not unique to my screens — grepping `design/screens/*.html` finds **31 files** with raw `rgba(0,0,0,...)`, at four different opacities (`0.35`, `0.45`, `0.5`, `0.6`) used inconsistently for what's clearly the same "scrim" role (and `SuccessState.html`'s snackbar shadow is also a raw rgba).
   - **Needed token (report, don't invent):** `--scrim` (e.g. `rgba(0,0,0,.5)` light / a slightly stronger value or a near-black dark surface tint for dark mode) for modal/sheet backdrops, and ideally a `--shadow` token for elevation shadows (snackbar, floating cards) so nothing hand-rolls rgba. This should go in `tokens.css`; flagging to the token owner and to other screen groups since it's shared.

---

## P2 — Minor

8. **AccountReset dialog has no icon/visual weight matching the severity of "delete everything."** Compare `AccountPrivacy.html`, whose dialog uses leading icons per line; `AccountReset.html`'s destructive confirmation is text-only with two plain text links (Cancel / Reset now). For an irreversible "delete all groups, friends and expenses" action, consider a leading warning icon (reusing the `ErrorState.html` triangle glyph in `--danger`) for consistency and higher perceived stakes.

9. **Export "Format" row has button-like styling (border, height, padding matching the tappable date inputs) but is not actually interactive** (CSV is the only option, with an info icon, not a chevron). This creates a false affordance — it looks exactly like the tappable date fields next to it.
   - Fix: either drop the border/box treatment and show it as a plain labeled value ("Format: CSV") if it's fixed for this version, or add a chevron (matching the rest of the app's list-row pattern) if it's meant to expand later.

10. **Export date-range fields are plain `<input type="text">` with typed values ("1 Sep"/"26 Sep"), no calendar affordance**, while the app has a dedicated `DatePicker` screen/pattern used elsewhere. Add a small calendar icon inside each field (or make the field itself look non-editable/tap-to-open, like the other date entry points in the app) so users don't try to type into it.

11. **ErrorState has an empty `<h1></h1>`** ("" — no page title text) next to the back button. Screen readers announce nothing for page context. Either drop the empty heading node or fill it (e.g. visually-hidden "Error").

12. **AccountOnline avatar shows two-letter initials ("SV") while Account (V1) shows one letter ("S")** for the same user profile. Minor identity inconsistency between the two Account variants — pick one initials rule (first name only, or first+last) and use it everywhere the avatar badge appears.

---

## P3 — Polish

13. **NotificationSettings rows have no divider lines** between the six items, while `AccountCurrency`/`Export` lists use a 1px `--surface-2` divider between rows. Minor visual-grouping inconsistency between list patterns in the same section family.

14. Dialog surface in dark mode (`var(--surface-2)` = `#202125`) sits close in value to the scrimmed backdrop; it still reads, but a touch more separation (e.g. `--surface-3` or a subtle border in dark mode dialogs) would strengthen the "this is a floating layer" cue. Low priority — legible as-is.

---

## Cross-screen issues (likely shared with other agents' screens)

- **`--scrim` token missing** (see P1 #7) — affects sheets/dialogs across the whole app (31 files touched by raw rgba, well beyond this group's scope). Recommend adding to `tokens.css` and having all screens with a scrim/backdrop switch to it in one pass.
- **Snackbar/toast shadow** also hand-rolled (`box-shadow: 0 6px 20px rgba(0,0,0,0.35)` in `SuccessState.html`) — same root cause, same fix (a `--shadow` token) would help anywhere else in the app that shows a floating snackbar.
- **Settings-list row pattern**: two competing conventions exist — chevron-only rows (Account.html Preferences/Help) vs. rows with a trailing value + chevron (AccountOnline.html Preferences/Tools). Both are internally consistent but worth a single documented pattern if other agents' settings-adjacent screens (e.g. GroupSettings) diverge.
- **Logo placement**: only Login/ProfileSetup were confirmed elsewhere (not reviewed here) — worth a final pass across *all* the brief's named logo locations (Login, ProfileSetup, DownloadQr, AccountOnline, Account/About) once every agent is done, since 3 of 5 are missing in my group alone.
- **Native form controls (checkboxes/radios) with no visible checked state** (P1 #4) — if any other group's screens use bare `<input type="checkbox">`/`type="radio">` for settings (e.g. GroupSettings, filters), they likely have the same visibility problem and should move to the same custom switch/radio treatment for consistency.

---

## What's working

- Token usage is otherwise clean in this group: money-direction is always paired with "you are owed / you owe" text (never color-only), avatar colors stick to the `--av-*` palette, and typography/weights follow the Inter 400/700/900 system consistently.
- `AccountPrivacy.html`'s icon-led list is a good pattern — calm, scannable, each claim gets a distinct glyph in `--brand`.
- `ErrorState.html` copy is a good example of plain-language recovery (Nielsen #9): names the problem, offers "Try again" and a clear "Go back" escape.
- `Export.html`'s hierarchy (What to export → Date range → Format → primary action) is a clean, well-chunked form — respects the ≤4-groups cognitive-load guidance.
