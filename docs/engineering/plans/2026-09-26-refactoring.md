# SplitMate Refactoring Plan (26/09/2026)

## 1. Context

You asked two things: are we using proven libraries instead of rebuilding them, and do screens reuse shared UI and logic instead of each one building its own copy?

My first answer came from reading the code only. **This version is checked online** against pub.dev, the Flutter docs, and Flutter GitHub issues on 2026-09-26. Sources are listed at the end.

Environment: Flutter **3.44.8** (installed locally). The current stable release is Flutter **3.47**, released 2026-08-12.

---

## 2. Where the code is right now (not committed)

| Item | Status |
|---|---|
| docs/product/REMARKS.md fixes (settle-up split across groups, Add Expense group chip, flat Friends page) | Done. Waiting for you to test on your phone. |
| Shared layer: `lib/ui/format.dart` (`money`, `balanceLabel`, `balanceSentence`, `balanceColor`, `AmountInputFormatter`), `AmountField`, `UserAvatar.person`, `showContactNameDialog`, single `normalizePhone`, chip + list-tile theme, repository no longer builds UI strings | Done |
| Amount-field bug (typing a 3rd decimal wipes the whole field in Settle Up / Add Money) | Fixed. The bad regex copies are gone and `format_test.dart` covers it. |
| Moving each screen onto the shared layer | **About half done.** The agent was stopped when you asked for plan-only. The code compiles, `flutter analyze` is clean, and **all 63 tests pass**. |

What is still left to move, per file (counts of each pattern in the file):

| File | `'₹${formatCurrency}'` | `styleFrom` | `BoxDecoration` cards |
|---|---|---|---|
| group_detail_screen.dart | 5 | 1 | 5 |
| expense_detail_screen.dart | 2 | 2 | 5 |
| create_group_screen.dart | 0 | 2 | 3 |
| group_widgets.dart | 4 | 0 | 0 |
| paid_by_screen.dart | 2 | 0 | 0 |
| non_group_screen.dart | 1 | 0 | 1 |
| account / groups / friend_detail / settle_up / add_* | 0 | 1–3 each (most are legit exceptions) | 0–1 |

---

## 3. What the online check found

### 3.1 Libraries we already use

| Package | Ours | Latest | Finding | Action |
|---|---|---|---|---|
| go_router | 17.5.0 | **18.0.1** | Official Flutter package, now "feature-complete" (bug fixes only). Flutter's architecture guide recommends it for "90% of apps". v18 only moves to the new `material_ui` package and needs Flutter 3.44+. No routing API changes. | Keep. Upgrade in Phase 3. |
| drift / drift_dev | 2.31.0 | **2.35.0** | Fine. | Upgrade in Phase 3. |
| drift_flutter | 0.2.8 | **0.3.1** | 0.3 moves to `sqlite3` 3.x. `driftDatabase()` now returns `DatabaseConnection`. | Upgrade in Phase 3. |
| sqlite3_flutter_libs (comes in through drift_flutter) | 0.5.42 | **0.6.0+eol** | **End-of-life.** sqlite3 3.x ships its own Flutter build hooks, so this package does nothing any more. | It drops out once drift_flutter is 0.3. |
| flutter_riverpod | 3.x | 3.x | Riverpod 3 recommends `Notifier`/`AsyncNotifier` as view models and `ProviderContainer.test()` for tests. Code generation is optional. | Keep. Use `Notifier` in Phase 4. |
| flutter_contacts | 2.5.0 | 2.5.0 | Current, verified publisher, actively maintained. | Keep. |
| intl, rxdart, uuid, share_plus | current | – | Fine. | Keep. |

### 3.2 Flutter platform change we must plan for
- **Material and Cupertino are moving out of the Flutter SDK** into the `material_ui` / `cupertino_ui` packages. Version 1.0 shipped with Flutter 3.47. The old `package:flutter/material.dart` import still works, but it is frozen and **will be deprecated in the next stable release (around November 2026)**.
- The migration is automatic: `dart fix --apply --code=migrate_design_widgets`.
- Newer packages already require this: go_router 18, flex_color_scheme 9, forui (Flutter 3.47+). **Staying on 3.44 blocks every upgrade.**

### 3.3 Libraries I considered adding

| Candidate | Online facts | Decision |
|---|---|---|
| **forui** (shadcn-style kit) | v0.27.2 (not 1.0 yet), 439 likes, needs Flutter 3.47 | **No.** Pre-1.0 means breaking changes. It would mean rewriting every screen, and its look is shadcn, not Splitwise. |
| **shadcn_ui** | v0.57.1 (not 1.0), 961 likes, pulls in 12+ other packages | **No.** Same reasons, and heavier. |
| **currency_text_input_formatter** | v2.3.2, 293 likes, unverified uploader | **No.** It formats as you type ("₹1,234.00"), which we don't need. Our need (max 2 decimals) is a 5-line formatter that is now tested. |
| **flex_color_scheme** | v9.0.0, 3.2k likes, verified publisher (rydmike), themes every Material component from one config, needs Flutter 3.47 | **Maybe later (Phase 5).** Our hand-written `theme.dart` covers the components we use. Revisit if the theme keeps growing. |
| **freezed** | v4.0.2, 4.5k likes, Flutter Favorite, needs `build_runner` (we already have it for drift) | **Later, optional (Phase 5).** Flutter's guide "recommends" it with a build-time cost warning. Our models are already immutable (all fields final), so freezed would only add `copyWith` and `==`. |

