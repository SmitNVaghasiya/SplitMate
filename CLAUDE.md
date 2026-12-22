# SplitMate

Splitwise-style expense splitter for the user's own friend group (not for Play Store). Flutter, Android first. Test phone: Samsung SM G781B over USB.

**Task list: `TASKS.md` at the root.** Continue from the first unchecked item; tick items when done.

## Layout
- `splitmate_flutter/` — the app (the only one we work on).
- `docs/` — all docs. Start at `docs/README.md`.
  - Colors: `docs/design/COLOR_THEME.md` (Emerald, source of truth).
  - Decisions: `docs/engineering/DECISIONS.md`. Current plan: `docs/engineering/plans/2026-10-24-mobile-fix-plan.md`.
  - Design target: v2 mockup screens `docs/design/screens/*.html`, rules `docs/design/SHARED_RULES.md`.
  - Features + status: `docs/product/FEATURES.md`. Architecture: `docs/engineering/ARCHITECTURE.md`.

## Commands (run inside splitmate_flutter/)
- Flutter: `/f/programs/flutter/bin/flutter` (3.50.4) in Git Bash; `flutter` in PowerShell.
- `flutter analyze` — must be 0 issues.
- `flutter test path/to/file_test.dart` — during work run only the affected test files. Full `flutter test` once at the end.
- `flutter test test/screenshots_test.dart` — overflow check + golden visual check (`test/goldens/`). Accept intended UI changes: add `--update-goldens`.
- Codegen after table changes: `dart run build_runner build --delete-conflicting-outputs`.
- Python: `uv run python`, never bare `python`.
- Gradle stuck: `cd android; ./gradlew --stop; flutter clean`.

## Code rules
- Stack: drift (DB), Riverpod 3 without codegen, go_router (`Routes.*` helpers only).
- Layers: UI → providers → `SplitmateRepository` → `BalanceEngine` (pure Dart) → drift. Screens never import drift or `AppDatabase`.
- All money math lives in `lib/domain/balance_engine.dart`; every change there needs a test.
- Colors only from `context.tokens` (`lib/ui/theme/tokens.dart`). No hex, no `Colors.white` in screens. Text on brand fills uses `onBrand` (dark green in dark mode). `brandBright` is fill only, never text.
- `pos`/`neg` only for money direction, always with words ("you owe", "owes you"). Validation uses `danger`.
- Import `package:material_ui/material_ui.dart`, never `package:flutter/material.dart` (deprecated). On-screen dates use `appNow()` (`lib/domain/clock.dart`) so goldens stay stable.
- Font Inter, tabular figures for amounts. No forui, no new UI kit.
- Every `AsyncValue` uses `.when(...)`, never shows raw `$error` to the user.
- Mobile: tap targets ≥48dp, names in Rows get `Expanded` + ellipsis, forms handle the keyboard, must not overflow at 360 wide or text scale 1.3.
- Keep it simple: smallest diff that works, no speculative abstractions.

## Git
- Ask the user before any commit, push, or delete (files, folders, branches). Status/diff/log are fine.
- Unused files: list them for the user, don't delete.

## Milo tasks (the owner's task tracker)
Project **"SplitMate"** in Milo (workspace Side Projects). A SessionStart hook (`.claude/settings.local.json`) prints the open tasks at the start of every session: work top to bottom, LATE first. All commands run from `C:/Users/smitv/OneDrive/Desktop/Projects/Project_Manager/Backend`.
- **Read one task** (steps + checks): `node C:/Users/smitv/Downloads/milo-import/_milo-tasks.mjs "SplitMate" <number>`
- **Write:** put a small JSON in the scratchpad, run `node C:/Users/smitv/Downloads/milo-import/_project-sync.mjs <file>` (dry run), then the same with `--go`. Title match is exact (case-insensitive); only the fields you give change.
  - **Fix or progress on an existing task → a note on that task**, never a new task: `{"project":"SplitMate","tasks":[{"title":"<exact title>","note":"Fixed X in commit abc1234","status":"testing"}]}`. Use `testing` until the owner confirms, `done` after.
  - **New bug or new work → a new task:** `{"title":"Fix: …","status":"todo","priority":"high","due_date":"YYYY-MM-DD","label":"Bug","description":"<p>steps, check</p>"}`. Labels in use: Launch, Bug, Later, Ideas, Not doing.
  - Never delete; tasks that no longer apply get `canceled`. Don't edit `_project-sync.mjs` (the Milo session owns it).
- Milo replaces nothing in the repo: the repo's own TODO/STATUS files stay the detailed source; Milo is the ordered list with dates.

## Done means
1. `flutter analyze` 0 issues, full `flutter test` green (once, at the end).
2. Screens changed → golden test passes. On failure open only the diff images in `test/failures/` for the failed screens (never review all PNGs); if the change is intended, view the diff then run `--update-goldens`.
3. Docs touched by the change updated (FEATURES status, DECISIONS if a decision changed).
