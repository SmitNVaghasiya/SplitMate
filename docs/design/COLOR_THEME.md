# SplitMate Color Theme: Emerald

The single source of truth for app colors. The Flutter code mirrors this file in
`splitmate_flutter/lib/ui/theme/tokens.dart`. Change a color here first, then in that file.

Dark background is `#14171A` (lifted from `#0F1113`, which looked too heavy). To use the darker
one, swap only `bg`, `surface` and `surface-2` in the dark column.

## Tokens

| Token | Light | Dark | Use |
|---|---|---|---|
| bg | #F8FAF9 | #14171A | Screen background |
| surface | #FFFFFF | #1C2024 | Cards, sheets, dialogs |
| surface-2 | #F1F5F3 | #252A2E | Dividers, pressed rows, category icon tiles |
| nav | #FFFFFF | #1C2024 | Bottom nav bar |
| border | #E3E8E6 | #30363A | Card and row borders |
| text | #0F1A15 | #F3F5F4 | Main text, titles |
| text-2 | #5B6762 | #A3ACA9 | Secondary text, labels |
| text-3 | #808A86 | #7E8784 | Hints, inactive tabs, settled-up groups |
| disabled | #B8C0BC | #4A5054 | Disabled buttons and fields |
| icon | #4A5550 | #B9C0BD | Default icon color |
| brand | #0B8457 | #34D399 | Buttons, links, active tab, toggles |
| on-brand | #FFFFFF | #062B1C | Text and icons on brand buttons |
| brand-bright | #22C55E | #34D399 | FAB, small accents only |
| on-brand-bright | #062B1C | #062B1C | Text on FAB |
| brand-soft | #E3F6EC | #173327 | Selected rows, active chips, balance box |
| pos (owes you) | #0B8457 | #4ADE80 | Positive amounts |
| neg (you owe) | #C2410C | #FB923C | Negative amounts |
| neg-soft | #FDEEE6 | #3A2416 | Background behind "you owe" highlights |
| danger | #DC2626 | #F87171 | Delete and reset text and icons |
| danger-solid | #DC2626 | #B91C1C | Delete button fill, with white text |
| danger-soft | #FDECEC | #3A1C1C | Delete warning backgrounds |
| scrim | rgba(15,26,21,0.40) | rgba(0,0,0,0.60) | Behind dialogs and sheets |

## Avatar and group colors

Same in light and dark, with white text.

| Token | Hex |
|---|---|
| av-green | #16A36A |
| av-blue | #3B82C4 |
| av-amber | #D08A2E |
| av-rose | #C2557A |
| av-violet | #7C5CC4 |
| av-teal | #0E9AA7 |
| av-coral | #D9603B |
| av-slate | #5B7083 |

## Rules

- **brand-bright is for fills only.** Never use it for text on white, because it is too faint to read.
- **In dark mode, `on-brand` is dark green, not white.** Never hardcode white text on a brand button; use `on-brand`. Hardcoded white becomes hard to read in dark mode.
- `pos` / `neg` are only for money direction. Validation errors use `danger`.
- Money direction is never shown by color alone; the words ("you owe", "owes you") always go with it.
- No hex literals in screens. Every color comes from the tokens.

## Font

Inter (bundled in `assets/fonts/`), with tabular figures for amounts so columns line up.
