# SplitMate: fix + mobile-perfect UI plan

## Context
User builds Splitwise-style app for own friend group (not Play Store). Wants: docs organized, app corrected, UI perfect on phone (Emerald light/dark theme), tested on own Android (Samsung SM G781B, USB). Later: sync/auth, QR invite, comments, recurring, multi-currency, export, reminders.

### Current state (all docs + code read 2026-10-24)
- `splitmate_flutter/` = real app. Committed (6880421). Material, dark-only, Splitwise colors (`lib/ui/theme/colors.dart`), Lato. Docs (ARCHITECTURE.md) all point here.
- `splitmate_flutter_ShadCn/` = uncommitted copy. Only adds `tokens.dart` (light/dark sage), Inter, forui on Account screen only. No feature diff.
- **Design target = `Docs/SplitMate — full app UI v2.html`** (67 screens, 390×844, Inter, token-based, sage). Editable source: `design/screens/*.html`, `design/tokens.css`, rules in `design/SHARED_RULES.md` + `design/AGENT_BRIEF.md`. Layout stays, palette becomes Emerald.
- `Plans/26/09/2026/refactoring.md` Phase 1–6 not started. `groups-redesign-and-add-expense-plan.md` all done except device check.
- Money = float `RealColumn`; no updatedAt/deletedAt; hard deletes.
- **Docs mess:** `.gitignore` has `docs/` + `design/` → `Docs/` and `design/` NOT in git (Windows case-insensitive). README links broken. Palette/font/feature lists stale in master plan, ARCHITECTURE, README, sessions. Decisions split over 3 files.
- Flutter 3.47.7. 10 test files (57+ tests), no integration/golden tests. No device connected now.

### V1 gaps (in FEATURES.md todo + v2 mockups, not in app)
Group settings (edit/delete group gated by balance, add/remove member), Balances page, Settlement history (+ edit/delete settlement), friend delete (blocked while balance), working Theme + Currency pickers, empty/loading/error/success states, Activity date headers + settlement tap, friend per-group breakdown, global search.

## Model routing (save usage)
- Haiku 5.5: file moves, link fixes, listing.
- Sonnet 5.5 low/medium: doc rewrites, per-screen UI fixes, new simple screens.
- Sonnet 5.5 high: theme rebuild, paise migration, soft-delete schema, controllers.
- Me (Opus): plan, review every phase diff, final checks.

## Step 0 — Compare both apps (user decides base)
- Run both on Chrome at 390×844; `flutter test` both.
- Screenshot same screens (original dark vs ShadCn light+dark) + matching v2 mockup screen.
- Publish one comparison page. User picks. Default: original + port tokens/Inter, no forui, delete ShadCn after OK.

## Phase D — Organize docs (Haiku + Sonnet medium)
Target tree:
```
docs/
  README.md                index + links
  product/                 MASTER_PLAN.md, FEATURES.md, FUTURE_IDEAS.md
  engineering/             ARCHITECTURE.md, DECISIONS.md (merge D1–D31 + refactoring D1–D5), sessions.md
    plans/                 2026-09-26-groups-redesign.md, 2026-09-26-refactoring.md, 2026-10-24-mobile-fix.md (this plan)
  design/                  COLOR_THEME.md (Emerald), tokens.css, AGENT_BRIEF.md, SHARED_RULES.md
    brand/                 Logo/*, Logos_ideas.png, palettes (from Color_Pallates/)
    diagrams/              splitmate-app-flow.mmd + .png
    screens/ tools/        (from design/)
    archive/               reviews A–E, screens_original, v1 bundle
  reference/               Splitwise screenshots (from Images/)
```
- Fix `.gitignore`: drop `docs/` + `design/`; ignore only big HTML bundles (14 MB, 23 MB) + `reference/` screenshots.
- `git mv` for tracked files (Plans/, Logo/, diagrams/, Color_Pallates/) to keep history.
- Update stale content: palette → Emerald, font → Inter, theme → light/dark/system, splits → 5 types + multi-payer, contacts in V1, backend → Supabase (decided), money → paise (Phase 4). Fix README links. Update `design/tools/build.sh|shot.sh|pack.py` paths.
- `design/tokens.css` re-based on Emerald (one file, mirrors Flutter tokens).
- Commit: "docs: reorganize into docs/ tree".

## Phase 1 — Emerald theme (Sonnet high)
- `docs/design/COLOR_THEME.md` = user's Emerald table verbatim (all tokens light/dark, 8 avatar colors, 2 rules: brand-bright fills only; dark `on-brand` = dark green, never hardcoded white). Dark bg #14171A.
- New `lib/ui/theme/tokens.dart` `ThemeExtension`: bg, surface, surface2, nav, border, text, text2, text3, disabled, icon, brand, onBrand, brandBright, onBrandBright, brandSoft, pos, neg, negSoft, danger, dangerSolid, dangerSoft, scrim + 8 avatars. Pattern from `splitmate_flutter_ShadCn/lib/ui/theme/tokens.dart`.
- Spacing 4/8/12/16/20/24/32, radius (cards 16, buttons 22 pill, inputs 14, sheets 24, chips 18) per mockup; Inter 400/700/900 + tabular figures.
- Rebuild `theme.dart` from tokens (reuse ShadCn `_buildMaterialTheme`, `splitmate_flutter_ShadCn/lib/ui/theme/theme.dart:55-334`). Light+dark, `themeMode` from setting (default system).
- Every `AppColors.*` → token; delete `colors.dart`. Fix hardcoded `Colors.white/black54` (`group_widgets.dart:219`, `shared_widgets.dart:48`, `expense_detail_screen.dart:224`).

