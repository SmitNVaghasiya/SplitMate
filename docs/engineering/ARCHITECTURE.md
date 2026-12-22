# SplitMate Architecture

How the code is organised and why. Product and design rules live in [MASTER_PLAN.md](../product/MASTER_PLAN.md). The list of features and pages, with their status, lives in [FEATURES.md](../product/FEATURES.md). All decisions are collected in [DECISIONS.md](DECISIONS.md).

## 1. Goals

| Version | Shape | What it means for the code |
|---|---|---|
| V1 | Offline, single phone | All data in local SQLite. No network, no login. |
| V2 | Online | Email login (6-digit code, A24), cloud sync, shared groups, WhatsApp/SMS invites. Backend: **Supabase** (decided 2026-10-24, A6; was open). Login + sync built 2026-10-25. |
| V3 | Power features | Multi-currency, recurring expenses, receipt photos, advanced search, export. |

Platforms: Android and iOS (Flutter). Web is out of scope.

The rule that matters most: **V1 code must not block V2.** Screens never touch the database directly, so sync can be added behind the repository without rewriting any UI (see section 9).

## 2. Stack

| Concern | Choice | Notes |
|---|---|---|
| UI | Flutter 3.44 / Dart 3.12, Material 3 | Light + dark + follow system, Emerald palette ([COLOR_THEME.md](../design/COLOR_THEME.md)), Inter font bundled (was Splitwise dark + Lato, superseded 2026-10-24) |
| Local DB | drift (SQLite) + drift_flutter | Code-generated (`app_database.g.dart`), reactive `Stream` queries |
| State | flutter_riverpod 3 | Hand-written providers, **no codegen** |
| Navigation | go_router 17 | `StatefulShellRoute` for the 4 tabs |
| Stream helpers | rxdart | `combineLatest` to merge table streams |
| IDs | uuid v4 | Sync-safe: any device can create rows |
| Formatting | intl | Currency and date formatting |
| Sharing | share_plus | Native share sheet |
| Contacts | flutter_contacts | Read-only device contacts for the "With you and:" picker and "Pick from contacts" (moved from V2 to V1) |
| Settings | shared_preferences | Theme mode and currency symbol, saved on the device (A11, A12) |
| Backend | supabase_flutter | Email OTP login and sync (A6, A24, A25). Off when no keys are set |
| Invite and export | qr_flutter, mobile_scanner, pdf | Group invite QR and scan; CSV / PDF export |

Removed on purpose: `riverpod_generator`, `riverpod_annotation`, `custom_lint`, `riverpod_lint`. Codegen isn't used, and hand-written providers are shorter here.

## 3. Layers

```text
UI (lib/ui)                  screens, widgets, theme, router
  │  ref.watch(provider) / ref.read(repositoryProvider).action()
  ▼
State (lib/providers)        Riverpod providers: StreamProvider per screen need
  │
  ▼
Data (lib/data/repository)   SplitmateRepository: the ONLY entry point to data
  │            │
  │            └──► Domain (lib/domain)  BalanceEngine: pure Dart, no Flutter, no DB
  ▼
Storage (lib/data/database)  drift AppDatabase + tables + seed data
```

Rules:
1. **Screens never import drift or `AppDatabase`.** They talk to providers and the repository only.
2. **`lib/domain` is pure Dart.** No `package:flutter`, no drift, so it's unit-testable in milliseconds.
3. **All money math lives in `BalanceEngine`.** Screens don't compute splits or balances (the split math was moved out of Add Expense into `BalanceEngine.computeShares`).
4. **Writes go through repository methods** (`saveExpense`, `recordSettlement`, `createGroup`, ...). Screens call them via `runAction()` in `shared_widgets.dart`, which handles the snackbar and pop.
5. **Reads are streams.** drift watches the tables, the repository maps the rows to domain models, and Riverpod exposes them as `AsyncValue`. The UI updates automatically after any write.
6. **Form logic lives in controllers.** Multi-step form state and validation sit in `lib/providers/*_controller.dart` (`AddExpenseController`, `SettleUpController`, Riverpod `Notifier`s). Screens only render state and call the controller.

