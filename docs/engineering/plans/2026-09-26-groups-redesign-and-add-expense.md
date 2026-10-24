# Plan: Groups page redesign, context-aware Add Expense, guests, contacts

Created 2026-09-26. Every decision below was agreed with the user. Do not reopen them.
To continue in a new chat: "Read `docs/engineering/plans/2026-09-26-groups-redesign-and-add-expense.md` and continue from the first unchecked step."

## 0. Read first

- `ARCHITECTURE.md`: layers, rules, data model, commands. Follow its rules (screens never touch drift; all money math in `BalanceEngine`; writes via repository; `Routes.*` helpers only; colors from `AppColors`).
- `FEATURES.md`: feature status table. Update it at the end of each phase.
- Reference screenshot: `docs/reference/Screenshot_20260915_144339_Splitwise.jpg` (Splitwise Groups tab).
- Flutter app root: `splitmate_flutter/`.
- Before every commit: `flutter analyze` (0 issues) and `flutter test` (all pass). Then run the app and check the change by hand.
- Build one phase at a time. Commit after each phase (only if the user asks to commit).

## 1. Agreed decisions

> All decisions (this plan D1-D31 as G1-G31, plus later ones) are collected in [DECISIONS.md](../DECISIONS.md).

| # | Decision |
|---|---|
| D1 | Keep the "Groups" title in the top bar (plus the search and add-group icons). |
| D2 | Keep showing both "owed" and "owe" totals, but in a compact single row instead of the tall `BalanceSummaryCard`. Filter icon on the right of that row. |
| D3 | Group rows have no card background or border: generated square thumbnail on the left, text on the right (clean Splitwise look). |
| D4 | Each group row shows only the members you're NOT settled with. Max 3 lines, then "+N more". |
| D5 | Settled groups: shown like Splitwise, gray "settled up" text, no member lines. Groups settled with no activity for more than 7 days are hidden behind a "Show N settled-up groups" button at the bottom of the list. |
| D6 | "Non-group expenses" row always appears last in the Groups list. It's the default home for one-off lending/payments so users don't create tiny groups. |
| D7 | Tapping "Non-group expenses" opens a new Non-group page: list of people you have non-group balances with. Tapping a person opens their Friend detail. |
| D8 | An outlined "Start a new group" button sits below the list (opens Create Group). |
| D9 | "Add expense" extended FAB on the bottom right of Groups, Friends, Activity, Group detail, Friend detail. NOT on Account (and not on form screens). |
| D10 | Add Expense behaviour depends on where it opened. From Groups/Friends/Activity: no one pre-selected; the user chooses via a "With you and:" picker. From Group detail: that group auto-selected, only its members pre-added. From Friend detail: that friend auto-selected (non-group). |
| D11 | The picker can be skipped at first (fill amount/description first), but Save is blocked until at least one other person or a group is chosen. Message: "Choose who you're splitting with". |
| D12 | Guests are allowed: people added to one group expense without joining the group. The expense stays in the group; guests and their balances are visible to all members in Group detail. Splitwise does NOT allow this; we do on purpose (trip case: 2-3 extra people join for a couple of expenses). |
| D13 | Phone contacts move from V2 into V1 now. Package `flutter_contacts`. Picking a contact creates a friend with the contact's phone number. The display name is editable (contact "Rajkumar" can be saved as "Raj"); the phone number is the contact's own. Same phone number twice reuses the existing friend. |
| D14 | Contacts permission denied: hide contact suggestions; typing a name manually still works. |
| D15 | Group thumbnail: auto-generated from the group id (stable, same group always the same image). User photo upload is a future idea, not built now. |
| D16 | Filter options: All, Outstanding balances, Groups you owe, Groups that owe you. |
| D17 | Currency: ₹ only. No multi-currency. |
| D18 | "Split receipt" button: not built. Logged in `FUTURE_IDEAS.md`. |
| D19 | Schema v2 adds only `People.phone`. The money-to-paise migration is a separate later task (before V2), not part of this plan. |
| D20 | Future ideas go in a NEW root file `FUTURE_IDEAS.md` (user's choice). |

## 2. Existing code facts (checked 2026-09-26)

- `lib/ui/screens/groups_screen.dart`: current Groups tab. Uses `SplitMateTopBar`, `BalanceSummaryCard`, "Your Groups / N active" header, `GroupCardItem`. Only screen with a FAB (`Routes.addExpense()`).
- `lib/ui/router.dart`: `Routes.addExpense({groupId, friendId})` already exists; `/add-expense` passes `preselectedGroupId` / `preselectedFriendId` to `AddExpenseScreen`.
- `lib/ui/screens/add_expense_screen.dart`: `_selectedGroupId` is set from `preselectedGroupId`. `preselectedFriendId` is accepted but NOT used. In new-expense mode `_maybeInitialize` selects ALL people as participants (must change). Group chips in `_groupSelector`, payer in `_paidBySelector`, participants in `_splitSection`.
- `lib/data/repository/splitmate_repository.dart`:
  - **Bug:** `groupsWithBalancesStream` calls `computePairwiseDebts(... settlements: [] ...)`, so the Groups list ignores settlements and can disagree with Group detail. Fix in Phase A.
  - `getGroupDetailStream` builds `pairwiseDebts` from all participants of the group's expenses, so guests already produce debts. Only the UI needs to show them.
  - `addPerson(name)` returns the new id.
- `lib/domain/models.dart`: `Group` has `userNetBalance`, `userStatusText`, `members`. No per-member lines and no last-activity date yet.
- `lib/domain/balance_engine.dart`: `computePairwiseDebts`, `simplifyDebtsAlgorithm`, `computeOverallSummary`. Engine is participant-based, not member-based.
- DB: `schemaVersion => 1` in `lib/data/database/app_database.dart`. `Expenses.groupId == null` means non-group. `ExpenseParticipants` isn't restricted to group members, so guests need no schema change.
- `lib/ui/widgets/shared_widgets.dart`: `UserAvatar`, `BalanceSummaryCard`, `GroupCardItem`, `FriendRowItem`, `ExpenseRowItem`, `SettlementRowItem`, `SplitMateTopBar`, `SplitMateBottomNav`, `_AddPersonDialog`, `runAction`, `formatCurrency`, `formatDate`.
- Colors: `AppColors.brand` (green, owed), orange for "you owe": check `lib/ui/theme/colors.dart` for the exact names.

## 3. Build order

Recommended order: **A → B → C → D → E → F**, then docs. Reasons:
- A is self-contained (no schema change, no new package), the most visible, and fixes the settlements bug that D5 depends on.
- B is small and completes the Non-group row added in A.
- C is almost free (the route params already exist) and gives the entry points D needs.
- D (picker) comes before E (guests) because guests are added through the picker.
- F last: it's the only phase with a new package, platform permissions and a schema migration. D is built so contacts plug in later.

### Parallel run of A, B, C (2026-09-26)

A, B and C were built at the same time by 3 subagents in ONE working tree (worktrees weren't possible: the UI files were staged but not committed). The shared pieces were added first, so no agent waits on another:

| Shared piece (already in code) | Where |
|---|---|
| `NonGroupSummary` model (+ `.empty`) | `lib/domain/models.dart` |
| `nonGroupSummaryStream`, `nonGroupBalancesStream` (stubs, B implements) | end of `splitmate_repository.dart` |
| `nonGroupSummaryProvider`, `nonGroupBalancesProvider` | `lib/providers/providers.dart` |
| `Routes.nonGroup` + route | `lib/ui/router.dart` |
| `NonGroupScreen` stub (B replaces) | `lib/ui/screens/non_group_screen.dart` |
| `AddExpenseFab({groupId, friendId})` | `lib/ui/widgets/shared_widgets.dart` |

File ownership (an agent edits only its own files; the shared files use Edit only, never a full Write):

| Agent | Owns |
|---|---|
| A | `groups_screen.dart`, new `lib/ui/widgets/group_widgets.dart`, `colors.dart`, `Group` model + `groupsWithBalancesStream` in the repository, new `test/groups_list_test.dart` |
| B | `non_group_screen.dart`, the two non-group streams in the repository, new `test/non_group_test.dart` |
| C | `friends_screen.dart`, `activity_screen.dart`, `group_detail_screen.dart`, `friend_detail_screen.dart`, `add_expense_screen.dart`, `test/widget_test.dart` |

---

## Phase A: Groups page redesign

### A1. Repository/model data for the new rows
- [x] Fix `groupsWithBalancesStream` to include each group's settlements (add `_db.watchAllSettlements()` or equivalent to the combine, filter by `groupId`, map with `_toEngineSettlement`). Add a repository test: a group with an expense and a full settlement shows as settled in the list stream.
- [x] Add to `Group` model:
  - `List<PairwiseDebt> userDebts`: only debts where the current user is `fromPerson` or `toPerson`, sorted by amount desc (for D4 lines).
  - `int? lastActivityMillis`: max `dateMillis` over the group's expenses and settlements (for D5).
- [x] Add a stream for the Non-group summary row, e.g. `nonGroupSummaryStream` returning net balance plus user debts from expenses/settlements where `groupId == null` (same shape as a group: total + `userDebts`). Expose as a provider in `providers.dart`. (Implemented by Agent B in the shared repository file; rendered as-is on the Groups tab.)
- [x] Test: non-group summary nets a non-group expense and a non-group settlement correctly. (Agent B's responsibility/test file; Group-list-side tests added in `test/groups_list_test.dart`.)

### A2. Compact summary row + filter
- [x] Replace `BalanceSummaryCard` on the Groups tab with a compact row: `You are owed ₹X` (green) · `You owe ₹Y` (orange), both always shown. Filter icon (`Icons.tune`) on the right. About half the current height. If both are 0: "You are all settled up".
- [x] Remove the "Your Groups / N active" header.
- [x] Filter icon opens a bottom sheet with 4 radio options (D16). Store the choice in screen state (not persisted). When a filter other than All is active, tint the icon `AppColors.brand`.
  - All: every group (settled ones subject to D5).
  - Outstanding balances: `userNetBalance.abs() > 0.01`.
  - Groups you owe: `userNetBalance < -0.01`.
  - Groups that owe you: `userNetBalance > 0.01`.
- [x] The Non-group row follows the same filter rules.
- [x] Keep the existing search toggle working together with the filter.

### A3. Group row (new widget in `shared_widgets.dart`, replaces `GroupCardItem` on this screen)
- [x] No card background/border. Row: thumbnail (about 88×88, rounded 12) + 16px gap + text column. (Built in new `lib/ui/widgets/group_widgets.dart` instead of `shared_widgets.dart`, per the parallel-run file-ownership table which assigns this file to Agent A.)
- [x] Text column:
  - Group name: titleMedium, textPrimary.
  - Status: "you are owed ₹X" (green) / "you owe ₹X" (orange) / "settled up" (textMuted, gray). Lowercase like the screenshot.
  - Up to 3 lines from `userDebts`: "`Name` owes you ₹X" or "You owe `Name` ₹X", bodySmall, textSecondary, with the amount colored green/orange. Then "+N more" if there are more than 3.
  - Settled groups: no member lines.
- [x] Tap opens `Routes.groupDetail(id)`.
- [x] Remove `GroupCardItem` if no other screen uses it. (Confirmed via grep it was only used on Groups; removed from `shared_widgets.dart`.)

### A4. Generated thumbnail
- [x] Widget `GroupThumbnail(seed: String, type: String, size: double)` using a `CustomPainter`:
  - Seed a `math.Random` with `seed.hashCode`, so the same group always gets the same thumbnail.
  - Pick a base color from a fixed palette of about 8 colors (orange, navy, teal, purple, pink, blue, amber, green) defined in `AppColors`, not as hex in the widget.
  - Paint 2-3 diagonal polygons in lighter/darker shades of that color (like the screenshot).
  - A centered white outlined icon by group type: Trip `Icons.flight_takeoff`, Home `Icons.home_outlined`, Couple `Icons.favorite_border`, Other `Icons.receipt_long`.
- [x] Non-group row uses a fixed variant: teal/green base with an orange/purple triangle mix and the `Icons.person_outline` icon (similar to the screenshot's Non-group tile).
- [x] Add a unit test that the same seed gives the same color index (keep it small).

### A5. List layout
- [x] Order: active (non-settled) groups first, by `lastActivityMillis` desc. Then settled groups with activity in the last 7 days. Then the "Non-group expenses" row. Then, if any exist, the button "Show N settled-up groups". Tapping it reveals the hidden groups (settled and inactive for more than 7 days) and changes the label to "Hide settled-up groups". Then the outlined "Start a new group" button (`Icons.group_add`, brand color outline and text), which opens `Routes.createGroup`.
- [x] A group with no expenses at all counts as settled. Use `createdAt` if there's no activity. Add `createdAt` to `Group` if it's needed for this.
- [x] Bottom padding so the FAB doesn't cover the last button (about 96px).
- [x] Empty state (no groups): keep the current copy, plus the Non-group row and the Start a new group button.

### A6. FAB
- [x] Rename the label to "Add expense", icon `Icons.receipt_long`. Keep it bottom right. Opens `Routes.addExpense()` with no preselection. (Done by using the shared `AddExpenseFab()` widget, which already matches this spec.)

### A7. Done check
- [ ] `flutter analyze`, `flutter test`. Run the app and compare against the screenshot. Settle a group fully and confirm it shows "settled up" in the list (bug fix).
- [x] Update FEATURES.md rows (Groups tab, overall summary, filter).

---

## Phase B: Non-group page

- [x] Route `Routes.nonGroup = '/non-group'` (top-level route, bottom nav hidden). Add it to `router.dart`.
- [x] Repository stream `nonGroupBalancesStream`: per person, the net balance from `groupId == null` expenses and settlements only. Include people who are settled but have non-group history (shown in gray "settled up"). Sort unsettled first by amount desc, then settled.
- [x] Screen `lib/ui/screens/non_group_screen.dart`:
  - Top bar with back and the title "Non-group expenses".
  - Compact summary row (owed / owe, non-group only).
  - Person rows (reuse `FriendRowItem` if it fits): "owes you ₹X" / "you owe ₹X" / "settled up". Tap opens `Routes.friendDetail(id)`.
  - Empty state: "No one-off expenses yet. Add an expense without a group and it shows up here."
  - Add expense FAB: opens `Routes.addExpense()` with no preselection. The picker's no-group path becomes a non-group expense.
- [x] Wire the Non-group row on the Groups tab to `Routes.nonGroup`. (Done by Agent A in `groups_screen.dart`.)
- [x] Repository test for `nonGroupBalancesStream`.
- [x] analyze + test. Manual check and FEATURES.md update not done in this pass.

---

## Phase C: Add expense FAB on every non-Account screen

- [x] Put the same FAB in `shared_widgets.dart` as `AddExpenseFab({String? groupId, String? friendId})` so every screen uses one widget.
- [x] Groups, Friends, Activity, Non-group: `AddExpenseFab()`.
- [x] Group detail: `AddExpenseFab(groupId: groupId)`. Remove any other add-expense button on that screen if it duplicates the FAB.
- [x] Friend detail: `AddExpenseFab(friendId: friendId)`.
- [x] Account: no FAB. Form screens (Add Expense, Settle Up, Add Money, Create Group, Expense detail): no FAB.
- [x] In `AddExpenseScreen`, actually use `preselectedFriendId`: group = null (non-group), participants = you + that friend.
- [x] In new-expense mode with no preselection, stop selecting ALL people. Start with only "You" (the picker in Phase D fills the rest).
- [x] With `preselectedGroupId`: participants = that group's members only (not all people).
- [x] Widget test: Groups shows the FAB, Account does not.
- [x] analyze + test + manual check.

---

## Phases D, E, F (revised 2026-09-26: Splitwise-style Add Expense)

The user asked for Add Expense to match Splitwise exactly. That merges the old D (picker), E (guests) and F (contacts) with new features: 5 split types, multiple payers and a date picker. They're built in parallel by 3 Sonnet agents with fixed file ownership.

### Reference screenshots (`docs/reference/`)

| File | Shows |
|---|---|
| `Screenshot_20260926_044808_Splitwise.jpg` | Main Add expense page |
| `Screenshot_20260926_044837_Splitwise.jpg` | "With you and:" suggestions (Groups, then Friends sections) |
| `Screenshot_20260926_044845_Splitwise.jpg` | Adjust split, Equally tab |
| `Screenshot_20260926_044851_Splitwise.jpg` | Adjust split, By percentages tab |
| `Screenshot_20260926_044905_Splitwise.jpg` | Enter paid amounts (multiple payers) |

### New decisions

| # | Decision |
|---|---|
| D21 | Add Expense copies the Splitwise layout. It keeps our current Splitwise-dark colors (`AppColors`) and SplitMate wording. No Splitwise illustrations or other assets; use Material icons instead. |
| D22 | Main page, top to bottom: app bar (back, "Add expense" / "Edit expense", check icon = Save). Then the `With you and:` row with chips and the text input. Then a category icon button + "Enter a description" underline field. Then a "₹" box + large amount field. Then the sentence `Paid by [you] and split [equally]`, where both are outlined buttons. |
| D23 | Bottom bar of the main page: left = selected group (group icon + name, or "No group"); tapping it opens the same picker focused on groups. Right = calendar icon (date, default today, shows "Today"/"Yesterday"/"d MMM" label), note icon (note sheet). No camera (receipt is in FUTURE_IDEAS). |
| D24 | Paid by: tapping `[you]` opens a "Choose payer" page. It lists everyone involved (You + participants) as rows with avatars; tap one to be the single payer. The last row is "Multiple people", which opens "Enter paid amounts": ₹ field per person, footer `₹X of ₹TOTAL` / `₹Y left`, check to confirm only when paid total == amount. The main button then reads "2 people". The user asked to keep our scrolling avatar row, so the Choose payer page shows a horizontal avatar strip of everyone involved at the top for one-tap pick, plus the list. |
| D25 | Split: tapping `[equally]` opens "Adjust split", a full-screen page with 5 scrollable tabs: Equally, Unequally, By percentages, By shares, By adjustment. Each tab has a title and a one-line hint (as in the screenshots, without illustrations), a person list and a footer. Equally: checkbox per person, footer `₹X/person (N people)` + "All" checkbox. Unequally: ₹ field per person, footer `₹X of ₹TOTAL` / `₹Y left`. Percentages: % field + computed ₹ under the name, footer `X% of 100%` / `Y% left`. Shares: units field (default blank = 0), ₹ under the name, footer `N total shares`. Adjustment: +/- ₹ field, ₹ under the name, footer explains "Adjustments are added to an equal split of the remainder". Check confirms only when valid. The main button text becomes equally / unequally / by percentages / by shares / by adjustment. |
| D26 | Split types stored in `Expenses.splitType`: `EQUAL`, `EXACT`, `PERCENTAGE`, `SHARES`, `ADJUSTMENT`. |
| D27 | Multiple payers are stored per person as `ExpenseParticipants.paidAmount`. `Expenses.payerPersonId` stays as the main payer (the one who paid most) for display. A payer outside the split gets a row with shareAmount 0. Legacy rows (all paidAmount 0) mean payerPersonId paid everything, so no data migration is needed. |
| D28 | Balance math with several payers: for each expense, net_i = paid_i − share_i. Each debtor owes each creditor `|net_debtor| × net_creditor / sum of positive nets`. With one payer this is the same as today. |
| D29 | Schema v2 (one migration): `People.phone TEXT NULL`, `ExpenseParticipants.paidAmount REAL NOT NULL DEFAULT 0`, `ExpenseParticipants.splitInput REAL NULL` (SHARES units / ADJUSTMENT ₹; PERCENTAGE keeps the existing `percentage` column). Paise migration still separate (D19). |
| D30 | Adjust split and paid-by pages are pushed with `Navigator.of(context).push<T>(MaterialPageRoute(fullscreenDialog: true, ...))` and return their result. They are sub-steps of one form, so they don't get go_router paths (documented exception to "always use Routes.*"). |
| D31 | Category: the icon button left of the description opens a bottom sheet grid of the existing categories. Default is the current default. |

### Shared pieces (already in code, do not change the signatures)

| Piece | Where |
|---|---|
| `Person.phone`, `ExpenseParticipantShare.splitInput` + `.paidAmount`, `GroupDetailData.guests` (default `[]`) | `lib/domain/models.dart` |
| `EngineParticipantRow.paidAmount` (default 0) | `lib/domain/engine_rows.dart` |
| `computeShares(... shareUnits:, adjustments:)` with stub `SHARES`/`ADJUSTMENT` cases | `lib/domain/balance_engine.dart` |
| `saveExpense(... paidAmounts:, splitInputs:)` (currently ignored) | repository |
| `addOrGetPersonByPhone`, `renamePerson`, `addMemberToGroup` (stubs that throw) | end of repository |
| `DeviceContact`, `loadDeviceContacts()` (stub returns `[]`) | `lib/data/contacts_service.dart` |

### File ownership

| Agent | Owns |
|---|---|
| 1 Data | `tables.dart`, `app_database.dart` (+ regenerate `.g.dart`, ONLY this agent runs build_runner), `engine_rows.dart`, `balance_engine.dart`, `models.dart`, `splitmate_repository.dart`, `seed_data.dart`, `test/balance_engine_test.dart`, `test/repository_stream_test.dart`, new `test/schema_v2_test.dart`, new `test/people_phone_test.dart` |
| 2 Add Expense UI | `add_expense_screen.dart` (rewrite), new `lib/ui/screens/adjust_split_screen.dart`, new `lib/ui/screens/paid_by_screen.dart`, new `lib/ui/widgets/with_you_and_picker.dart`, new `test/add_expense_test.dart`, and the `widget_test.dart` Add Expense assertions if any break |
| 3 Contacts + guests | `pubspec.yaml` (+ `flutter pub get`, ONLY this agent), `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist`, `contacts_service.dart`, `group_detail_screen.dart`, `friends_screen.dart`, `friend_detail_screen.dart`, the add-person dialog part of `shared_widgets.dart` (Edit only) |

### Agent 1: Data

- [x] Schema v2 per D29: `schemaVersion => 2`, `MigrationStrategy(onCreate: m.createAll, onUpgrade: from < 2 → addColumn ×3)`. Run build_runner.
- [x] `_toPerson` maps `phone`. Participant mapping fills `splitInput` / `paidAmount`. `_toEngineParticipant` passes `paidAmount`.
- [x] `computeShares`: SHARES (`total × units_i / sum units`; last participant absorbs rounding; all zero → empty map) and ADJUSTMENT (`(total − Σadj)/n + adj_i`; last absorbs rounding). Validation helpers matching the existing style.
- [x] `computePairwiseDebts`: multi-payer math per D28, legacy fallback per D27. Single-payer results must be unchanged (existing tests stay green).
- [x] `saveExpense`: persist `paidAmounts` and `splitInputs`. Participants = union of share keys and payer keys. `payerPersonId` = largest payer when `paidAmounts` is non-empty (fall back to the passed `payerPersonId`).
- [x] Every `userNetImpact` computation (search `userNetImpact`): use `paid_user − share_user`, with the legacy fallback.
- [x] `getGroupDetailStream`: fill `guests` (people in the group's expense participants/payers/settlements who aren't `GroupMembers`, excluding the current user).
- [x] Implement `addOrGetPersonByPhone` (normalize digits, last 10), `renamePerson` (trim, non-empty), `addMemberToGroup` (insert or ignore).
- [x] Tests: SHARES/ADJUSTMENT math + rounding; a multi-payer debt example (A paid 600, B paid 400, split 4 ways equally → C and D each owe proportionally, B's net +150, A's net +350); legacy single payer unchanged; v1→v2 migration keeps rows (drift `NativeDatabase.memory` with a v1 schema, or at least a v2 round-trip of the new columns); guests list; phone dedupe with "+91 98765 43210" vs "9876543210".

### Agent 2: Add Expense UI

- [x] Rewrite `add_expense_screen.dart` to D22/D23. Keep constructor params (`preselectedGroupId`, `preselectedFriendId`, `editExpenseId`) and the router untouched.
- [x] `with_you_and_picker.dart`: chips + input. Suggestions per screenshot 044837: sections "Groups", "Friends", "Contacts" (from `loadDeviceContacts()`, hide numbers that already belong to a friend via `Person.phone`), then `Add "<text>" as a new person` (`repository.addPerson`). Tapping a contact opens a dialog "Name in SplitMate" (editable) + phone (read-only), then calls `addOrGetPersonByPhone`. Rules from old plan D1: one group max; the group adds its members; people outside the selected group are guests (chip shows a small "guest" label).
- [x] Preselection: group → group chip; friend → person chip. Edit mode → rebuild chips, amount, description, category, date, note, split type + inputs (`splitInput`/`percentage`/`shareAmount`), payers (`paidAmount`).
- [x] `paid_by_screen.dart` per D24. `adjust_split_screen.dart` per D25, using `BalanceEngine.computeShares` for all numbers (no money math in UI).
- [x] Date per D23 (`showDatePicker`, can't pick a future date). Edit keeps the original date (fixes the known bug).
- [x] Save: blocked with the snackbar "Choose who you're splitting with" when there's no other person/group; blocked on invalid split/payers; the check icon is disabled while saving (double-tap guard). Calls `saveExpense` with `paidAmounts` / `splitInputs`.
- [x] Tests (`test/add_expense_test.dart`): save blocked without people; group preselect shows the group chip; the split button label changes after picking "By shares".

### Agent 3: Contacts + guests

- [x] Add `flutter_contacts` (latest stable compatible with Flutter 3.44 / Dart 3.12), then `flutter pub get`. Android `READ_CONTACTS` permission; iOS `NSContactsUsageDescription` = "SplitMate uses your contacts so you can quickly add friends to expenses. Contacts stay on your phone."
- [x] Implement `loadDeviceContacts()`: request permission (read-only), return contacts with at least one phone (one entry per contact, first number), and return `[]` on denial or error. Cache the result in memory for the app session.
- [x] Group detail: "Guests" section after members (only if `guests` isn't empty). Each guest shows avatar, name, balance in this group (from `pairwiseDebts` involving the user), and an "Add to group" button → `runAction(addMemberToGroup)`.
- [x] Friends tab add-person dialog: add a "Pick from contacts" button → contact list sheet with search → name dialog (editable) → `addOrGetPersonByPhone`.
- [x] Friend detail: "Rename" action (app bar menu) → dialog → `renamePerson`. Show the phone number under the name if present.
- [x] Tests: none needed for platform code; make sure `flutter analyze` is clean. Manual check on a device is left to the user.

### After all 3 finish (coordinator)

- [x] Full `flutter analyze` + `flutter test`; fix any overlap between the agents' work. (0 issues, 57/57 pass, no overlap fixes needed.)
- [x] Docs (Phase G below), plus FEATURES.md rows for the split types, multiple payers, date picker, picker, guests and contacts.
- [ ] User runs `flutter run` on a phone: the add expense flows from every screen, a multi-payer expense, all 5 split tabs, contacts allow and deny, guest → Add to group.

---

## Phase G: Docs

- [x] `FEATURES.md`: update statuses for everything above. Move "Contacts picker" and "Find friends by phone number from contacts" from V2 to V1 (done). Add rows: Groups filter, Non-group page, Guests in group expenses, Add expense FAB everywhere, generated group thumbnails.
- [x] `ARCHITECTURE.md`:
  - Section 5: schemaVersion 2, `People.phone`.
  - Section 7: the `/non-group` route.
  - Section 12 decisions log (date 2026-09-26 or the build date):
    - "Contacts moved from V2 to V1" (easier friend entry while building the picker).
    - "Guests allowed on group expenses (differs from Splitwise)" (trip case).
    - "Non-group expenses shown as a pseudo-group row + Non-group page" (avoid tiny groups).
- [x] New root `FUTURE_IDEAS.md` with:
  - Group cover photo upload (user picks an image; generated thumbnail stays the default).
  - Split receipt (receipt photo + OCR to prefill the amount; Splitwise has "Split receipt" above its FAB).
  - Money stored as paise integers (schema migration before V2).
- [x] `sessions.md`: add a session entry if that file is being used for session logs.

## 4. Out of scope (don't build)

- Multi-currency, receipt OCR/split receipt, group photo upload, paise migration, online sync.
