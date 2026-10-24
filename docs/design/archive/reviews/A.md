# Design review — Agent A
Screens: Main, GroupsFilter, GroupsSearch, GroupsSettled, Friends, AddPerson, ContactPicker, ContactName, Activity, EmptyGroups, EmptyFriends, EmptyActivity, Search, AdvancedSearch.
Checked light + dark via `design/tools/shot.sh`. Ordered by severity (P0 → P3). Cross-screen items flagged for other agents.

## P0 — Blocking

### 1. [CROSS-SCREEN] FAB permanently covers the primary CTA / last list row, and the list can't scroll to reveal it
Screens: **Main**, **GroupsFilter**, **GroupsSettled**, **Friends**, **Activity** (also likely any list screen other agents own, e.g. GroupDetail, FriendDetail).
- The "Add expense" FAB (`position:absolute; right:16px; bottom:84px`) sits directly on top of the "Start a new group" pill on Main/GroupsFilter/GroupsSettled — in the light screenshot the button literally reads "Start a ne[w group]" with the rest hidden under the FAB.
- Worse: the scroll container that holds the list is `overflow: hidden`, not `overflow-y: auto` (see Main.html, GroupsFilter.html, GroupsSearch.html, GroupsSettled.html, Search.html, AdvancedSearch.html, ContactPicker's inner list). If the runtime doesn't itself provide scrolling, "Start a new group" is unreachable — not just visually blocked but functionally dead.
- **Fix**: (a) change list containers from `overflow:hidden` to `overflow-y:auto` (Activity.html already does this correctly — copy that pattern); (b) add `padding-bottom` on the list equal to FAB height + margin (currently 96px isn't enough once "Start a new group" is the last element — bump to ~150px) OR move "Start a new group" above the FAB's row, OR make the FAB hide/collapse on scroll-to-bottom. Recommend reporting this pattern to the owning agent/dev since it's shared scaffolding, not per-screen.

### 2. Add person / Rename contact dialogs: primary and secondary actions are visually identical
Screens: **AddPerson**, **ContactName** (dialog pattern likely shared with other agents' modals).
- "Cancel" and "Add person" (AddPerson.html line 151-152) — both `color:var(--brand); font-size:15px; font-weight:700`, no fill, no border, no distinguishing weight. Same for "Cancel"/"Add" in ContactName.html (line 125-126).
- A user cannot tell which action is destructive-neutral vs. confirming, and there's no clear default/primary affordance at all in a form dialog — violates the brand rule that sage is reserved for "the primary CTA" (this makes *two* actions look primary, or none).
- **Fix**: make the confirm action a filled `var(--brand)` pill button (`background:var(--brand); color:var(--on-brand)`) matching the "Apply filters" / "Start a new group" pattern used elsewhere; keep Cancel as a plain text link in `var(--text-2)`.

## P1 — Major

### 3. [CROSS-SCREEN] Avatar/expense icon tiles use `var(--text)` instead of `var(--on-accent)` for the icon color
Screens: **Activity**, **Search**, **AdvancedSearch** (likely shared code with GroupDetail/ExpenseDetail owned by other agents).
- Brief explicitly states: "Avatar/group colours are only `--av-sage --av-blue --av-sand --av-rose --av-terracotta --av-mint --av-sky --av-peach`, **with `--on-accent` text/icon**."
- But every expense-type icon tile in Activity.html/Search.html/AdvancedSearch.html sets `color: var(--text)` on top of `--av-terracotta`, `--av-blue`, `--av-rose`, `--av-peach`, `--av-sage` backgrounds (e.g. Activity.html lines 108, 114, 120, 124, 130, 136, 142, 148, 154). In dark mode `--text` is near-white which happens to read fine, but in light mode `--text` is `#181817` (near-black) on mid-saturation colors like `--av-terracotta` (`#9A7160`) — contrast is inconsistent screen-to-screen and breaks the token contract (Main.html's group-icon tiles correctly use `--on-accent`).
- **Fix**: replace `color: var(--text)` with `color: var(--on-accent)` on all expense-category icon tiles in Activity.html, Search.html, AdvancedSearch.html.

### 4. FAB shadow and dialog scrim/sheet shadows use raw `rgba()`, not tokens
Screens: Main, GroupsFilter, GroupsSearch, GroupsSettled, Friends, AddPerson, ContactPicker, Activity, EmptyGroups, EmptyFriends, EmptyActivity.
- `box-shadow: 0 6px 20px rgba(0,0,0,0.45)` on every FAB; `background: rgba(0,0,0,0.6)` on every scrim; `box-shadow: 0 -8px 30px rgba(0,0,0,0.5)` on the GroupsFilter sheet.
- Brief: "Never write a raw hex or rgb colour. Use a token." There's no `--shadow` or `--scrim` token in `tokens.css` today.
- **Fix (needs new tokens — flagging, not inventing)**: request `--shadow-fab`, `--shadow-sheet`, and `--scrim` tokens from the token owner (values can stay `rgba(0,0,0,…)` since shadows/scrims are usually fine as raw alpha-black, but per the brief's letter this should still be centralized so it can be tuned per-theme, e.g. dark theme scrim could be `rgba(0,0,0,0.75)` for enough separation against the already-dark `--bg`).

### 5. Non-clickable activity row is visually identical to clickable rows
Screen: **Activity**.
- "Rohan paid you ₹500.00" (line 107) is a plain `<div>`, not an `<a>`, while every other row is `<a href="ExpenseDetail...">`. Both use identical padding/typography/hover-less styling — nothing signals that the payment row doesn't navigate anywhere.
- **Fix**: either make payment rows tappable (to a payment detail/receipt view) or visually de-emphasize non-interactive rows (e.g. no chevron/pointer affordance is fine, but consider `cursor:default` equivalent — at minimum this should be a documented, intentional distinction, not an accidental one).

### 6. AdvancedSearch: paired inputs and content likely clip at the card edge
Screen: **AdvancedSearch**.
- The screenshot shows the second field in "Date range" ("26 Sep") and "Amount" ("Max") sitting flush against the phone frame's right edge with no visible right padding, unlike every other screen's 16px page margin. Given the outer frame is `overflow:hidden`, this reads as content overflow, not just tight spacing.
- **Fix**: re-check the flex math on `.flex; gap:8px` rows with `box-sizing:border-box` inputs — verify the parent's `padding:8px 16px 24px` is actually being inherited by this row (it's several nested divs deep) and that no fixed widths were used instead of `flex:1`.

## P2 — Minor

### 7. "V3" badge on AdvancedSearch reads as a leftover dev/version artifact
Screen: **AdvancedSearch**.
- `<span>...V3</span>` next to the "Advanced search" title (line 102) has no explained meaning to a user — looks like an internal build tag, not product copy. Brief says don't change product meaning, so flagging rather than removing outright, but this should be clarified or cut — it fails the "match real world" heuristic (a user has no idea what "V3" means here).

### 8. AdvancedSearch has no "Clear/Reset filters" affordance
Screen: **AdvancedSearch**.
- Only "Apply filters" is present. Once a user selects Food + Travel + Aarav, there's no fast way back to a clean slate short of deselecting each chip individually. Minor User Control/Freedom gap (Nielsen #3).

### 9. GroupsSettled duplicate group icon
Screen: **GroupsSettled**.
- "Weekend Trek" (settled) reuses the exact same luggage/briefcase icon as "Goa Trip" (active) one row above — makes the settled section look like a copy-paste artifact rather than a distinct group. Low-stakes since settled rows are deliberately muted, but worth a different glyph if these are meant to be visually distinct groups.

### 10. ContactPicker: no empty/no-results state for the search field
Screen: **ContactPicker**.
- `#cp-search` has no companion "No contacts found" state documented. Since this is a device-contacts search, a no-match state is a realistic edge case (Nielsen #9 / cognitive-load "Riley" persona). Flag for whoever owns empty-state copy conventions.

## P3 — Polish

### 11. Friends list row inconsistency: some show "In <Group>", others show computed multi-source strings
Screen: **Friends**.
- Compare "Aarav Shah — In Goa Trip" vs. "Rohan Patel — ₹900.00 in Goa Trip · you owe ₹400.00 non-group" (line 139) vs. "Isha Nair — ₹650.00 in Office Lunch · ₹150.00 non-group" (line 151). The secondary line's grammar shifts between a simple membership tag and a compact balance breakdown with no visual separation rule for when each appears — reads fine individually but the pattern isn't obviously systematic. Consider documenting the rule (e.g. "show breakdown only when balance spans >1 source") so future screens stay consistent.

### 12. EmptyGroups/EmptyFriends CTA button width is a fixed px value, not content-driven
Screens: **EmptyGroups** (`width:220px`), **EmptyFriends** (`width:180px`).
- Works today but is fragile if copy changes length (e.g. localization). Minor, low priority given brief says not to change copy/flow.

---

## What's working
- Money-direction rule (colour + text pairing, e.g. "you are owed"/"you owe") is applied consistently everywhere I reviewed — good adherence to the brand rule.
- Dark mode contrast is solid across all 14 screens; no legibility regressions found switching themes.
- The `av-*` avatar palette + initials pattern in Friends/ContactPicker is clean, calm, and matches the "no gradients/glows" mandate.
- Empty states (EmptyGroups/EmptyFriends/EmptyActivity) have appropriately warm, specific copy and a clear single CTA — good match-content-to-context.

## Needed tokens (not invented, flagging for token owner)
- `--scrim` (currently `rgba(0,0,0,0.6)` inline on every sheet/dialog backdrop)
- `--shadow-fab` / `--shadow-sheet` (currently raw `rgba(0,0,0,0.45)` / `rgba(0,0,0,0.5)` inline)