## 4. Folder map

```text
splitmate_flutter/lib/
├── main.dart                     seed if empty → ProviderScope → MaterialApp.router
├── data/
│   ├── tables/tables.dart        drift table definitions (8 tables)
│   ├── sync/                     Supabase sync: sync_service.dart (SyncService, LWW push/pull), remote_api.dart (RemoteApi, Supabase impl), sync_mappers.dart (local <-> snake_case rows), supabase_config.dart (keys from --dart-define)
│   ├── database/
│   │   ├── app_database.dart     AppDatabase, watch/query helpers, schemaVersion
│   │   ├── app_database.g.dart   GENERATED, never edit (dart run build_runner build)
│   │   └── seed_data.dart        sample data for a fresh debug install (A31)
│   └── repository/
│       └── splitmate_repository.dart   streams + write actions, row → model mapping
├── domain/
│   ├── models.dart               Person, Group, Expense, Settlement, FriendBalance, ...
│   ├── engine_rows.dart          flat input rows the engine consumes
│   ├── balance_engine.dart       splits, pairwise debts, simplify debts, summaries
│   ├── clock.dart                appNow(): current time, frozen in the screenshot test
│   ├── comment_models.dart, expense_diff.dart   comments and edit-history text
│   └── export_builder.dart, group_invite.dart   CSV/PDF export data, QR/link invite payload
├── providers/
│   ├── providers.dart            database → repository → stream providers
│   ├── add_expense_controller.dart, settle_up_controller.dart   form state + validation (Notifier)
│   ├── group_settings_providers.dart, search_providers.dart, comments_providers.dart, export_providers.dart
│   ├── auth_providers.dart       Supabase login state + sync service
│   └── settings_providers.dart   theme mode + currency symbol (shared_preferences)
└── ui/
    ├── router.dart               routes + Routes.* path helpers
    ├── theme/tokens.dart         Emerald light/dark tokens as a ThemeExtension (`context.tokens`), see COLOR_THEME.md
    ├── theme/theme.dart          ThemeData, text theme, component themes
    ├── widgets/shared_widgets.dart   barrel: re-exports the files below (import this one)
    │   ├── user_avatar.dart, list_rows.dart, dialogs.dart, amount_field.dart
    │   ├── app_chrome.dart           SplitMateTopBar, AddExpenseFab, SplitMateBottomNav
    │   └── state_views.dart          ErrorView, EmptyView, LoadingView
    ├── widgets/group_widgets.dart    Groups-tab row + `GroupThumbnail` (generated, seeded by group id)
    ├── widgets/with_you_and_picker.dart  "With you and:" chips/picker (groups, friends, contacts, guests)
    └── screens/                  one file per screen (26 files), incl. `non_group_screen.dart`, `balances_screen.dart`, `settlement_history_screen.dart`, `search_screen.dart`, `group_settings_screen.dart`, `account_theme_screen.dart`,
                                   `adjust_split_screen.dart`, `paid_by_screen.dart`
data/contacts_service.dart        DeviceContact, loadDeviceContacts() (flutter_contacts, session-cached)
```

Tests are in `splitmate_flutter/test/`, one file per area. Start with `balance_engine_test.dart` (money), `sync_service_test.dart` (sync, against a fake server), `schema_v*_test.dart` (migrations) and `screenshots_test.dart` (overflow + goldens).

## 5. Data model (drift, schemaVersion 5)

