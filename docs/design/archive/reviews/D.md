# Design review — Group D
Screens: AddExpense, AddExpenseSuggest, EditExpense, ExpenseDetail, ExpenseDelete, CategorySheet, DatePicker, NoteSheet, ChoosePayer, PaidAmounts, ReceiptAttach, Recurring, RecurringEdit, Comments.
Method: read every screen's HTML, screenshotted all 14 in light + dark via `design/tools/shot.sh` (390×{844,1000,1100}), reviewed against `AGENT_BRIEF.md`, `tokens.css`, and the `impeccable` critique framework (Nielsen heuristics, cognitive load, personas, P0–P3 severity).

Legend: **P0** blocking, **P1** major, **P2** minor, **P3** polish.

---

## P0 — Blocking

### 1. AddExpenseSuggest: the "Rohan Patel" friend row is not interactive
`design/screens/AddExpenseSuggest.html` line ~127: the Friends-section suggestion row is a plain `<div>`, not an `<a>`/`<button>` like every other row on the same screen (Contacts row uses `<a href="ContactName.dc.html">`, "Add as new person" uses `<button>`). A user who taps the single most-relevant, top-ranked suggestion gets nothing. This blocks the primary task of the screen (pick a person to add).
**Fix:** wrap the Rohan Patel row in `<a href="AddExpense.dc.html" ...>` matching the Contacts row's markup/padding, with `color:var(--text)`.
**Cross-screen:** check every other suggestion/list-row pattern in the bundle for the same non-interactive-div mistake — this looks like a copy-paste slip, not a one-off.

---

## P1 — Major

### 2. Category-swatch icon color violates the token contract (cross-screen, ~8 screens)
Brief: "Avatar/group colours are only `--av-*`, with `--on-accent` text/icon." Every category swatch (the 52×52 / 44×44 / 64×64 rounded tile with the fork-and-knife / suitcase / bed / cart / etc. icon) instead sets `color: var(--text)`:
- `AddExpense.html`, `EditExpense.html`: category tile, `background: var(--av-terracotta); color: var(--text)`
- `ExpenseDetail.html`, `ExpenseDelete.html`, `Comments.html`: same 44–64px header icon tile
- `CategorySheet.html`: **all six** category options (Food/Travel/Stay/Groceries/Entertainment/General) use `color: var(--text)` on their `--av-*`/`--surface-3` backgrounds
- `NoteSheet.html`: the parent-context category tile
- `ReceiptAttach.html`: cart icon on `--av-sage`

This is systematic, not incidental — it reads as the token was swapped globally by find/replace and missed this one role. Visually it mostly survives today because `--text` happens to have enough contrast against the mid-tone `--av-*` colors in both themes, but it breaks the brand contract (this is exactly the kind of drift the "never invent, use --on-accent" rule exists to prevent) and will diverge the moment `--av-*` values are retuned.
**Fix:** swap `color: var(--text)` → `color: var(--on-accent)` on every category/group icon tile listed above. Person avatars already do this correctly (see `ChoosePayer.html`, `PaidAmounts.html` — good reference pattern).
**Flag for other agents:** search your own screens for `background: var(--av-` paired with `color: var(--text)` — likely the same slip elsewhere in the bundle.

