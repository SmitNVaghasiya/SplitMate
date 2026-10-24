# Shared component rules (phase 2): these OVERRIDE individual reviews where they conflict

All 5 critiques found the same cross-screen problems. Fix them the same way everywhere, so the result reads as one app.
New tokens are now in `tokens.css`: `--scrim`, `--shadow-fab`, `--shadow-sheet`. `--text-3` was also re-tuned for contrast.

## 1. Zero raw colours
Replace every raw `rgba(...)`/hex with a token: overlays → `var(--scrim)`, FAB shadow → `var(--shadow-fab)`, sheet/dialog shadow → `var(--shadow-sheet)`.
Check with `grep -nE "#[0-9A-Fa-f]{3,6}\b|rgba?\(" docs/design/screens/<Name>.html` → it must print nothing.

## 2. FAB ("Add expense"): one pattern
- It is always the labelled pill: receipt icon + "Add expense", 56px tall, radius 28, `background: var(--brand); color: var(--on-brand); box-shadow: var(--shadow-fab)`, right: 16px.
- With bottom nav: `bottom: 84px`. Without nav: `bottom: 24px`. Remove the icon-only "+" circles (NonGroup, FriendDetail, etc.).
- **Nothing tappable may sit under it in the rendered frame.** Scroll regions use `overflow-y: auto` (never `overflow: hidden`) plus `padding-bottom: 160px` so the last item clears the FAB. If an inline CTA like "Start a new group" still lands under the FAB in the screenshot, restyle it as a normal list row (icon tile + label, full width, ≥56px). Don't restyle it as a big outline pill, and make sure it isn't covered.
- Snackbar/toast: `bottom: 84px` (or 24px without nav), left/right 16px, `background: var(--text); color: var(--bg)`, radius 12. While the snackbar shows, the FAB moves up to `bottom: 148px`.

## 3. Dialogs (centred)
- `background: var(--surface)`, radius 20, padding 24, `box-shadow: var(--shadow-sheet)`, over a `var(--scrim)` full-screen overlay. Any popup menu sits ABOVE the scrim (higher z-index).
- Actions are right-aligned text buttons, 44px tall:
  - secondary: `color: var(--text-2); font-weight: 700`
  - primary: `color: var(--brand); font-weight: 900`
  - destructive primary: `color: var(--danger); font-weight: 900`
- Irreversible, high-stakes actions (reset all data, delete group/person/expense) use a filled button for the destructive primary: `background: var(--danger-solid); color: var(--on-accent)`, radius 22, height 44.

## 4. Bottom sheets
- `background: var(--surface)`, top radius 20, `box-shadow: var(--shadow-sheet)`, over a `var(--scrim)` overlay.
- Grab handle: 36×4, radius 2, `var(--border-strong)`, centred, 8px from the top.
- Header row: title on the left (17px, weight 900) + a close ✕ icon button (44×44, `color: var(--icon)`) on the right. **Every sheet has the ✕.** A sheet that commits a value (date, note) also gets its text-button actions per §3 at the bottom.

## 5. Selection controls: no native checkbox or radio inputs (they don't render a checked state)
Build them from spans. The whole row is one `<label>` or `<a>`, ≥48px tall, fully tappable.
- **Radio:** 20px circle, `border: 2px solid var(--border-strong)`. Selected: `border-color: var(--brand)` + a centred 10px dot `var(--brand)`.
- **Checkbox:** 20px, radius 6, `border: 2px solid var(--border-strong)`. Checked: `background: var(--brand); border-color: var(--brand)` + a check icon (stroke 2.4) in `var(--on-brand)`.
- **Switch:** track 44×26 radius 13. Off: track `var(--surface-3)`, knob 22px `var(--surface)` + `box-shadow: var(--shadow-fab)`. On: track `var(--brand)`, knob `var(--on-brand)`.
- Boolean settings are always switches. Pick-one lists are always radios.

## 6. Tiles and avatars
- On any `--av-*` background: `color: var(--on-accent)`. This covers group tiles, category tiles and person initials.
- Neutral tiles (`--surface-3`): `color: var(--icon)`.
- The "You" avatar uses `--av-sage`, not `--brand` (keep brand scarce).
- Skeleton blocks use `var(--surface-3)`.

## 7. Colour semantics
- `--pos` / `--neg` are ONLY for money direction ("you are owed" / "you owe").
- Validation or incomplete state ("₹800 left", "percent ≠ 100%") → `var(--danger)` + a short explanation line. When the form can't save, the Save/✓ uses `color: var(--disabled)`.
- Disabled = `color: var(--disabled)` (plus `border-color: var(--border)` for outlined elements). Never `opacity` on text.
- Destructive text actions → `var(--danger)`.

## 8. Version pills (V2/V3)
These are roadmap markers for planned online features, so keep them, but make them quiet: `background: var(--surface-3); color: var(--text-2); font-size: 11px; font-weight: 700; padding: 2px 8px; radius 10`. Never brand-coloured.

## 9. Copy
Remove debug and placeholder text: `Error state: "…"` prefixes, `[AMOUNT]`, `[QR generated…]`, `[splitmate app link]`, `[Terms]`. Write realistic content instead (e.g. `splitmate.app/get`, "Terms of use").
For the QR, draw a simple QR-like SVG block in `var(--text)` on `var(--surface)` with the logo mark in the centre.
Show errors only in states that can really happen (e.g. the OTP error only after all 6 digits are entered).

## 10. Logo placements
- **Login:** mark 56px + wordmark 28px, stacked left-aligned.
- **ProfileSetup:** mark 40px.
- **Account & AccountOnline:** a footer row, centred: mark 20px + wordmark 14px + "v1.0" in `var(--text-3)`.
- **DownloadQr:** mark in the QR centre + wordmark above the QR.

## 11. Other
- Touch targets ≥44px, including DatePicker day cells and steppers. A stepper at its minimum shows its "−" in `var(--disabled)`.
- Every row that looks tappable is an `<a href="….dc.html">` (use the most sensible target screen). A row that isn't tappable shouldn't look tappable: no chevron.
- The "⋮" button always opens a menu (link to the screen that shows the menu).
- Leave dead vertical space above a sticky footer alone. That's normal on mobile, so don't pad it with filler.
- Show a split's imbalanced state once: on SplitPercent (e.g. "90% of 100% · 10% left" in `var(--danger)`, ✓ disabled). The other split screens stay balanced.
