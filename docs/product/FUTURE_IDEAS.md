# Future Ideas

Things considered and deliberately not built yet. Not scheduled into any version; promote into a version's plan when there's a real need.

- **Group cover photo upload** — let the user pick an image for a group. The generated thumbnail (`GroupThumbnail`, seeded by group id) stays the default when no photo is set.
- **Split receipt** — attach a receipt photo and OCR it to prefill the expense amount. Splitwise shows a "Split receipt" button above its Add Expense FAB.
- **Money as paise integers** — (decided 2026-10-24: part of schema v3, see [DECISIONS.md](../engineering/DECISIONS.md) A4/A5) migrate amount columns from `RealColumn` (double) to `IntColumn` (paise) so devices agree exactly once sync exists. Needs a schema migration and should land before V2, ideally before other v2+ migrations pile up.
- **A real v1→v2 migration test** — `test/schema_v2_test.dart` currently only round-trips the v2 columns (`People.phone`, `ExpenseParticipants.paidAmount`, `ExpenseParticipants.splitInput`) on a fresh v2 database. It does not open a genuine v1 database file and run `MigrationStrategy.onUpgrade` against it, so an actual upgrade path from an installed v1 app is unverified.
- **Contacts permission re-check** — `loadDeviceContacts()` caches a denial in memory for the app session. If the user grants contacts access from system Settings after denying it in-app, SplitMate won't notice until the app is restarted.
