# Add to SpendWise (SM-31, built)

"Add to SpendWise" on an expense or a payment, and on the SnackBar after saving one, opens
SpendWise 2 with the entry filled in. Nothing is saved there until the user taps Save. Android only.

- An expense sends the total, what you paid and your share. The share alone would be wrong: paying
  ₹1,800 for lunch takes ₹1,800 out of your account, ₹450 of it is spent and ₹1,350 is owed to you.
- A payment sends the amount, in or out, and the other person's name. It is not spending.
- Link format (`spendwise://split?...`, money in paise): `lib/domain/spendwise_link.dart`.
  SpendWise uses `ref` and `rev` to notice a repeat or an edit.
- A payment split over several groups has no SnackBar button: sending the total and later one of
  its parts would count twice. Each part has the button on its own page.
- A delete in SplitMate is not sent.
