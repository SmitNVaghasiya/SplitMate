# SplitMate

Splitwise-style expense splitter for the user's own friend group (not for Play Store). Flutter, Android first. Test phone: Samsung SM G781B over USB.

**Task list: `TASKS.md` at the root.** Continue from the first unchecked item; tick items when done.

## Layout
- `splitmate_flutter/` — the app (the only one we work on).
- `splitmate_flutter_ShadCn/` — old restyle copy, read-only, to be removed after user OK.
- `docs/` — all docs. Start at `docs/README.md`.
  - Colors: `docs/design/COLOR_THEME.md` (Emerald, source of truth).
  - Decisions: `docs/engineering/DECISIONS.md`. Current plan: `docs/engineering/plans/2026-10-24-mobile-fix-plan.md`.
  - Design target: v2 mockup screens `docs/design/screens/*.html`, rules `docs/design/SHARED_RULES.md`.
  - Features + status: `docs/product/FEATURES.md`. Architecture: `docs/engineering/ARCHITECTURE.md`.

## Commands (run inside splitmate_flutter/)
- Flutter: `/f/programs/flutter/bin/flutter` (3.47.7) in Git Bash; `flutter` in PowerShell.
- `flutter analyze` — must be 0 issues.
- `flutter test` — all must pass.
- Codegen after table changes: `dart run build_runner build --delete-conflicting-outputs`.
- Python: `uv run python`, never bare `python`.
- Gradle stuck: `cd android; ./gradlew --stop; flutter clean`.

## Code rules
- Stack: drift (DB), Riverpod 3 without codegen, go_router (`Routes.*` helpers only).
- Layers: UI → providers → `SplitmateRepository` → `BalanceEngine` (pure Dart) → drift. Screens never import drift or `AppDatabase`.
- All money math lives in `lib/domain/balance_engine.dart`; every change there needs a test.
- Colors only from `context.tokens` (`lib/ui/theme/tokens.dart`). No hex, no `Colors.white` in screens. Text on brand fills uses `onBrand` (dark green in dark mode). `brandBright` is fill only, never text.
- `pos`/`neg` only for money direction, always with words ("you owe", "owes you"). Validation uses `danger`.
- Font Inter, tabular figures for amounts. No forui, no new UI kit.
- Every `AsyncValue` uses `.when(...)`, never shows raw `$error` to the user.
- Mobile: tap targets ≥48dp, names in Rows get `Expanded` + ellipsis, forms handle the keyboard, must not overflow at 360 wide or text scale 1.3.
- Keep it simple: smallest diff that works, no speculative abstractions.

## Git
- Ask the user before any commit, push, or delete (files, folders, branches). Status/diff/log are fine.
- Unused files: list them for the user, don't delete.

## Done means
1. `flutter analyze` 0 issues, `flutter test` green.
2. Screens changed → screenshots light + dark checked (see `.claude/agents/flutter-verifier.md`).
3. Docs touched by the change updated (FEATURES status, DECISIONS if a decision changed).
