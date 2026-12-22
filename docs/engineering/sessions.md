# SplitMate Sessions

## Session 4: 2026-12-22 (Claude Code, coordinator + parallel agents)

### What was done

- **Committed the earlier work:** paise money, new screens, login and sync, export, comments, golden tests (`1e9adb2`), plus docs (`7fa9b70`).
- **Sync fix (A27):** two phones editing one expense offline now keep only the newest split (`6341c0f`).
- **Screenshot tests:** date frozen so goldens stop failing daily (`1079240`).
- **Reset to sample data:** debug builds only (`675d586`).
- **Save checks:** zero amounts, wrong share totals and blank names are rejected (`e7cbcb4`).
- **Android release setup:** app name "SplitMate", signing from `android/key.properties` ([ANDROID_RELEASE.md](ANDROID_RELEASE.md)). No keystore created yet. Gradle 9.3.1, Android Gradle Plugin 9.1.1 and Kotlin 2.4.10, the minimums for Flutter 3.50.4.
- **Docs:** FEATURES, DECISIONS (A28-A31), TASKS and README brought in line with the code.
- **Group totals:** moved to the balance engine; they no longer change when searching or filtering (`65a187b`).
- **First launch:** release builds start empty, debug builds keep the sample data, A31 (`9af40ec`).
- **Material package:** imports moved to `material_ui`; `flutter analyze` back to 0 issues on Flutter 3.50.4 (`1be1cd1`).
- **Pushed to GitHub** (private repo `SmitNVaghasiya/SplitMate`).
- **Checks on the final code:** all non-screenshot tests and all 56 golden comparisons pass. The release APK builds (84.2 MB, debug-signed). The overflow checks at the other sizes and text scale 1.3 were not rerun after the `material_ui` change.

### Status at end of session

- Project paused. Remaining work is in Milo, project SplitMate. Nothing device-tested.
- **Next steps:** create the release signing key (SP-882), Samsung test (SP-42), two-account sync test (SP-44).

---

## Session 3: 2026-10-25 (Claude Code, coordinator + parallel agents)

### What was done this session

- **Phase 4 data layer (mobile-fix plan):** schema v3. Money columns are integer paise (`IntColumn`). `createdAt`/`updatedAt`/`deletedAt` on all 6 tables via a `SyncColumns` mixin. Soft delete everywhere; reads filter `deletedAt IS NULL`. New repo methods: `deleteGroup` (cascades soft delete), `deleteSettlement`, `removeMemberFromGroup`, `deletePerson`. `clearDatabase` stays hard.
- **Migration v2→v3:** lossless, drift `alterTable` in one transaction, paise = `CAST(ROUND(x * 100) AS INTEGER)`. Snapshots in `splitmate_flutter/drift_schemas/`.
- **Rounding rule:** floor each share, leftover paise one each to the largest fractional remainders (ties to the earlier participant). Epsilons removed, percentages in basis points. Multi-payer: creditor total may differ by 1 paisa in odd cases (documented).
- **Tests:** `schema_v3_test` (12), `money_format_test`, `balance_engine_test` now in paise.
- **Screenshot test:** `test/screenshots_test.dart` (3 sizes, text 1.0/1.3, light/dark, fails on overflow). Final run still pending.
- **Phase 2 (shared helpers):** Indian number format (₹1,23,456.50); `runAction` shows no raw errors; shared `ErrorView` / `EmptyView` / `LoadingView` (`state_views.dart`); `shared_widgets.dart` split into `user_avatar`, `list_rows`, `app_chrome`, `dialogs`, `amount_field` (barrel re-export); `AddExpenseFab` + `fabClearance`; `showSplitSheet` with handle and ✕; currency change rebuilds the app. Not done: styled switches/radios.
- **Phase 3 (screen fixes):** all screens: no raw errors, ₹ replaced by `money()`, `Expanded` + ellipsis, tap targets ≥48dp, tooltips, keyboard-safe forms, adjust-split rows full width, Add Expense uses `SplitMateTopBar`, deleted group pops with a SnackBar, group Share button removed (A15), `add_money` no longer imports drift, Account dead buttons removed. Not verified: 1.3× text at 360 wide (screenshot run pending).
- **Phase 4 (paise):** all screens and widgets on integer paise (A8). Epsilons removed.
- **Phase 5 (controllers):** `AddExpenseController` and `SettleUpController` in `lib/providers/`. `add_expense_screen.dart` 643 → 469 lines, UI only. 13 controller tests.
- **Phase 6 (missing screens), all 8:** group settings (edit, add member, balance-gated delete and remove member); Balances page (pairwise debts, "You get back / You owe in total" row); settlement history with edit and delete payment; delete friend (blocked while balance not zero); theme picker (light / dark / system) and currency picker (symbol only); shared_preferences for both; activity date headers, tap a payment to edit; friend per-group breakdown; global search (icon on Activity). Entry links wired from group detail.
- **iOS:** `Info.plist` display name SplitMate; `codemagic.yaml`; `docs/engineering/IOS_RELEASE.md` (Codemagic + TestFlight, Apple Developer $99/yr).
- **Audit:** `docs/engineering/plans/2026-10-25-gap-audit.md`.
- **Overnight decisions (decided by coordinator, user to review):** A11 currency symbol only, A12 shared_preferences, A13 percentages total exactly 100, A14 adjustment input in rupees, A15 Share button removed, A16 settle rounding = A8. See [DECISIONS.md](DECISIONS.md).

