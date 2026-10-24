# SplitMate

A minimal app to split shared expenses with friends and groups, see who owes whom, and settle up.
Built with Flutter. Works offline; all data is stored on the device. Cloud sync later via Supabase (decided, not built).

> Status: in development. The data layer (database, balance engine, repository) is done and tested. The UI is being built.

Docs index: [docs/README.md](docs/README.md)
Full product and design spec: [docs/product/MASTER_PLAN.md](docs/product/MASTER_PLAN.md)
Features, pages and status (V1 to V4): [docs/product/FEATURES.md](docs/product/FEATURES.md)
Code structure: [docs/engineering/ARCHITECTURE.md](docs/engineering/ARCHITECTURE.md)
Decisions: [docs/engineering/DECISIONS.md](docs/engineering/DECISIONS.md)
Colors: [docs/design/COLOR_THEME.md](docs/design/COLOR_THEME.md)

## V1 features

**Groups**
- Create and edit groups with a name, type and icon
- Add people, remove people, view members
- Group balance and expense history

**People**
- Add people by typing a name, or pick from phone contacts (optional permission)

**Expenses**
- Group and non-group expenses
- Description, amount, payer, participants, category, date, optional note
- Split equally, by exact amounts, by percentage, by shares, or by adjustment
- Multiple payers per expense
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
- Account preferences: currency (INR default), theme (light, dark, follow system)
- Emerald design, Inter font ([COLOR_THEME.md](docs/design/COLOR_THEME.md))

## Not in V1

Receipt scanning, payments or UPI integration, recurring expenses, multi-currency, reports and export, AI features.

## Project layout

```text
splitmate_flutter/   the Flutter app (lib/, test/)
docs/
  product/           master plan, features, future ideas, remarks
  engineering/       architecture, decisions, sessions, plans/
  design/            COLOR_THEME.md, tokens.css, mockups, screens, brand, diagrams
  reference/         Splitwise screenshots (not in git)
```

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