| Table | Key columns | Notes |
|---|---|---|
| `People` | id, displayName, isCurrentUser, avatarColorHex, **phone** (v2, nullable), **userId** (v5, nullable) | One row has `isCurrentUser = true` ("You"). `phone` is set when a person is added from device contacts or by phone number. `userId` links a person to a Supabase account; `isCurrentUser` is per device and is not synced. |
| `Groups` | id, name, type, iconName, inviteCode, simplifyDebts | `type`: Trip / Home / Couple / Other |
| `GroupMembers` | (groupId, personId) | Join table |
| `Expenses` | id, groupId?, payerPersonId, amount, splitType, category, dateMillis, note? | `groupId = null` means a non-group expense. `splitType`: `EQUAL`, `EXACT`, `PERCENTAGE`, `SHARES`, `ADJUSTMENT`. `payerPersonId` is always the main/largest payer, for display (D27). |
| `ExpenseParticipants` | id, expenseId, personId, shareAmount, percentage?, **paidAmount** (v2, default 0), **splitInput** (v2, nullable) | One row per person in the split. `paidAmount` is what that person paid toward the expense (multiple payers); `splitInput` holds SHARES units or ADJUSTMENT ₹ (PERCENTAGE keeps using the existing `percentage` column). Legacy rows with `paidAmount = 0` everywhere mean `payerPersonId` paid the whole expense — no backfill migration needed (D27). |
| `Settlements` | id, groupId?, fromPersonId, toPersonId, amount, paymentMethod, note?, dateMillis | `paymentMethod`: Cash / UPI / Other |
| `ExpenseComments` | id, expenseId, personId, body | Comment thread under Expense Detail (v4) |
| `ExpenseHistory` | id, expenseId, personId, action (created / edited / deleted), summary | Edit history per expense (v4, A26) |

All IDs are UUID v4 strings. Times are epoch milliseconds. Money is integer paise (`IntColumn`) in `Expenses.amount`, `Settlements.amount`, `ExpenseParticipants.shareAmount` and `paidAmount`; `percentage` and `splitInput` stay REAL.

Every table has `createdAt`, `updatedAt`, `deletedAt` (`SyncColumns` mixin), set by the repository (edit keeps `createdAt`). Deletes are soft (`deletedAt`); reads filter `deletedAt IS NULL`. `clearDatabase` stays a hard delete (dev reset).

Schema changes: bump `schemaVersion`, add a `MigrationStrategy.onUpgrade` step, then regenerate with `dart run build_runner build`. Never edit `.g.dart` by hand. Schema v2 (2026-09-26) added `People.phone`, `ExpenseParticipants.paidAmount`, `ExpenseParticipants.splitInput` via three `addColumn` calls in `onUpgrade` when `from < 2`; `onCreate` still runs `m.createAll()` for a fresh install. **Schema v3** (2026-10-25, A4, A5, A8-A10) = money as integer paise (`RealColumn` → `IntColumn`) plus `createdAt`/`updatedAt`/`deletedAt` on all tables. The v2→v3 migration is lossless: drift `alterTable` steps in one transaction, paise = `CAST(ROUND(x * 100) AS INTEGER)`. Snapshots are in `splitmate_flutter/drift_schemas/`. The money-to-paise migration was separate from v2 (see section 9 and [FUTURE_IDEAS.md](../product/FUTURE_IDEAS.md)). **Schema v4** (2026-10-25): `ExpenseComments` and `ExpenseHistory`. **Schema v5** (2026-10-25, A22): `People.userId`; group invite codes regenerated as 16 random chars. Pre-migration `.bak` copies are kept for v3, v4 and v5. The two new tables also use `SyncColumns`.

## 6. Balance engine

`lib/domain/balance_engine.dart`, all static and pure:

| Function | Job |
|---|---|
| `computeShares` | Turns the split type (EQUAL / EXACT / PERCENTAGE / SHARES / ADJUSTMENT) plus inputs into per-person shares. SHARES: `total × units_i / Σunits`. ADJUSTMENT: `(total − Σadjustments) / n + adjustment_i`. Rounding follows the paise rule below. |
| `calculateEqualSplit`, `validateExactSplit`, `validatePercentageSplit` | Split helpers and validation |
| `computePairwiseDebts` | Nets expenses and settlements into who-owes-whom pairs. Supports multiple payers per expense (D28): `net_i = paid_i − share_i`; each debtor owes each creditor `\|net_debtor\| × net_creditor / Σ(positive nets)`. Legacy single-payer rows (no `paidAmount` recorded) fall back to `payerPersonId` paying the whole expense, so existing single-payer results are unchanged. |
| `simplifyDebtsAlgorithm` | Min-cash-flow: the fewest payments to settle a group |
| `computeOverallSummary` | "You are owed" / "You owe" totals |

