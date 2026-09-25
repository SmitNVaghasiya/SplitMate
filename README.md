# SplitMate

A minimal app to split shared expenses with friends and groups, see who owes whom, and settle up.
Built with Flutter. Works offline; all data is stored on the device.

> Status: in development. The data layer (database, balance engine, repository) is done and tested. The UI is being built.

Full product and design spec: [SplitMate_Master_Project_Plan.md](SplitMate_Master_Project_Plan.md)
Features, pages and status (V1 to V4): [FEATURES.md](FEATURES.md)
Code structure: [ARCHITECTURE.md](ARCHITECTURE.md)

## V1 features

**Groups**
- Create and edit groups with a name, type and icon
- Add people, remove people, view members
- Group balance and expense history

**People**
- Add people by typing a name; no account or contact permission needed

**Expenses**
- Group and non-group expenses
- Description, amount, payer, participants, category, date, optional note
- Split equally, by exact amounts, or by percentage
- Edit or delete an expense; all balances recalculate

**Balances**
- "You are owed" and "You owe" totals
- Balances per friend and per group
- Optional debt simplification

**Settle up**
- Full or partial settlement, optional payment method (UPI, cash, other) and note
- Record money received
- Settlement history

**App**
- Bottom navigation: Groups, Friends, Activity, Account
- Activity feed, lightweight search
- Account preferences: currency (INR default), theme (dark, light, system)
- Dark-first charcoal and mint design

## Not in V1

Phone contact import, receipt scanning, payments or UPI integration, recurring expenses, multi-currency, reports and export, AI features.

## Run

Requires the Flutter SDK and an Android phone or emulator.

```bash
cd splitmate_flutter
flutter pub get
flutter run
```

Run tests:

```bash
cd splitmate_flutter
flutter test
```
