# Phase 6 spec: missing screens (one agent per screen)

Rules for every agent: read `CLAUDE.md` and `docs/design/SHARED_RULES.md`. Tokens only (`context.tokens`), `.when` for every AsyncValue, tap targets 48dp, no overflow at 360 wide or text scale 1.3. Mockups in `docs/design/screens/` use the OLD sage palette: copy layout and copy only, colors come from the Emerald tokens. Money is `int` paise, format with `money()` from `lib/ui/format.dart`. Deletes are soft (repo already does it).

## Step 0: shared groundwork (DONE, except theme/currency persistence)
- Routes added in `lib/ui/router.dart`: `Routes.groupSettings`, `groupAddMember`, `groupBalances`, `settlementHistory({groupId, friendId})`, `editSettlement`, `search`, `accountTheme`, `accountCurrency`.
- Stub screens exist in `lib/ui/screens/`: `group_settings`, `group_add_member`, `balances`, `settlement_history`, `edit_settlement`, `account_theme`, `account_currency`, `search`. Agents replace the stub body, they do not touch router.dart.
- Repo has: `updateGroup`, `updateSettlement`, `settlementHistoryStream`, `settlementStream`, `isGroupSettled` / `deleteGroupIfSettled`, `removeMemberIfSettled`, `isFriendSettled` / `deleteFriendIfSettled`, plus the older `deleteGroup`, `deleteSettlement`, `removeMemberFromGroup`, `deletePerson`, `addMemberToGroup`, `addPerson`, `toggleGroupDebtSimplification`.
- Providers: `settlementHistoryProvider`, `settlementProvider`. New providers by agents go in their own `lib/providers/<name>_providers.dart` (not providers.dart).
- NOT done: theme/currency persistence (item 5).

## Open decisions (need user answer before item 5)
1. Currency = display symbol only? Recommended yes: amounts are not converted, multi-currency stays in "Later". Record in DECISIONS.md.
2. Persistence for theme + currency: `shared_preferences` (new dependency, tiny, simplest) vs a settings table in drift (no new dep, but schema v4 + migration + test, and sync-ready). Recommended: shared_preferences.

## 1. Group settings
- Mockups: `GroupSettings.html`, `GroupAddMember.html`. Layout: top bar "Group settings"; name field; type chips (Trip/Home/Couple/Other); icon picker; "Simplify group debts" switch; Members list (avatar, name Expanded+ellipsis, trailing remove icon, or hint "Settle Rs X first to remove" when balance != 0); "Add member" row; Danger zone card with Delete group and helper "Settle all balances before deleting".
- Files: `lib/ui/screens/group_settings_screen.dart`, `group_add_member_screen.dart` (stubs exist), `test/group_settings_test.dart`. Also `group_detail_screen.dart`: add a settings IconButton in the app bar.
- Routes: `Routes.groupSettings`, `Routes.groupAddMember`.
- Repo: existing `updateGroup`, `isGroupSettled`/`deleteGroupIfSettled`, `removeMemberIfSettled`, `addMemberToGroup`, `addPerson`, `toggleGroupDebtSimplification`, `groupDetailProvider` (members, guests, pairwiseDebts).
- Gating: delete only when `isGroupSettled`; remove member blocked while that member's balance != 0 (per-row hint with amount). Confirm dialog before delete; on success `context.go(Routes.groups)` + snackbar.
- Edge: current user can't be removed; empty name; guests follow same rule; detail screen open when group deleted must pop, not spin.
- Shares: `group_detail_screen.dart` with items 2 and 3.

## 2. Balances page (per group)
- Mockup: `Balances.html`. Layout: title "Balances - <group>"; "You get back Rs X in total" row; per-person rows (avatar, name Expanded+ellipsis, "owes Rs X in total", guest tag), expandable detail "Aarav owes You Rs 1,200" with a "Settle up" button on rows involving the user.
- Files: `lib/ui/screens/balances_screen.dart` (stub exists), `test/balances_screen_test.dart`. Also `group_detail_screen.dart`: "See all" link next to the "Balances" header (~line 69).
- Route: `Routes.groupBalances`. Settle button uses existing `Routes.settleUp(...)`; follow Phase 5 signature if it changed.
- Data: `groupDetailProvider` only (`pairwiseDebts`, members, guests). Any totals math goes in `balance_engine.dart` with a test.
- Gating: none (read only). Edge: all settled -> "All settled up"; deleted group -> pop.
- Shares: `group_detail_screen.dart` with 1 and 3.

## 3. Settlement history + edit/delete payment
- Mockup: `SettlementHistory.html`; no edit mockup, reuse `SettleUp.html` layout for edit and `ExpenseDelete.html` for the delete confirm. Layout: filter chips (All / person / group), rows "Rohan paid you Rs 500" with subtitle "UPI - Goa Trip - 25 Sep".
- Files: `lib/ui/screens/settlement_history_screen.dart`, `edit_settlement_screen.dart` (stubs exist), `test/settlement_history_test.dart`. Entry link in `group_detail_screen.dart` (History section) and `friend_detail_screen.dart` ("Settlement history").
- Routes: `Routes.settlementHistory({groupId, friendId})`, `Routes.editSettlement`.
- Repo: existing `settlementHistoryStream` / `settlementHistoryProvider`, `settlementStream` / `settlementProvider`, `updateSettlement`, `deleteSettlement`. Test that edit/delete change balances.
- Gating: none for delete; confirm dialog states the effect. Edge: amount > 0; payer/receiver not editable; deleted id -> pop with message.
- Shares: `group_detail_screen.dart` (1, 2), `friend_detail_screen.dart` (4, 7). Item 6 links to `editSettlement`.