Amounts are integer paise and compared exactly (no epsilons, A8). Each share is floored to paise; leftover paise go one each to the largest fractional remainders, ties to the earlier participant. Percentages are basis points and must total exactly 100% (A13). With several payers the creditor total can differ by 1 paisa in odd cases (documented). Every change to this file needs a test in `test/balance_engine_test.dart`.

## 7. Navigation

- Four tabs (Groups, Friends, Activity, Account) in a `StatefulShellRoute`, so each tab keeps its own stack and scroll position.
- Detail and form screens (`/group/:groupId`, `/friend/:friendId`, `/add-expense`, `/expense/:expenseId[/edit]`, `/settle-up/:friendId`, `/add-money/:friendId`, `/non-group`, create group) are **top-level routes**, so the bottom nav hides on them (master plan section 34).
- Back on a non-Groups tab goes to Groups.
- Always build paths with the `Routes.*` helpers, never with string literals in screens.
- Documented exception (D30): "Choose payer" / "Enter paid amounts" (`paid_by_screen.dart`) and "Adjust split" (`adjust_split_screen.dart`) are sub-steps of the Add Expense form, not standalone destinations. They're pushed with `Navigator.of(context).push<T>(MaterialPageRoute(fullscreenDialog: true, ...))` from `add_expense_screen.dart` and return a typed result, instead of getting their own go_router path.

## 8. UI conventions

- Colors come from `AppColors` / `Theme.of(context)`. No hex literals in screens.
- Text styles come from the theme text theme (Material names, Splitwise sizes).
- Reuse `shared_widgets.dart` before writing a new widget. Anything used by 2+ screens goes there.
- Every `AsyncValue` is handled with `.when(data:, loading:, error:)`. The empty, loading and error designs come from master plan sections 29–31 and are built as the shared `ErrorView`, `EmptyView` and `LoadingView` (`widgets/state_views.dart`). Errors never show raw `$error` text.
- Wording stays SplitMate's own: "you are owed", "you owe", "owes you".

## 9. V2 sync readiness

The backend is **Supabase** (decided 2026-10-24; the earlier "chosen at V2 start" note is superseded). What V1 must already do, or change before V2:

| Item | V1 today | Needed for V2 | When |
|---|---|---|---|
| IDs | UUID v4 | Same | Done |
| Single data entry point | `SplitmateRepository` | Split into an interface plus local and remote implementations, or a sync layer under it | V2 start |
| Money type | Integer paise (`IntColumn`) | Integer minor units (paise, `IntColumn`) so devices agree exactly | **Done** in schema v3 (2026-10-25) |
| Change tracking | `createdAt`, `updatedAt`, `deletedAt` on every table | `updatedAt` on every table | **Done** in schema v3 (2026-10-25) |
| Deletes | Soft delete (`deletedAt`), reads filter it out | Soft delete (`deletedAt`) so other devices learn about deletes | **Done** in schema v3 (2026-10-25) |
| Current user | `People.isCurrentUser` row | Link to the auth user ID (`People.userId`, v5) and phone number (`People.phone`) | **Done** in schema v5 (2026-10-25) |
| Friends | Typed names or `People.phone` (v1, from contacts/manual entry) | Matched by phone number, invited via WhatsApp/SMS deep link | V2 |
| Group invite | `Groups.inviteCode` (unused) | Invite link + Download-app QR on the Account page | V2 |
| Offline writes | Local only | Local-first: write to drift, queue, push when online | **Done** (`sync_service.dart`, 2026-10-25) |