### Test counts

- Final run (2026-10-25): `flutter analyze` 0 issues, `flutter test` 565/565 green. Screenshot test: 28 screens × 3 sizes × text 1.0/1.3 × light/dark, no overflows.
- Test files: 22 in `splitmate_flutter/test/` (plus 3 generated schema snapshots) (incl. `schema_v2_test`, `schema_v3_test`, `phase6_repository_test`, the controller and Phase 6 screen tests). Earlier grep (97 declarations) predates the Phase 5-6 tests.

### Status at end of session

- Nothing committed. An agent staged some files with `git add`; review with `git status` before committing.
- **Next steps:**
  1. Final `flutter analyze` (0 issues) and `flutter test` (green). Record the counts here.
  2. `flutter-verifier` screenshots, light + dark, text 1.0 and 1.3 at 360 wide. Tick the 1.3× item in Phase 3.
  3. Review fixes from `docs/engineering/plans/2026-10-25-gap-audit.md`.
  4. Phase 7 polish, and styled switches/radios (Phase 2).
  5. User: test on the Samsung, review overnight decisions, decide the Apple Developer account, the palette images and `zz_capture_harness.dart.txt`, then commit.

## Session 2: 2026-09-26 (Claude Code, coordinator + parallel Sonnet agents)

### Context for the next chat