## 4. Delete friend
- Mockup: `FriendDelete.html`. Layout: sheet/dialog; if balance != 0 "Can't delete <name> yet. Still has a balance of Rs X with you. Settle up first." with Close / Settle up; else confirm Delete.
- Files: `friend_detail_screen.dart` (add Delete to the `_RenameMenu` popup, ~line 190), new `lib/ui/widgets/delete_friend_sheet.dart`, `test/delete_friend_test.dart`. No route (modal).
- Repo: existing `isFriendSettled` / `deleteFriendIfSettled`; balance for the message from `friendsProvider` `FriendBalance.netBalance`.
- Gating: blocked while balance != 0; never for `isCurrentUser`. Edge: after delete `context.go(Routes.friends)` + snackbar; verify group screens tolerate a deleted member.
- Shares: `friend_detail_screen.dart` with 7 (give 4+7 to one agent).

## 5. Theme picker + Currency picker (persisted)
- Mockups: `AccountTheme.html` (radio rows: Dark / Light / System default), `AccountCurrency.html` (INR selected; USD EUR GBP AED SGD; note "Multi-currency expenses arrive in a later version").
- Files: `account_theme_screen.dart`, `account_currency_screen.dart` (stubs exist), new `lib/providers/settings_providers.dart` (`themeModeProvider`, `currencyProvider`, loaded before runApp), `test/settings_test.dart`. Changed: `lib/main.dart` (SplitMateApp -> ConsumerWidget, `themeMode: ref.watch(themeModeProvider)`), `account_screen.dart` (the Currency and Theme tiles at ~lines 120-133 get real subtitles and push `Routes.accountCurrency` / `Routes.accountTheme`), `lib/ui/format.dart` (`money()` uses the chosen symbol).
- Depends on the two open decisions above. Edge: storage failure -> defaults (System, INR).
- Shares: `main.dart`, `format.dart`, `account_screen.dart`, possibly `pubspec.yaml`; nothing else touches them.

## 6. Activity: date headers + tap a payment
- Mockup: `Activity.html` (headers "Yesterday", "24 Sep"; rows "You added 'X' in Group", "you lent Rs"; settlement "Rohan paid you Rs 500").
- Files: `activity_screen.dart` (group `activityFeedProvider` items by day: Today / Yesterday / `d MMM` / with year when older; verify newest-first), the settlement row widget (`SettlementRowItem`, in `shared_widgets.dart`) gets `onTap` -> `context.push(Routes.editSettlement(...))`. Day-label helper in a new `lib/ui/date_labels.dart` (avoid format.dart). `test/activity_screen_test.dart`.
- Repo: none new. Gating: none. Edge: empty state (`EmptyActivity.html`); long descriptions ellipsis.
- Shares: `activity_screen.dart` with 8 (search icon), `shared_widgets.dart` (small diff); needs item 3's edit screen to be meaningful.

## 7. Friend detail: balance per group
- Mockup: `FriendDetail.html` (summary "Rohan owes you Rs 500"; rows "Goa Trip - Rohan owes you Rs 900", "Non-group - you owe Rohan Rs 400"; "Settlement history" link; "Shared expenses" list; Settle up / Add money / Remind).
- Files: `friend_detail_screen.dart` (breakdown rows exist ~lines 140-170: rework to mockup, label "Non-group" when no group, tap -> `Routes.groupDetail`, per-row settle with that groupId, add shared-expenses list + history link), `test/friend_detail_test.dart`.
- Data: existing `FriendBalance.groupBreakdowns` / `friendsProvider`; shared expenses via `activityFeedProvider` filtered by participant (pure helper). If non-group breakdown is missing, extend the repo stream (small, flag it).
- Gating: none. Edge: all zero -> "settled up"; long group names ellipsis.
- Shares: `friend_detail_screen.dart` with 4 and 3's link.

## 8. Global search
- Mockup: `Search.html` (query, "N results", sections Groups / Expenses); `AdvancedSearch.html` is out of scope.
- Files: `lib/ui/screens/search_screen.dart` (stub exists), new `lib/providers/search_providers.dart` (query + results combining `groupsProvider`, `friendsProvider`, `activityFeedProvider`, case-insensitive `contains`), `test/search_test.dart`. Entry: search icon in `groups_screen.dart` app bar (and Activity header, coordinate with 6).
- Route: `Routes.search`. Taps: group -> groupDetail, friend -> friendDetail, expense -> expenseDetail, settlement -> editSettlement.
- Gating: none. Edge: no results state, autofocus, regex chars safe, deleted rows already hidden.
- Shares: `groups_screen.dart` (icon), `activity_screen.dart` with 6.

## Conflict table
| File | Items |
|---|---|
| group_detail_screen.dart | 1, 2, 3 |
| friend_detail_screen.dart | 3 (link), 4, 7 |
| activity_screen.dart | 6, 8 |
| shared_widgets.dart | 6 |
| groups_screen.dart | 8 |
| main.dart, format.dart, account_screen.dart, pubspec | 5 only |

## Recommended batching
- Batch A (parallel, disjoint): item 1 (owns the group_detail app-bar edit), item 3 (screens only; the history link in group_detail waits for batch B), item 5 (after the two decisions), item 8, item 6.
- Batch B (after A): item 2 plus the group_detail links (2 and 3's link in one agent), and items 4+7 as ONE agent (also adds 3's history link in friend_detail).
- Finish: flutter-verifier (analyze, tests, screenshots light + dark, 360w, 1.3x), then docs-keeper (FEATURES, DECISIONS, TASKS ticks). Ask the user before any commit.
