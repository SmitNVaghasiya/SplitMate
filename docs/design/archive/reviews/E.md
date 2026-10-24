# Agent E — Critique (Phase 1, no edits made)

Screens: SplitEqual, SplitExact, SplitPercent, SplitShares, SplitAdjust, SettleUp, SettleUpOptions, AddMoney, Remind, MultiCurrency, Login, Otp, ProfileSetup.
Reviewed via `design/tools/shot.sh` (light + dark) and direct HTML read.

## P0 — Blocking / brief violations

1. **Login.html never got the real logo.** It still shows the old placeholder: a `var(--brand)` rounded square containing a bidirectional-arrow SVG (`M4 8h14l-3-3M20 16H6l3 3`) — exactly the "⇄ arrows in a green tile" the brief names as the thing to remove. The wordmark next to it is plain `<h1>SplitMate</h1>` in solid `var(--text)`, not the two-tone brand mark specified in AGENT_BRIEF.md.
   - Fix: replace the icon block (lines ~100, `design/screens/Login.html`) with the exact Mark SVG from the brief (`viewBox 0 0 32 32`, logo-sand/olive/sage paths) at ~64px, and replace the `<h1>` with the two-tone wordmark span (`Split` in `var(--text)`, `Mate` in `var(--brand)`, weight 900).
   - Cross-screen: brief explicitly names Login, ProfileSetup, DownloadQr, AccountOnline, Account/About as logo locations — ProfileSetup (mine) currently shows no logo at all (just initials avatar), which is fine since it's step 2 of onboarding, not a splash — but confirm with whoever owns DownloadQr/AccountOnline/About that they've applied the same mark, since Login is the reference implementation and it's currently wrong.

2. **Otp.html error copy ships the internal label as user-facing text.** The banner literally reads: `Error state: "That code didn't match. Check the SMS and try again."` — the `Error state:` prefix and the quote marks are debug/spec scaffolding left in shipped copy.
   - Fix: copy should just be `That code didn't match. Check the SMS and try again.` (drop prefix + quotes). `design/screens/Otp.html` line ~128.
   - Related: the error banner is shown at the same time as a partially-filled code (digits 4-8-1 entered, box 4 focused/empty) — that combination can't really happen (you only get a mismatch after all 6 digits + submit). If this file is meant to document the error state, fill all 6 boxes and give them the danger border instead of leaving 3 empty with an active-focus ring; otherwise the two states read as contradictory to anyone scanning the mock.

## P1 — Major

3. **Every Split*/Settle/AddMoney screen has a large dead zone between content and footer.** SplitEqual/Exact/Percent/Shares/Adjust, SettleUp, SettleUpOptions, AddMoney: the row list or form is short (4 people, or a single amount field), and the sticky footer/CTA is pinned to the bottom of an 844–1000px frame, leaving ~400-600px of empty `var(--bg)` in the middle of the screen (see `design/shots/SplitEqual.png`, `SplitAdjust.png`). This reads as an unfinished/empty screen, not "calm and minimal" — minimalism is supposed to be intentional, this is just unused space.
   - Fix: either vertically center the row list within the content area instead of top-aligning it, or add a small contextual summary (e.g. a one-line "Total ₹4,800.00 · 4 people" card near the top, or a lightweight illustration/receipt icon) to anchor the middle. Cross-screen: this pattern (per-person row list + sticky totals footer) is shared with SplitExact/Percent/Shares/Adjust which likely belong to other agents' groups too — worth a single shared fix rather than 5 one-off patches.

