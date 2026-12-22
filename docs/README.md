# SplitMate docs

Start with [product/MASTER_PLAN.md](product/MASTER_PLAN.md) for what the app is, [engineering/DECISIONS.md](engineering/DECISIONS.md) for what was decided, and [design/COLOR_THEME.md](design/COLOR_THEME.md) for the look.

## product/
- [MASTER_PLAN.md](product/MASTER_PLAN.md) — full product and development plan (some sections superseded; see the note at the top)
- [FEATURES.md](product/FEATURES.md) — every feature and page by version (V1-V4) with status
- [FUTURE_IDEAS.md](product/FUTURE_IDEAS.md) — things considered and deliberately not built yet
- [REMARKS.md](product/REMARKS.md) — user feedback notes from 2026-09-26 (done)

## engineering/
- [ARCHITECTURE.md](engineering/ARCHITECTURE.md) — layers, stack, data model, balance engine, sync readiness
- [DECISIONS.md](engineering/DECISIONS.md) — all decisions in one table (G, R, L, S, A ids)
- [sessions.md](engineering/sessions.md) — session history (kept as history)
- plans/
  - [2026-09-26-groups-redesign-and-add-expense.md](engineering/plans/2026-09-26-groups-redesign-and-add-expense.md)
  - [2026-09-26-refactoring.md](engineering/plans/2026-09-26-refactoring.md) — Phase 1 half done
  - [2026-10-24-mobile-fix-plan.md](engineering/plans/2026-10-24-mobile-fix-plan.md) — current plan: docs, Emerald theme, mobile polish
  - [2026-10-25-phase6-screens.md](engineering/plans/2026-10-25-phase6-screens.md) — Phase 6 screen specs (built)
  - [2026-10-25-gap-audit.md](engineering/plans/2026-10-25-gap-audit.md) — gaps + improvements list
- [IOS_RELEASE.md](engineering/IOS_RELEASE.md) — how to get the app on iPhones (Codemagic + TestFlight)

## design/
- [COLOR_THEME.md](design/COLOR_THEME.md) — final Emerald palette, light and dark (source of truth)
- [tokens.css](design/tokens.css) — the same tokens as CSS variables for the HTML mockups
- [AGENT_BRIEF.md](design/AGENT_BRIEF.md), [SHARED_RULES.md](design/SHARED_RULES.md) — rules for agents editing mockup screens
- mockups/ — the two big single-file UI bundles (not in git)
- screens/ — 67 editable screen templates; shots/ — screenshots; tools/ — build.sh, shot.sh, pack.py, retheme.py (run from the repo root, e.g. `bash docs/design/tools/shot.sh Main,Friends dark`)
- brand/ — logos, logo ideas, palettes/ (old palette images)
- diagrams/ — app flow (.excalidraw, .mmd, .png, .svg)
- archive/ — reviews/ (A-E) and screens_original/ (pre-retheme screens)

## reference/
Splitwise screenshots used as visual reference (not in git).

## Elsewhere
- `splitmate_flutter_ShadCn/BRAND_AND_UI_DIRECTION.md` — older brand doc (forui, Warm Minimal). Superseded by [COLOR_THEME.md](design/COLOR_THEME.md) and [DECISIONS.md](engineering/DECISIONS.md) A1-A2. The ShadCn folder is to be removed after the user OKs it.