## Phase 2 — Shared helpers (finish refactoring.md Phase 1) (Sonnet medium)

**Status 2026-10-25 (final):** done in code, pending device test. Styled switches/radios done.

- `en_IN` grouping in `lib/ui/format.dart` (₹1,23,456.50).
- Migrate leftover `formatCurrency`/`BoxDecoration`/`styleFrom` dupes (group_detail, expense_detail, group_widgets, paid_by, non_group, create_group).
- Split `shared_widgets.dart` (582 lines) by widget.
- SHARED_RULES widgets: one extended "Add expense" FAB pill (56px), lists bottom padding 160, sheets with handle + ✕, switches/radios styled, `ErrorView`/`EmptyView`/skeleton loader.

## Phase 3 — Mobile correctness, screen by screen vs v2 mockup (Sonnet medium, parallel per screen group)

**Status 2026-10-25:** done in code, pending device test. 1.3 text scale at 360 wide checked by the screenshot test (no overflows); top-bar title and create-group chips fixed.

- Overflow: Expanded/ellipsis on names in Rows (`create_group_screen.dart:305`, `group_detail_screen.dart:165`); icon row → Wrap (`:241`).
- Keyboard: viewInsets on forms; adjust-split fields full-width rows (`adjust_split_screen.dart:282+`).
- No raw `$error` (9 places); deleted group → pop + message (`group_detail_screen.dart:33`).
- Tap targets ≥48dp; Semantics on icon buttons, FAB, avatars; money never color-only.
- Remove dead taps/stale "Room SQLite" text/`_SectionCard`; add_expense uses `SplitMateTopBar`.
- `--pos/--neg` only money direction; validation uses danger.
- textScale 1.3 no overflow.

## Phase 4 — Paise + sync-ready schema (Sonnet high, I review)

**Status 2026-10-25:** done in code (schema v3, paise, soft delete, migration test). Final test run: 565/565 green.

- Schema v3: amounts `IntColumn` paise; migration ×100 round; replace 23 tolerance constants with exact int compare.
- `createdAt`/`updatedAt`/`deletedAt` all tables, set by repository; delete = soft delete; queries filter `deletedAt IS NULL`.
- Migration test v2→v3 with seed data; engine tests int math.

## Phase 5 — Logic out of widgets (Sonnet high)

**Status 2026-10-25:** done in code. `AddExpenseController` and `SettleUpController` in `lib/providers/`; `add_expense_screen.dart` 643 → 469 lines; 13 controller tests.

- `AddExpenseController`, `SettleUpController` (Riverpod Notifier). `add_expense_screen.dart` 643 → UI only.

## Phase 6 — V1 gaps (Sonnet medium, one screen per agent, mockup as spec)

**Status 2026-10-25:** all 8 items done in code, pending device test. Overnight choices (currency symbol only, shared_preferences) are A11 and A12 in DECISIONS.md.

Group settings (edit/delete/add/remove member, balance-gated), Balances, Settlement history + edit/delete, friend delete, Theme + Currency pickers, Activity date headers + settlement tap, friend per-group breakdown, global search.

**Step 0 Done (2026-10-25)** (plans/2026-10-25-phase6-screens.md did not exist, so Step 0 was taken from this list). Routes in `lib/ui/router.dart`: `Routes.groupSettings/groupAddMember/groupBalances(groupId)`, `settlementHistory({groupId, friendId})`, `editSettlement(id)`, `search`, `accountTheme`, `accountCurrency`. "Coming soon" stubs: `group_settings_screen`, `group_add_member_screen`, `balances_screen`, `settlement_history_screen`, `edit_settlement_screen`, `account_theme_screen`, `account_currency_screen`, `search_screen`. Repository: `updateGroup`, `updateSettlement`, `settlementHistoryStream({groupId, friendId})`, `settlementStream(id)`, `isGroupSettled`, `deleteGroupIfSettled`, `removeMemberIfSettled`, `isFriendSettled`, `deleteFriendIfSettled`; providers `settlementHistoryProvider`, `settlementProvider`. Tests: `test/phase6_repository_test.dart`. No schema change. Skipped: theme/currency persistence (storage choice pending). Friend delete is a dialog (no route); search and the friend per-group breakdown (`FriendBalance.groupBreakdowns`) need no new repository code.

## Phase 7 — Polish

**Status 2026-10-25:** both items done in code. Amount as the main focus on detail screens; final mockup comparison and screenshots. Left: decimals display, group detail "Who owes you / Simplified" layout. Next: golden tests instead of the screenshot check.

## Later (own plans)
Built 2026-10-25: Supabase email-OTP login + sync (`2026-10-25-supabase-sync.md`), QR/deep-link invite, comments + edit history (schema v4), CSV/PDF export. Left: recurring → multi-currency → push reminders. Receipt scan = future. `material_ui` migration when Material deprecation lands.

## Verification (every phase)
1. `flutter analyze` 0 issues, `flutter test` green.
2. New `test/mobile_layout_test.dart`: pump each screen at 360×640 + 390×844 + 412×915, textScale 1.0 + 1.3, light + dark → fail on RenderFlex overflow.
3. Goldens: groups, group detail, add expense, settle up (light+dark).
4. Chrome 390×844 walk: create group → add expense (each split type, multi-payer) → settle up → simplify debts → delete expense; compare to v2 mockup screen.
5. User runs on Samsung via USB (`flutter run`) end of each phase. Gradle stuck fix: `cd android; .\gradlew --stop; flutter clean`.
6. One commit per phase (or per 2–3 screens), user approves before commit.
