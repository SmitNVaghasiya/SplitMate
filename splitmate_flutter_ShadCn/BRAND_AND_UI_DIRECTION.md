# SplitMate: brand + UI library direction (thoughts only, no code)

## Context
The user wants three things: a logo, a calmer and more muted palette than the current Splitwise-like teal, and a component library (shadcn/forui) in `splitmate_flutter_ShadCn/`. The main `splitmate_flutter/` stays untouched. The ShadCn copy currently has a single theme file, `lib/ui/theme/theme.dart` (Material ThemeData, Lato font). The HTML mock covers about 60 screens: groups, friends, a full add-expense flow with 5 split modes, settle up, activity, account, empty/loading/error states, and future online features like login, OTP and comments.

## 1. Palette: go with Warm Minimal (light) + Dark Premium (dark)
I agree with ChatGPT's pick, with a few contrast fixes. I checked the numbers by hand:
- Sage `#557568` on cream `#F7F6F2` ≈ 4.7:1 ✅. White text on a sage button ≈ 5.1:1 ✅
- **Error `#A96862` on cream ≈ 4.0:1 ❌** for small text. Deepen it to about `#9A5A54`, or use it only for big amounts.
- **Secondary text `#777570` ≈ 4.2:1 ❌**. Darken it to about `#6B6964`.
- **Dark mode: white text on the `#719487` button ≈ 3.3:1 ❌**. Use dark text (`#111214`) on sage buttons in dark mode instead (≈ 5.6:1). The mockup gets this wrong.
- Red and green alone won't work for colorblind users. Always add a label ("owes you" / "you owe") or a +/− sign next to the amount. The HTML mock already does this, so keep it.
- Use sage sparingly: primary CTA, selected state, positive amounts, logo. Everything else stays neutral. This rule is what makes it look clean.
- Avatar colors: cut 12 down to about 8. Drop Indigo, Lavender and Lime because they're too saturated next to the sage.
- Font: move from Lato to **Inter** (or Geist). Turn on tabular figures (`FontFeature.tabularFigures`) for money so the columns line up.
- Skip Charcoal+Sand (the olive brand color looks muddy) and Cool Minimal (looks generic).
- The ui-ux-pro-max design-system query came back with a generic "cyan wellness" palette, so I ignored it. Its Flutter rules still apply: tokens go through ThemeData/ColorScheme, and dark mode is required.

## 2. Logo: #2 Split Coin (runner-up: #1 Split S)
- Coin = money, the cut = split. You get it at a glance and it holds up at 16px (favicon, notifications).
- It works as flat monochrome: charcoal on cream, cream on charcoal. That's the real test.
- Refine it into a circle cut by a slight diagonal gap into two unequal halves, one sage and one charcoal. The unequal halves hint at "uneven split".
- Reject: Two People and Receipt (too detailed at small sizes), Chat Bubble (reads like a messaging app), Percentage (coral is off-palette), House (too narrow), Circle-of-dots (reads like a loading spinner), M Monogram (the product is SplitMate, and the S matters more).
- The wordmark "SplitMate" in Inter SemiBold with no two-tone coloring is cleaner than the "Split**Mate**" split color.

## 3. UI library: pick ONE, and make it **forui**
- **forui**: mobile-first, minimal (zinc-style), good fit for this app. It has FTile/FTileGroup (settings lists, balance rows), FSheet (category, date, note and payer sheets), FTabs (Expenses/Balances/Members), FSelectMenuTile, FAvatar, FBadge, FTextField, FButton, FDialog, FToast. Theming is token-based, so the palette above maps straight into `FThemeData`.
- **shadcn_ui (nank1ro)**: faithful port, but more web/desktop-leaning (hover-heavy). Its strong spots are forms and date pickers. Fine as a second choice, but not both.
- **Don't mix component kits.** Two theme systems means drift between them, two sets of tokens, and a bigger app. Material is still underneath (go_router, dialogs), so fill gaps with themed Material widgets.
- Small helpers that aren't component kits are fine: `lucide_icons_flutter` (matches the shadcn look and replaces cupertino/material icons) and maybe `flutter_animate` later, only if you need it.
- Screens where the library pays off most: the Account/settings lists (tiles), all bottom sheets in the add-expense flow, the split tabs, and the empty/loading/error states.

## Suggested next steps (when you're ready to build)
1. Put the tokens in one file: rewrite `lib/ui/theme/theme.dart` to output both Material `ThemeData` and `FThemeData` from the same color constants.
2. Wrap the app root in `FTheme` and swap in Inter.
3. Migrate one screen first (Account/settings is the easiest win) to prove the look, then move to the add-expense sheets.
4. Draw the logo as SVG and generate app icons with `flutter_launcher_icons`.

## Verification
- `flutter run` on the ShadCn copy, then look at the Account screen in light and dark mode.
- Check contrast on the real screens with a contrast checker.
- Look at the logo at 16, 48 and 1024 px, in monochrome.