### 3.4 Our reuse bug, confirmed upstream
- Flutter issue **#68864**: `FilteringTextInputFormatter.allow` with a `^…$` regex clears the field. The Flutter team's own answer is that `^`/`$` should not be used with that formatter.
- We hit exactly this in 2 of our 3 copied amount fields. That is concrete proof that copy-paste per screen causes bugs, and that one shared, tested piece is the fix.

### 3.5 Flutter's official architecture guide vs this code

| Guide says | Strength | Us |
|---|---|---|
| Separate data and UI layers | Strongly recommend | ✅ drift → repository → providers → screens |
| Repository pattern | Strongly recommend | ✅ `SplitmateRepository` |
| **No logic in widgets** (use view models) | Strongly recommend | ❌ `add_expense_screen.dart` (~670 lines) holds split/payer/validation state and logic. `settle_up_screen.dart` decides which repository call to make. |
| Immutable data models | Strongly recommend | ✅ final fields, const constructors |
| Dependency injection | Strongly recommend | ✅ Riverpod providers |
| Abstract repository classes | Strongly recommend | ➖ Skip. There is one implementation, and tests already use in-memory drift. Add an interface only if a second backend (sync or cloud) appears. |
| Test layers separately and together | Strongly recommend | ✅ engine, repository and widget tests (63) |

---

## 4. Decisions (2026-09-26, after the external review)

> Collected in [DECISIONS.md](../DECISIONS.md) as R1-R5.

| # | Decision | Why |
|---|---|---|
| D1 | **Indian number grouping for now**: ₹1,23,456.50. `money()` / `formatCurrency()` in `lib/ui/format.dart` switch from `en_US` to `NumberFormat('#,##,##0.00', 'en_IN')` (whole numbers `'#,##,##0'`). One place, so switching back later is one line. | Users are in India. Explicit locale, not the device default. |
| D2 | Money moves to **integer paise** (own phase, schema v3). | All money columns are `RealColumn` (floating point). It's controlled today (equal split puts the leftover paisa on the last person, results rounded to 2 decimals), but the "close enough to zero" tolerance is repeated **23 times** across `domain/` + `data/` and not always the same (0.01 vs 0.001). |
| D3 | Migrate screens **2–3 per commit**, each checked on the phone. `group_detail` and `expense_detail` get a commit each. | Tests check logic, not looks. An agent can pass all tests and still shift padding or colors. |
| D4 | No UI kit. Design identity comes later from a spec applied to `theme.dart` + shared widgets. | See section 3.3. The refactor must not change the look; the design pass does. |
| D5 | A new font = a bundled asset (like Lato today), not `google_fonts`. | No runtime font download, no new dependency. |

## 5. Plan

Each phase is its own commit (or a few commits). Run `flutter analyze` and `flutter test` after every commit.

### Phase 0: Lock in current work (you, then me)
- Phone test:
  - settle up from a friend with a group-only debt → friend, group and Non-group all show settled;
  - Add Expense from a group → one group-name chip;
  - flat Friends page;
  - typing `12.345` in Settle Up / Add Money must **not** clear the field (the amount bug is already fixed, test `format_test.dart`).
- Commit 1: the Remarks round (settle-up split, Add Expense, Friends).
- Commit 2: the shared layer (`format.dart`, `AmountField`, one `normalizePhone`, theme chips/list tiles, repository without UI strings) plus the half-done screen migration.

### Phase 1: Finish moving screens onto shared helpers (Sonnet agent, 2–3 screens per commit)
- Commit A: D1 Indian grouping in `format.dart` + a test (`money(123456.5) == '₹1,23,456.50'`).
- Commit B: `paid_by`, `non_group`, `create_group`.
- Commit C: `group_detail` (5 ₹, 5 cards).
- Commit D: `expense_detail` (2 ₹, 5 cards).
- Commit E: `group_widgets` + leftover `styleFrom`.

Rules (same for every commit): `'₹${formatCurrency(x)}'` → `money(x)`. Balance wording and colors → `balanceLabel` / `balanceSentence` / `balanceColor`. `UserAvatar.person(p)`. Delete `styleFrom` / `TextStyle(color: textPrimary)` that only repeat the theme. Bordered card rows → flat rows + `Divider(height: 1)`. Manual id loops → `.where(...).firstOrNull`. Keep all widget `Key`s. No behavior change. **You check each commit on the phone before the next.**

