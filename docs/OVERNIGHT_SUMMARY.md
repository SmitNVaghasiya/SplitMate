# SplitMate — Overnight Summary (2026-10-24 night → 2026-10-25 morning)

Read this one file to catch up. Details live in `TASKS.md`, `docs/engineering/DECISIONS.md`, `docs/engineering/sessions.md`.

## TL;DR
- **All tasks in TASKS.md sections A and B are done**, plus Export, QR join, Comments + edit history, Supabase login + sync, and iPhone prep.
- **Checks:** `flutter analyze` 0 issues · `flutter test` **565/565 green** · screenshot test: 28 screens × 3 phone sizes × normal/large text × light/dark, **no overflows** · 56 golden images saved as the visual baseline.
- **Nothing committed, pushed or deleted.** That's your call (commands below).
- **Not yet tested on a real phone or with real Supabase accounts.** Please test on your Samsung first.

## Why I stopped
Every task I was given is done and verified by tests. What's left needs **you**: device testing, commits, and accounts I can't create (Apple), plus a few decisions. The remaining "Later" ideas (recurring, multi-currency, push reminders, receipt scan) are big features you didn't ask for tonight.

## What we built and why

| Area | What | Why |
|---|---|---|
| Screenshot test | `test/screenshots_test.dart`: every screen, 360/390/412 wide, text 1.0/1.3, light/dark. Fails on any overflow. Golden images for 390×844 light/dark | Catch broken layouts automatically instead of by eye |
| Money in paise (Phase 4) | All money stored as whole paise (integers), schema v3 migration, exact rounding rule (leftover paise go to largest remainders) | Floats lose paise; integers never do |
| Soft delete + timestamps | Every table has createdAt/updatedAt/deletedAt; delete only hides rows | Needed for sync; no accidental data loss |
| Controllers (Phase 5) | `AddExpenseController`, `SettleUpController`; screens are UI only | Logic testable, screens smaller (add expense 643 → 469 lines) |
| Missing screens (Phase 6) | Group settings (edit, add/remove member, delete only when settled), Balances page, Payment history + edit/delete, Delete friend (blocked while any debt), Theme + Currency pickers, Activity date headers, Friend balance per group, Global search | From the v2 mockups |
| Shared helpers (Phase 2) | Indian number format ₹1,23,456.50, shared Error/Empty/Loading views, shared widgets split into 5 files, Add-expense pill button, sheets with handle + ✕, styled switches/radios | One look everywhere, less duplicate code |
| Phone fixes (Phase 3) | No raw errors shown, names never break layout, ≥48dp buttons, tooltips, keyboard-safe forms, deleted group closes with a message, Share button removed | Works on small phones and large text |
| Polish (Phase 7) | Big amount on detail screens, spacing instead of boxes; checked every screen vs mockup | Matches the design |
| Money review fixes | Negative amounts rejected, percentage edit re-saves, friend delete blocked by any open debt, safer group create, paid-sum check, input limits | From a code review of all money code |
| **DB backups** | Before each upgrade (v3, v4, v5) the app copies the DB file to `*.pre_vN.bak` | Your real data is safe if anything goes wrong |
| Export | CSV + PDF for a group or all groups, via share sheet (Group settings, Account) | You asked |
| Comments + edit history | Comments on each expense; automatic "Amount ₹500 → ₹600" history (schema v4) | You asked |
| QR / link join | Signed in: QR joins the real shared group. Offline: QR creates a copy of the group | You asked |
| Supabase login + sync | Email 6-digit code login, offline-first sync (newest change wins), pull-to-refresh, Account → Sync section, sign-out pushes changes first (schema v5) | You asked; app still works fully offline without keys |
| iPhone | Info.plist name + permissions, `codemagic.yaml`, guide `docs/engineering/IOS_RELEASE.md` | Friends with iPhones |
| Faster checks | Golden tests + "run only affected tests" rule in `CLAUDE.md` | Your idea: compare with a perfect baseline instead of re-checking everything |

## Decisions I made overnight (please review, in DECISIONS.md)
Currency picker = symbol only (no conversion) · settings saved with shared_preferences · percentage split must total exactly 100 · group Share button removed · QR join = local copy when offline · contact merge owner-only (v1) · any member can delete a group only when settled · sign-out tries to sync first and warns if not.

## What you need to do

### 1. Security (today)
- **Roll the Supabase secret key** (Settings → API Keys → new secret key, delete old). App never uses it.
- **Delete the AWS key** you pasted (IAM → Users → Security credentials). Others can wait your 2 days.

### 2. Test on your Samsung
```powershell
cd C:\Users\smitv\OneDrive\Desktop\Projects\splitmate\splitmate_flutter
flutter run --dart-define-from-file=supabase.env.json
```
Without `--dart-define-from-file=...` the app runs offline only.
Try: add expense (each split type), settle up, edit/delete payment, group settings, export, comments, QR, theme/currency, login with your email, then a second account on another phone to test sync.
Your existing data gets upgraded to v5 on first open; backups are kept as `*.pre_v3.bak` / `*.pre_v4.bak` / `*.pre_v5.bak` next to the DB.

### 3. Supabase
Already done by you: `schema.sql` run ✅, email template ✅, Gmail SMTP ✅. **No re-run needed** (schema.sql unchanged).

### 4. Commit (when testing looks good)
First decide on `docs/engineering/zz_capture_harness.dart.txt` (old temporary harness, now replaced). To leave it out:
```powershell
git restore --staged docs/engineering/zz_capture_harness.dart.txt
```
Then:
```powershell
cd C:\Users\smitv\OneDrive\Desktop\Projects\splitmate
git add -A
git status
git commit -m "feat: paise money, soft delete, controllers, missing screens, phone fixes, export, comments, QR join, Supabase sync" -m "Schema v5 with pre-migration backups. 565 tests, golden screenshot tests, no overflows."
```
(`supabase.env.json`, `test/screenshots_out/`, `test/failures/` are gitignored and won't be committed.)

### 5. Decide (no rush)
- Apple Developer account ($99/yr) for iPhone testers → follow `docs/engineering/IOS_RELEASE.md`.
- Old palette images in `docs/design/brand/palettes/`: keep or delete?
- `splitmate_flutter/test/screenshots_out/` (old PNGs, gitignored): can be deleted.

## Known leftovers (small)
- `create_group_screen.dart` still imports the DB type (needs a provider change).
- Group totals and adjust-split share totals are still summed in the screen (should move to the money engine).
- Edit-history text stores "₹" even if you switch currency.
- Mockup differences kept on purpose: amounts without decimals; group detail layout differs slightly.
- Sync is untested against the real server with 2 accounts. Test that before inviting friends.

## Numbers
~30 agents, 3 phases of features + 3 of polish + 4 extras. Tests: 57 → 565. Screens: 14 → 28.