The pattern for V2 is **local-first**: the UI keeps reading drift streams. A sync service pushes local changes and pulls remote ones into drift. Screens and providers don't change.

**Sync layer (built 2026-10-25, A25; untested against two real accounts):**
- Server: `supabase/schema.sql` (tables in snake_case, RLS per group member, soft delete only, `sync_touch` trigger skips stale writes, `preview_group` / `join_group` RPCs).
- Push: rows with `updatedAt` after the last pushed time, batches of 200, upsert. Pull: cursor on server `updated_at`, applied in one drift transaction, last-write-wins on `updatedAt`. Tables sync parents first.
- Triggers: app start, app resume, pull-to-refresh, 3 s after a local write. Retry 3 times with backoff. Sign-out pushes pending changes first (A23).
- Providers: `auth_providers.dart` (`syncServiceProvider` is `null` when offline mode), login screen, Account "Sync" section.

## 10. Testing

| Layer | How |
|---|---|
| Domain | Plain unit tests, no Flutter binding |
| Repository | `AppDatabase` with an in-memory executor (drift `NativeDatabase.memory()`); the DB starts empty because seeding happens in `main.dart`, not `onCreate` |
| UI | Widget tests with a `ProviderScope` that overrides `databaseProvider` |

Before every commit: `flutter analyze` (0 issues) and `flutter test`.

## 11. Commands

```bash
cd splitmate_flutter
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # after table changes
flutter analyze
flutter test
flutter run
```

## 12. Decisions log

> The consolidated table of all decisions is [DECISIONS.md](DECISIONS.md). Newer decisions (2026-10-24: Emerald, Inter, paise, Supabase, ...) supersede some rows below.

| Date | Decision | Why |
|---|---|---|
| 2026-09-26 | Migrate from Kotlin/Compose to Flutter; Kotlin app deleted | One codebase for Android and iOS |
| 2026-09-26 | drift + Riverpod (no codegen) + go_router | Reactive SQLite, small hand-written providers |
| 2026-09-26 | Adopt the Splitwise dark palette, sizes and Lato; keep SplitMate wording (**superseded 2026-10-24** by Emerald + Inter) | Familiar and readable; brand assets are not copied |
| 2026-09-26 | V1 offline; V2 online with phone login (**login part superseded 2026-10-25 by email OTP, A24**); backend chosen at V2 start (**backend now decided: Supabase, 2026-10-24**) | Ship the core loop first, without vendor lock-in |
| 2026-09-26 | Group Invite moved from V1 to V2 | A local-only invite can't actually join anyone |
| 2026-09-26 | Seed data in `main.dart`, not drift `onCreate` | Tests keep an empty DB |
| 2026-09-26 | Contacts (`flutter_contacts`) moved from V2 to V1; `People.phone` added in schema v2 | Easier friend entry while building the "With you and:" picker; same phone number reuses the existing friend |
| 2026-09-26 | Guests allowed on group expenses: a person can be added to one group expense without joining the group, visible to all members in Group Detail | Trip case: 2-3 extra people join for a couple of expenses; Splitwise doesn't allow this, we do on purpose |
| 2026-09-26 | Non-group expenses shown as a pseudo-group row (always last in the Groups list) plus a dedicated Non-group page | Avoid users creating tiny groups just for one-off lending/payments |
| 2026-09-26 | Add Expense rebuilt to copy the Splitwise layout (D21-D31), using our own colors/wording and Material icons instead of Splitwise assets | Familiar flow (With you and:, paid-by/split sentence, date/note bar) without copying proprietary assets |
| 2026-09-26 | Multiple payers and split by shares/adjustment promoted from the V4 backlog into V1 | User asked Add Expense to match Splitwise exactly |
| 2026-09-26 | Schema v2: `People.phone`, `ExpenseParticipants.paidAmount`, `ExpenseParticipants.splitInput` | Needed for contacts, multiple payers and shares/adjustment splits. The money-to-paise migration (section 9) is still pending and stays a separate task before V2 |
