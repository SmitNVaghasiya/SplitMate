# Idea: send your share to SpendWise (SM-31)

**Problem, and who has it.** The owner tracks personal spending in SpendWise. A ₹1,800 lunch split
four ways should count there as ₹450 spent, and today it has to be typed again.

**How it works.**
1. Open an expense in SplitMate. A "Add my share to SpendWise" row appears under the split.
2. Tap it. Android's share sheet opens with a short line: `SplitMate | 450.00 | Beach shack lunch | 2026-12-28`.
3. Pick SpendWise. It opens its "add expense" form, filled in. Nothing is saved until the user taps Save.

**Screens.** SplitMate: one row on the expense page (icon, label). SpendWise: its normal add form.

**Data and code.** No database change in either app.
- SplitMate: `lib/ui/screens/expense_detail_screen.dart` (row), a small formatter next to
  `lib/domain/export_builder.dart`, `share_plus` (already installed).
- SpendWise: receive shared text (`ACTION_SEND`, `text/plain`) and prefill the form. SpendWise's own
  code was not looked at, so what it needs is not known yet.

**What could go wrong.** Sending twice counts the money twice (SpendWise should warn when the same
amount, note and date already exist). Editing or deleting the expense later does not update
SpendWise. The whole amount instead of the share would be wrong: send only the user's share.

**Smallest first version.** Only the SplitMate row that shares the text. It is already useful for
pasting anywhere, and SpendWise can learn to read it later.

**Tests.** The text for an equal split, an unequal split and an expense the user paid but is not in
(share 0: hide the row).

**Size.** SplitMate S, SpendWise M.

**Open questions.** Does SpendWise want this before it is finished (the task says after)? Should
settlements be sent too (probably not: they are not spending)?