### 3. PaidAmounts: "₹800.00 left" misuses `--neg` (money-direction color) for a validation state
`PaidAmounts.html` line ~337: `<span style="... color: var(--neg)">₹800.00 left</span>`. `--neg` is reserved by the brief for "you owe" money direction; here it's flagging that the paid-amounts don't yet sum to the total (an incomplete-form state, not a debt). Reusing it teaches users the wrong association and undercuts the "money direction is never shown by colour alone, always pair with text" rule the moment this color also means "form incomplete."
**Fix:** use `--danger` (it already gates the disabled Save checkmark, so it's semantically "this is blocking submission") or a neutral `--text` + icon. Also: the disabled Save checkmark in the header gives zero explanation why it's disabled — a user has to notice the small red total at the very bottom. Add inline text near the total ("Enter ₹800.00 more to match the total") or make the remaining-amount row itself the error message.
**Needed token?** No new token needed — `--danger` covers this; just stop reusing `--neg`.

### 4. RecurringEdit: selected radio ("Monthly") shows no visible checked state
`RecurringEdit.html` line ~501: `<input type="radio" name="repeat" checked style="width:20px;height:20px;accent-color:var(--brand)">`. In both light and dark screenshots, **no radio in the "Repeat" sheet shows a filled dot** — Never/Weekly/Monthly/Yearly all render as identical empty circles even though Monthly is marked `checked`. Relying on bare `accent-color` on a native radio is fragile across renderers/browsers; here it visibly fails, and a user has no way to tell what's currently selected (Recognition-rather-than-recall violation, and this is the entire point of the screen).
**Fix:** build a custom radio dot (small pseudo-element or inline SVG filled with `var(--brand)` when checked) instead of depending on native `accent-color` rendering. This is a shared control — flag it as a component other groups' forms (RecurringEdit-style pickers) likely reuse.

### 5. ReceiptAttach: empty/attached states are conflated
`ReceiptAttach.html`: the receipt box always renders the grey "camera icon + Receipt photo" placeholder, and "Replace photo" / "Remove" always render together underneath, regardless of whether a photo exists. That combination is contradictory — an empty state shouldn't offer "Replace" or "Remove," and a state with a photo shouldn't show the empty placeholder icon.
**Fix:** two explicit states — empty: dashed-border tile + single "Add photo" button; attached: actual thumbnail + "Replace photo"/"Remove" pair. This is very likely a shared receipt-attach pattern other screens/groups touch (add-expense flow) — worth confirming with whoever owns that component.

### 6. NoteSheet has no cancel/escape affordance
`NoteSheet.html`: header is just "Add a note" (no close `×` unlike `CategorySheet.html`, no Cancel unlike `DatePicker.html`'s dialog). Only action is "Save note"; the only way out without saving is the drag handle / a browser back gesture, which isn't a labeled, discoverable control. Violates "User Control and Freedom" and breaks the pattern used by two sibling sheets in the same flow.
**Fix:** add a close `×` in the header (match `CategorySheet.html`'s pattern: title left, 36×36 icon-button right) or a "Cancel" text action next to "Save note".
**Cross-screen:** the three bottom-sheet patterns in this set (CategorySheet: title+X; DatePicker: Cancel/OK footer; NoteSheet: Save-only) are three different exit conventions for the same "modal sheet" component. Worth standardizing one dismiss convention across all bottom sheets bundle-wide.

### 7. `--text-3` fails 4.5:1 contrast against `--surface`/`--bg` (token-level; cross-screen)
`--text-3:#86837D` on white `--surface` (#FFFFFF) computes to **~3.8:1**, below the brief's 4.5:1 minimum for body text (secondary text is allowed to floor at 12px but the brief doesn't relax the contrast requirement, and this text sits at 14–15px, i.e. body-text size). Affected instances I found in this batch: `AddExpense.html`/`EditExpense.html` "Enter names, groups or contacts" placeholder link text (15px), `AddExpenseSuggest.html` "No matching groups" (14px). I don't own `tokens.css`, so reporting rather than changing it — **please retune `--text-3`** (darken toward `#77746E` or lower, both themes) or restrict its use to ≥18px / decorative-only text. Dark-mode `--text-3:#7C7D81` against `--bg:#111214` should also be re-checked (looked borderline-passable in the dark screenshots but wasn't computed precisely).

---

## P2 — Minor

### 8. AddExpense / AddExpenseSuggest / RecurringEdit: large dead space below the form
All three screens top-align their content and leave 40–60% of the 390×844 canvas empty (see `AddExpense.png`: content ends ~y=500, canvas is 844 tall). `ExpenseDetail` by contrast fills the frame naturally because it has more content. This isn't wrong exactly (room for a keyboard when a field is focused), but as a static comp it reads unbalanced and doesn't clearly signal "form is complete, nothing else to see here" vs. "still loading." Consider anchoring the bottom-bar chips group closer to the form with `justify-content:flex-start` and a max-height, or add a subtle secondary element (recent-category chips, split-preview) to make the empty space intentional rather than accidental.

### 9. Recurring: leftover placeholder token "[AMOUNT]"
`Recurring.html` line ~448: `Non-group · [AMOUNT] · Yearly` — literal bracket placeholder shipped in the mock copy for "Gym membership." Not a meaning change, just finishing the content: replace with a real amount (e.g. `₹4,999.00`) matching the other two rows' format.

### 10. DatePicker: day buttons are 36px, under the 44px touch-target minimum
`DatePicker.html` line 94: `.dp-day{width:36px;height:36px;...}`. The brief requires ≥44px touch targets. Grid cells are ~44–47px wide (330px dialog / 7 columns) but the button itself is only 36px with `margin:0 auto`, so the tappable area is smaller than the visual cell and below spec. This is a shared calendar-day-cell pattern — flag for whoever owns date-picker components elsewhere in the bundle.
**Fix:** bump `.dp-day` to 40–44px (cell width allows it) or keep the visual size and wrap in a 44px invisible hit-area.

### 11. Comments/ExpenseDetail-family: `overflow:hidden` on scrollable regions
Several content wrappers (`Comments.html`'s comment list, `ExpenseDetail.html`'s outer content div) use `overflow:hidden` rather than `overflow-y:auto`. Fine for a fixed-height static comp with today's sample data, but a real thread with 20+ comments or an expense split among 15 people will silently clip content with no scrollbar and no indication more exists. Flag for the runtime/engineering handoff — not something to "fix" in a static mock, but worth a note so it isn't shipped as literal CSS.

### 12. ChoosePayer / PaidAmounts avatar colors don't shift in dark mode
`tokens.css` defines `--av-sage/--av-blue/--av-sand/--av-rose/--av-terracotta/--av-mint/--av-sky/--av-peach` only in the `:root` (light) block — none are redefined under `@media (prefers-color-scheme:dark)`. In the dark screenshots the avatar chips still read correctly (values happen to have enough contrast against the dark surfaces via the also-unchanged `--on-accent:#FFFFFF`), but this is presumably an oversight rather than intent, since every other role token got a dark variant. Flagging for the tokens owner rather than guessing new values.

---

## P3 — Polish

### 13. Inconsistent bottom-sheet "grabber" affordance vs. real interactivity
The drag-handle bar (`width:36px;height:4px;background:var(--disabled)`) appears on `CategorySheet`, `NoteSheet`, `RecurringEdit`'s Repeat sheet — good, consistent visual — but none of these screens are live/interactive here so it's unverifiable whether it's actually draggable. No action needed now; just confirm with engineering that the drag affordance is functional, since it's the *only* dismiss method on `NoteSheet` (see P1 #6).

### 14. ExpenseDetail / Comments / ReceiptAttach header badge "V2"/"V3"
Small version-tag pill in the header (`ReceiptAttach.html`, `Recurring.html` show "V3"; `Comments.html` shows "V2"). Unclear to an end user what this means (edit-history version count? Looks like debug/internal labeling leaking into the UI). Worth confirming with product whether this is meant to be user-facing; if it's an edit-count indicator it needs a clearer label ("Edited 3×" or similar) rather than a bare "V3" chip.

---

## Needed tokens (report only — I don't own tokens.css)
- None strictly new. Two asks: (a) retune `--text-3` for AA contrast on `--surface`/`--bg` in both themes (see #7), (b) add dark-mode overrides for the eight `--av-*` tokens for consistency with every other role (see #12).

## Cross-screen patterns likely shared with other agents
- Category/group icon tile color (`--text` vs `--on-accent`) — very likely present outside this screen set too (#2).
- Bottom-sheet dismiss convention (X vs Cancel/OK vs none) is inconsistent even within these 14 screens — worth a single shared spec (#6).
- Custom radio/checkbox rendering reliability (`accent-color` alone isn't rendering a checked state) — likely affects any other radio-group screens (#4).
- Calendar day-cell touch target size (#10) and receipt-attach empty/filled state split (#5) are reusable components other flows probably also hit.
