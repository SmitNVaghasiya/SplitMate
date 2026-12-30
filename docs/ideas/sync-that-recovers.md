# Idea: sync that cannot get stuck (SM-51)

**Built 2026-12-30** (A38), except point 4. Point 3 changed: the code stays, but someone who was
removed can only ask to join.

**Problem, and who has it.** One row the server refuses stops the whole sync run, every time, from
then on. It happens to someone removed from a group. Separately, an expense and its shares are
uploaded one after the other, so a cut connection leaves them out of step for the others.

**How it works.**
1. A batch is refused (not a network error): upload it row by row, note the refused ones, carry on,
   and still download.
2. If the refused rows belong to a group this account can no longer read, mark that group on the phone
   as "You left this group": read only, with a button to remove it.
3. Removing a member gives the group a new invite code, so the old QR no longer works.
4. One server function saves an expense and its shares in one transaction.

**Screens.** A line on the group page: "You are no longer in this group." Account > Sync shows "2
changes could not be uploaded".

**Data and code.** `lib/data/sync/sync_service.dart` (`_push`), `remote_api.dart`,
`supabase/schema.sql` (a `save_expense` function, a new code in a trigger on member removal), maybe
a local column or preference for the "left" mark.

**What could go wrong.** Skipping a row that should have been retried loses it for the group. Only
skip on a permission refusal, keep the row on the phone, and retry it on "Full resync".

**Smallest first version.** Step 1 alone: nothing gets stuck any more.

**Tests.** `test/sync_service_test.dart` with a fake server that refuses one row;
`supabase/test/rls_test.sql` for the code change and the function.

**Size.** Step 1 S, all of it L.

**Open questions.** May sync skip a refused row? Should the removed person keep a read-only copy?