### Phase 2: Duplication guard (me, tiny)
`test/no_duplication_test.dart`: fails if `lib/ui/screens` contains `'₹${formatCurrency'` or `FilteringTextInputFormatter.allow(RegExp(r'^`.

### Phase 3: Platform upgrade (me, risky, own commit)
1. Flutter 3.47.
2. `dart fix --apply --code=migrate_design_widgets` and add `material_ui`.
3. go_router ^18, drift/drift_dev ^2.35, drift_flutter ^0.3 (sqlite3 3.x, which drops the end-of-life `sqlite3_flutter_libs`).
4. Regenerate with build_runner.
5. **Install over the existing app, do not uninstall, and confirm your data is still there.**

### Phase 4: Money as integer paise (me, D2)
- Schema v3 migration: multiply every money column by 100 and change it to `IntColumn`. `percentage` / `splitInput` (shares) stay real.
- Balance engine and repository work in `int` paise. One shared tolerance constant replaces the 23 scattered ones; with integers "settled" means exactly `0`.
- UI: `AmountField` parses to paise and `money()` takes paise. Only these shared pieces change, which is why Phase 1 comes first.
- Tests: migration test (v2 database → v3 values ×100), plus the existing engine tests adapted.
- Phone check: existing balances show the same numbers after the upgrade.

### Phase 5: Move logic out of screens (me + agent)
Per the Flutter architecture guide ("no logic in widgets") and Riverpod 3 `Notifier`:
- `AddExpenseController` holds participants, group, payer(s), split type and inputs, shares, validation and `save()`.
- `SettleUpController` chooses between a single group settlement and `settleUpWithFriend`.
- Unit tests with `ProviderContainer.test()` + in-memory drift. Screens become layout only.

### Phase 6: Design pass (your spec → mainly `theme.dart` + shared widgets)
You decide these five; the agent implements them:
1. **One brand color** used only for buttons, the active tab and the FAB. Everything else is neutral grays.
2. **Font** (bundled asset).
3. **Amount as the hero**: balances large and bold, names secondary.
4. **Hierarchy through spacing and type size, not boxes.**
5. **Avatar style** (for example, initials on a soft tinted background) via `UserAvatar.person`.

### Optional, only when needed
flex_color_scheme 9 (after Phase 3), freezed 4 (for example, for the Phase 5 state classes).

## 6. Order and effort

| Phase | Who | Size | Risk |
|---|---|---|---|
| 0 | you + me | phone test, 2 commits | low |
| 1 | Sonnet agent | 5 small commits | low (looks, so phone check) |
| 2 | me | tiny | none |
| 3 | me | pubspec + dart fix + regenerate | **medium** (build, data) |
| 4 | me | database migration + engine | **medium-high** (money, data) |
| 5 | me + agent | 2 controllers + tests | medium |
| 6 | agent, from your spec | theme + shared widgets | low |

## 7. Verification (every commit)
- `flutter analyze` clean and `flutter test` green.
- Phase 1: the grep counts reach 0.
- Phases 3 and 4: existing data and balances are unchanged on the phone.
- Phase 5: add/edit expense and settle up behave exactly as before.

---

## Sources
- [go_router on pub.dev](https://pub.dev/packages/go_router) · [go_router changelog](https://pub.dev/packages/go_router/changelog)
- [drift_flutter changelog](https://pub.dev/packages/drift_flutter/changelog) · [sqlite3_flutter_libs (EOL)](https://pub.dev/packages/sqlite3_flutter_libs)
- [Material & Cupertino decoupling (Flutter blog)](https://flutter.dev/blog/decoupling-material-cupertino) · [Migration guide](https://docs.flutter.dev/release/breaking-changes/material-ui-and-cupertino-ui) · [material_ui](https://pub.dev/packages/material_ui)
- [Flutter architecture recommendations](https://docs.flutter.dev/app-architecture/recommendations)
- [Riverpod 3 what's new](https://riverpod.dev/docs/whats_new)
- [forui](https://pub.dev/packages/forui) · [shadcn_ui](https://pub.dev/packages/shadcn_ui) · [Flutter UI library roundup](https://www.f22labs.com/blogs/top-8-flutter-ui-libraries-for-2025-you-must-explore/)
- [currency_text_input_formatter](https://pub.dev/packages/currency_text_input_formatter)
- [flex_color_scheme](https://pub.dev/packages/flex_color_scheme) · [freezed](https://pub.dev/packages/freezed)
- [flutter_contacts](https://pub.dev/packages/flutter_contacts)
- [Flutter issue #68864: FilteringTextInputFormatter.allow with anchored regex](https://github.com/flutter/flutter/issues/68864) · [FilteringTextInputFormatter API](https://api.flutter.dev/flutter/services/FilteringTextInputFormatter-class.html)