- **Goal:** `docs/engineering/plans/2026-09-26-groups-redesign-and-add-expense.md` — Groups page redesign, context-aware Add Expense (Splitwise layout), guests on group expenses, phone contacts moved into V1.
- Built in phases A-F, each by parallel Sonnet agents with fixed file ownership (see the plan's "File ownership" tables), coordinated by an Opus/coordinator session.

### What was done this session

- **Phase A — Groups page redesign:** compact owed/owe summary row, filter bottom sheet (All / Outstanding / you owe / owe you), settlements bug fix in `groupsWithBalancesStream`, generated per-group thumbnails (`GroupThumbnail`, seeded by group id), up-to-3 unsettled-member lines per group row, settled groups grayed and hidden after 7 days, Non-group row.
- **Phase B — Non-group page:** `/non-group` route and screen listing people with one-off (no-group) balances.
- **Phase C — Add expense FAB everywhere:** shared `AddExpenseFab` widget on Groups, Friends, Activity, Non-group, Group Detail, Friend Detail (not Account, not form screens); preselection wired for group/friend.
- **Phases D/E/F merged — Splitwise-style Add Expense:** rewrote `add_expense_screen.dart` to match the Splitwise layout (own colors/wording, Material icons only); new `with_you_and_picker.dart` ("With you and:" chips + groups/friends/contacts suggestions + guests), `paid_by_screen.dart` (choose payer / enter paid amounts for multiple payers), `adjust_split_screen.dart` (5 tabs: Equally, Unequally, By percentages, By shares, By adjustment). Schema bumped to v2 (`People.phone`, `ExpenseParticipants.paidAmount`, `ExpenseParticipants.splitInput`). `computeShares` and `computePairwiseDebts` extended for SHARES/ADJUSTMENT and multi-payer math. `flutter_contacts` added (Android `READ_CONTACTS`, iOS `NSContactsUsageDescription`); guests section + "Add to group" in Group Detail; "Pick from contacts" in the Friends add-person dialog; "Rename" added to Friend Detail. Fixed the date-picker bug (editing an expense now keeps its original date) and added a double-tap save guard.
- **Coordinator pass:** full `flutter analyze` + `flutter test` across all agents' work — 0 issues, 57/57 tests passing, no overlap conflicts needing fixes.
- **Docs pass:** `FEATURES.md`, `ARCHITECTURE.md`, new `FUTURE_IDEAS.md` updated to match the code (this session).

### Status at end of session

- `flutter analyze`: 0 issues. `flutter test`: 57/57 passing.
- **Not yet done:** nothing has been checked by running the app on a device; nothing from this session has been committed.
- **Next steps:**
  1. The user runs `flutter run` on a phone and walks the add-expense flows from every screen, a multi-payer expense, all 5 split tabs, contacts allow/deny, and guest → Add to group.
  2. Fix anything found.
  3. Commit.

---

## Session 1: 2026-09-26, 01:30–03:25 (Claude Code, Opus 5.5 + 4 Sonnet agents)

### Context for the next chat

- **Goal:** migrate the SplitMate Android app from Kotlin/Jetpack Compose (`app/`) to Flutter (`splitmate_flutter/`). The Kotlin app has been deleted (see Session 1 cleanup below); it was never in git.
- **Specs:**
  - `SplitMate_Master_Project_Plan.md` (now [docs/product/MASTER_PLAN.md](../product/MASTER_PLAN.md)) is the product and design spec.
  - `.agents/FLUTTER_MIGRATION_PLAN.md` is the step plan and progress checklist. It's gitignored, so it isn't in the repo.
- **Stack:** Flutter 3.44.8 / Dart 3.12.2, drift (SQLite), flutter_riverpod 3 (hand-written providers, no codegen), go_router 17, share_plus. Local-only, no Firebase.
- **Git:** one repo at the root `splitmate/`. Branch `main`, local only, no GitHub remote yet.
  - Commit `d22d93f` "Data layer: models, balance engine, drift DB, repository, providers" is the baseline.
  - Today's work is staged but NOT committed yet. It gets committed after the user tests on their phone.
- **Machine notes:**
  - The project lives under `C:\Users\smitv\OneDrive\...`, but OneDrive is uninstalled. It's just a folder name and nothing syncs.
  - A Gradle build once failed with `Cannot access a file in the destination directory`. The cause was leftover Gradle/Java background processes, not OneDrive. Fix: `cd android; .\gradlew --stop`, kill the `java` processes, `flutter clean`, `flutter run`.
  - Test phone: Samsung SM G781B.

### Decisions made by the user

> Collected in [DECISIONS.md](DECISIONS.md) as S1-S5.

1. **Port the screens 1:1 from Kotlin** (same layout, sections and wording). Only the look changes. Don't redesign any screen yet.
2. **Look:** the Splitwise dark palette, sampled from the screenshots in `docs/reference/`:
   - canvas `#212224`
   - owed text `#ACE4D4`
   - brand `#1CC09C`
   - FAB `#18A582`
   - owe text `#F89064`
   - settle button `#D44408`
3. **Font and sizes:** Lato font (bundled), Splitwise-like sizes.
   - The master plan was updated (sections 4, 36, 37) to adopt Splitwise colors, typography and sizing.
   - Wording stays SplitMate's own, which is short and simple ("you are owed", "you owe", "owes you").
4. **After the user reviews all the ported pages,** they'll say which components to keep or remove. Then the new master-plan screens get built: Invite, Search, Balances, Settlement history.
5. **Work in parallel** as much as possible.

### What was done this session

**Git and repo setup**
- Removed a stray inner `.git` inside `splitmate_flutter/` (backed up in the temp folder).
- The root repo tracks only the Flutter app, `README.md`, `.gitignore` and the master plan.
- Kotlin cleanup: deleted the Kotlin project and its leftovers (`settings.gradle.kts`, `.aistudio/`, `metadata.json`, `.env.example`, `temp.md`). Moved `image.png` into `docs/reference/`. Trimmed `.gitignore` to the non-Kotlin entries.
- Rewrote the root `README.md` with the V1 feature list from the master plan.

**Dependencies**
- Removed `riverpod_annotation`, `riverpod_generator`, `custom_lint` and `riverpod_lint` (unused; codegen isn't used). Removed the `custom_lint` analyzer plugin.
- Ran `flutter pub upgrade`, added `share_plus`, and bundled Lato (`assets/fonts/`, OFL license included).

**Engine** (`lib/domain/balance_engine.dart`)
- Added `BalanceEngine.computeShares(splitType, totalAmount, participantIds, exactAmounts, percentages)`. It moves the split math out of the Add Expense screen.
- **Bug fix:** in PERCENTAGE mode the Kotlin app lost a cent to rounding (10.00 at 33.33/33.33/33.34% gave 9.99). Now the last participant absorbs the remainder when the percentages sum to 100.
- Added tests for `validateExactSplit`, `validatePercentageSplit` and `computeShares`. Engine + repository: 24 tests passing.

**Sample data**
- It never loaded on a fresh install. Added `SplitmateRepository.seedIfEmpty()`, which `main.dart` calls at startup.
- This isn't done in drift's `onCreate`, so tests can keep an empty in-memory DB.

**Foundation** (written by Opus)
- `lib/ui/theme/colors.dart` (AppColors) and `lib/ui/theme/theme.dart` (text theme with Material names, Splitwise sizes, Lato, component themes).
- `lib/ui/widgets/shared_widgets.dart`: port of `Components.kt`. Includes avatar, balance summary, group/friend/expense/settlement rows, top bar, bottom nav, add-person dialog, `runAction()` (snackbar + pop, replaces the ViewModel actions), and format/icon helpers.
- `lib/ui/router.dart`: go_router with a `StatefulShellRoute` for the 4 tabs. The detail screens are top-level routes, so the bottom nav is hidden on them. Back on a non-Groups tab goes to Groups. `Routes.*` helpers build the paths.
- `lib/main.dart`: seeds data, then runs `MaterialApp.router` with the theme.

**Screens** (ported in parallel by 4 Sonnet agents, reviewed by Opus): all 11 in `lib/ui/screens/`:
- Groups, Friends, Activity, Account
- Group Detail, Create Group
- Add/Edit Expense, Expense Detail
- Friend Detail, Settle Up, Add Money

**Review fixes**
- The Groups FAB now uses the theme's FAB color.
- The group invite now uses the native share sheet via share_plus (the agent had used clipboard copy).
- Verified that the Add Expense save/validation logic and the settlement payment direction match the Kotlin app.

### Known behaviour carried over from Kotlin (not fixed, faithful port)

- Editing an expense resets its date to "now" (Kotlin does the same).
- The Save buttons can be tapped twice quickly, which can create a duplicate expense or settlement. Master plan phase 5 covers "duplicate submissions".
- The "More options" section in Settle Up shows and hides without an animation.
- The Add Expense top bar title stays "Add Expense" in edit mode (same as Kotlin).

### Status at end of session

- `flutter analyze`: 0 issues.
- `flutter test` and `flutter build apk --debug` were running when this was written.
- **Next steps:**
  1. The user runs `flutter run` on the phone and checks every screen.
  2. Fix anything found.
  3. Commit.
  4. The user decides which components to keep or remove.
  5. Build the new master-plan screens (Invite, Search, Balances, Settlement history), plus empty, loading and error states.

---

> Note (2026-10-24): this file is history. Paths and palette above are from the time of writing. Since then docs moved under `docs/` (product, engineering, design, reference), the look changed to Emerald + Inter with light/dark/system themes (see [DECISIONS.md](DECISIONS.md) A1-A7), and `SplitMate_Master_Project_Plan.md` is now [../product/MASTER_PLAN.md](../product/MASTER_PLAN.md).

---

## Session 3, final pass: 2026-10-25 (same day, after the overnight run)

### What was done

- **Login + sync (V2):** Supabase email-OTP login (A24), offline-first sync (A25). Schema v5: `people.userId`, new 16-char invite codes. `sync_service` with per-row LWW, tombstones, retry, pull-to-refresh, Account "Sync" section, sign-out pushes pending first with a warning (A23). `supabase/schema.sql` already applied by the user; SMTP configured.
- **Comments + edit history:** schema v4 (`ExpenseComments`, `ExpenseHistory`), A26.
- **QR / link join:** offline local copy, plus server invite when signed in.
- **Export CSV / PDF.**
- **Review fixes:** negative amounts rejected; percentage edit round-trip; friend delete blocked by any open debt; `createGroup` in a transaction; `saveExpense` sum check; `parsePaise` limits; pre-migration `.bak` backups for v3, v4, v5.
- **Phase 7 item 1:** amount focus on detail screens. Styled switches and radios.
- **Visual review:** top-bar title clipping at 1.3 fixed; create-group chips use `Wrap`.

### Test counts

- `flutter analyze`: 0 issues. `flutter test`: 565/565 green.
- Screenshot test: 28 screens × 3 sizes × text 1.0/1.3 × light/dark, no overflows. Being switched to golden tests.

### Status at end of session

- Nothing committed. Waiting on the user: Samsung test, commit approval, roll the pasted Supabase and AWS keys, two-account sync test, Apple Developer account, palette images and `zz_capture_harness.dart.txt` keep/delete, `test/screenshots_out/` removable.
- **Next steps:**
  1. User device test on the Samsung, then commit.
  2. Two-account sync test on real Supabase.
  3. Later items: recurring, multi-currency, push reminders, receipt scan.
  4. Gap-audit leftovers: `create_group` drift import, `groups_screen` sums, `adjust_split` shares total helper, history summary stores ₹.
  5. Mockup diffs: decimals display, group detail "Who owes you / Simplified" layout.

---