4. **No error/invalid state defined for split-total validation.** SplitPercent only shows "100% of 100%" (balanced); SplitExact/SplitAdjust only show "₹X of ₹X · ₹0.00 left" (balanced). None of the mocks show what happens when percentages don't sum to 100%, or amounts don't cover the total (over/under). Given the footer text is always rendered in `var(--brand)` (success-only color), there's no token/state for "doesn't add up yet" short of reusing `var(--danger)`/`var(--neg)`.
   - Fix: define an imbalanced footer state — text color `var(--danger)` (or `var(--neg)` if it's "not yet an error"), e.g. "₹4,600.00 of ₹4,800.00 · ₹200.00 left" in that color, and confirm the save/checkmark button in the top bar should be disabled (`var(--disabled)`) until balanced. This is Nielsen heuristic #5 (Error Prevention) and #1 (visibility of status) — currently score is weak because only the happy path exists anywhere in the split-mode screens.

5. **"V2"/"V3" pills on Login, Otp, ProfileSetup, MultiCurrency (AddExpense).** A small pill (`background:var(--brand)` or `var(--surface-2)`, text "V2"/"V3") sits in the top-right corner of these screens. Reads as an internal build/variant label that leaked into the shipped mock — if intentional (e.g. marking these as v2 explorations for stakeholder review), it should not use `var(--brand)` (brand is reserved for CTA/selected/positive/links per the brief) and shouldn't look like a permanent UI chrome element. Flagging since it spans screens outside my set too (MultiCurrency/AddExpense) — confirm with brief owner whether these are meant to ship or are review scaffolding to strip before handoff.

## P2 — Minor

6. **SplitShares stepper has no minimum guard shown.** Aarav and Priya are at 1 share with an enabled "–" button (`.stp`) and no visual disabled state — nothing in the mock indicates what happens at 0 shares (removed from split? blocked at 1?). Not fixable without a disabled-button token, but worth defining: `.stp[disabled]` using `var(--disabled)` text/bg so agents don't need to invent it separately.

7. **Body copy tokens are inconsistent: `var(--icon)` used for prose text.** Login's subhead ("Sign in with your phone number…"), Otp's subhead ("Sent by SMS to…"), ProfileSetup's subhead ("This is how friends see you…") all use `color:var(--icon)` (#4A4845 light / #B9BAB6 dark) instead of `var(--text-2)` or `var(--text-3)`, which are the tokens meant for secondary text. `--icon` is darker/higher-contrast than `--text-2`, so it's not a contrast failure, but it's a semantic misuse — a future icon-color change would unexpectedly recolor body copy. Fix: swap to `var(--text-2)` on these three lines (contrast is still ≥4.5:1 in both themes).

8. **SettleUp vs SettleUpOptions show two different interaction models for the same feature.** SettleUp has a collapsed link row ("Payment method and note" + chevron) that navigates to a separate screen; SettleUpOptions shows the same row already expanded inline with UPI/Cash/Other chips + note field, on what looks like the *same* screen title/back target (`FriendDetail.dc.html`). If these are two states of one flow (collapsed → tap → expands in place) rather than two destinations, the chevron direction is the only signal (down vs up) and the screens should probably be the same file with a toggle, not two names implying separate routes. Flag for whoever owns the settle-up flow definition — not something I can resolve without touching flow, which is out of scope.

9. **`--neg` token reused for "amount left to settle."** SettleUpOptions shows `₹150.00 left to settle` in `var(--neg)` (the "you owe" red-brown). That's not really a negative-money amount, it's a progress/remaining indicator — reusing the owe-color for it slightly overstates urgency (before the user has even confirmed the partial payment). Minor; could instead use `var(--text-2)` with the number in `var(--text)`, reserving `--neg` strictly for "you owe" contexts per the brief's money-color rule.

## P3 — Polish

10. Avatar for "You" always renders in `var(--brand)` across every screen (SplitEqual/Exact/Percent/Shares/Adjust, SettleUp ×2, AddMoney, ProfileSetup, Remind's parent header). The brief says brand color should be used sparingly (CTA/selected/positive/links/logo); a "You" avatar on every list row is a repeated, non-interactive use of brand green that dilutes its signal value elsewhere on the same screen (e.g. on SplitAdjust the positive `+₹400.00` amount is also brand-colored, competing with the "You" avatar for the same color). Not asking to change since it's consistent everywhere (likely a deliberate identity choice by another agent/owner) — flagging as a cross-screen question rather than a fix.

## Missing tokens

None needed — all issues above are fixable with existing tokens (`--danger`, `--text-2`, `--disabled`) except #4's "imbalanced" footer state, which can reuse `--danger`/`--neg` rather than requiring a new one.

## Cross-screen / shared-pattern flags for other agents

- **Split-mode tabs** (Equally/Unequally/By percentages/By shares/By adjustment): identical markup across all 5 files, consistent — no issues found in the tab bar itself.
- **Per-person amount rows** (avatar + name + amount/input): consistent 40px avatar, 14px gap, pattern holds across Split*, SettleUp, AddMoney. Good baseline to reuse.
- **Totals/footer bar**: consistently `var(--surface)` + top border, brand-colored status text — but see P1 #4, no non-balanced state exists anywhere in the app for this shared pattern.
- **OTP/auth pattern**: see P0 #2 — the error-state copy bug and contradictory state should be fixed once and treated as the reference for any other OTP/auth screens outside my set.
- **Logo placement**: see P0 #1 — Login is almost certainly the reference screen other agents will copy; it needs to be fixed first.
