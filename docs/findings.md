# Findings, 28 December 2026

Branch `fixes-dec28`. Nothing here was tried on a phone, and nothing touched the real Supabase
project. "Tested" means a test in the repo proves it, on GitHub or on a local Postgres.

## Lost data, wrong money and leaks first

| # | Problem | Where | Proof | Who notices | Fix | Size | Risk | Who decides |
|---|---|---|---|---|---|---|---|---|
| 1 | Sync could not upload anything: the database rules refused every new person, group, expense and payment (`new row violates row-level security policy`) | `supabase/schema.sql` SELECT policies | Tested: `supabase/test/run.sh` fails on the old file, passes on the new one | Everyone who signs in | **Fixed in the file** (SM-47) | S | Low: nobody can read more than before | **Owner must run `schema.sql` in the SQL Editor** |
| 2 | A person taken off an expense stayed in the split and was charged; a person added afterwards got nothing | `add_expense_controller.dart` | Tested | Anyone who changes who is in an expense | Fixed (SM-48) | S | Low | Done |
| 3 | A friend's "Add Money" was saved outside the group, so the group still showed the debt and could be settled a second time | `add_money_screen.dart` | Tested | Friend page users | Fixed (SM-49) | S | Low: same allocation as Settle Up | Done |
| 4 | A second tap while the first write was still running saved a payment twice, or made two groups | `dialogs.dart`, `create_group_screen.dart` | Tested | Anyone | Fixed (SM-49) | S | Low | Done |
| 5 | A removed member's phone stops syncing for good: it never learns it was removed, and the server refuses the group rows it sends back | `sync_service.dart` `_push` | Server half tested on local Postgres, app half read | The removed person | Fixed (SM-51, A38) | M | Changes how sync works | Done |
| 6 | A removed member can join again with the old invite code | `schema.sql` `join_group` | Tested on local Postgres | The group | Fixed: the old code only sends a request (A38) | S | Run the newest `schema.sql` | Done |
| 7 | A group member could delete another account's own person row, which locks that account out of every group | `schema.sql` `people_guard` | Tested | The person locked out | Fixed in the file (SM-47) | S | Low | **Owner runs the file** |
| 8 | If sync is cut off between the `expenses` and `expense_participants` uploads, other phones see the new amount with the old shares until this phone syncs again | `sync_service.dart` `_push` | Read only | Group members | Not fixed: upload an expense and its shares together (server function) | M | Changes how sync works | **Owner** |
| 9 | Sign-in tokens and the database are in plain app storage, and Android backup is on, so both can be copied to the Google backup | `AndroidManifest.xml` | Read only | Nobody, until a backup leaks | Not fixed: secure storage is a new package, backup off is a choice (SM-23) | S | Turning backup off also stops restore on a new phone | **Owner** |
| 10 | Signing out leaves all data on the phone (decisions A22/A23) | `sync_service.dart` `onSignedOut` | Read only | Whoever picks up the phone next | Idea written, see `ideas/sign-out-and-remove.md` | S | Deletes data | **Owner** |

## Other problems

| # | Problem | Where | Proof | Who notices | Fix | Size | Risk | Who decides |
|---|---|---|---|---|---|---|---|---|
| 11 | Editing an expense another phone had deleted said "Expense updated" and showed nothing | `splitmate_repository.dart` `saveExpense` | Tested | Two-phone users | Fixed (SM-48) | S | Low | Done |
| 12 | Adjust split ignored a minus amount and a comma percentage, rounded 1.5 shares to 2 on reopening, and said "left" when over | `adjust_split_screen.dart` | Tested | Anyone splitting unequally | Fixed (SM-50) | S | Low | Done |
| 13 | The privacy dialog said everything stays on the phone, also with sign-in available | `account_screen.dart` | Read | Signed-in users | Fixed | S | None | Done |
| 14 | "All groups" export leaves out non-group expenses and payments | `export_providers.dart` | Read only | Anyone who exports | Not fixed | S | Low | Owner: should the export hold them? |
| 15 | The 56 golden pictures only match on Windows; on Linux all differ by 0.4 to 2 percent | `test/goldens/` | Tested | CI only | CI compares them on a Windows runner | S | None | Done |

## Tests

First run on GitHub (Ubuntu, Flutter 3.50.4): 574 tests, 184 s of test time, 56 failing, all of
them golden pictures (row 15). The screen matrix alone was 164 s. On Windows the goldens pass.

| Test file(s) | What it protects | Verdict | Why |
|---|---|---|---|
| `screenshots_test.dart` (336 then 196 tests, 164 s then 91 s on Windows) | No overflow on any screen; goldens | KEEP, part DELETED | Dark runs at sizes without a golden repeated the light ones: layout does not depend on the theme |
| `sync_service_test.dart` (29) | Push, pull, conflicts, retry | KEEP | Uses a fake server, which is why row 1 was never seen |
| `balance_engine_test.dart` (46), `settle_allocation_test.dart` (4 then 3), `settle_up_controller_test.dart` (4) | Money maths | KEEP, 1 DELETED | One allocation test repeated one in `balance_engine_test.dart` |
| `review_fixes_test.dart` (22 then 20) | Rejecting bad input | KEEP, 2 DELETED | Repeated `money_format_test.dart` |
| `schema_v2..v5_test.dart` (32) | Updating saved data | KEEP | Guards real data |
| `add_expense*`, `comments_history`, `phase6_repository`, `repository_stream`, `people_phone`, `group_*`, `non_group`, `balances`, `friend_detail`, `search`, `settlement_history` | Screens and saving | KEEP | Each checks its own behaviour |
| `format_test.dart`, `money_format_test.dart`, `expense_diff_test.dart`, `export_builder_test.dart`, `settings_test.dart` | Display, export, settings | KEEP | Fast, real rules |
| `widget_test.dart` (2) | App starts, main button | KEEP | Not the template test |

Slowest non-picture tests (first use of fonts and database): about 2 s for the "By shares" label
test, about 1.4 s for a payment delete and a tab switch. No test was skipped or loosened.

Flaky tests: none seen. The 248 non-picture tests ran three times in one job, each in a different
random order, and passed every time (about 24 s of test time per run). After the changes CI runs
248 tests on Ubuntu and 196 screen checks on Windows.

## Speed

No phone here, so frame times and start-up time were not measured.

| What | Before | After | How |
|---|---|---|---|
| Friend balances (20 friends, 8 groups, 600 expenses) | 59 to 63 ms | 8 to 19 ms | `test/friends_speed_test.dart`, both in the same run, two CI runs. "Before" is the calculation alone, "after" includes reading the database, so the gain is at least this |
| Screen checks in CI | 164 s, 336 tests | 91 s, 196 tests | Repeated dark runs removed |

Also read, not measured: the groups list works out each group once already, so it was left alone.

## Not checked

- Anything on a real phone: camera, QR scan, contacts, share sheet, keyboard covering fields.
- A real Supabase project. The local test uses stand-ins for `auth` and the API roles.
- Back and rotate keeping typed text.
