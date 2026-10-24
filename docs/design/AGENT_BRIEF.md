# SplitMate HTML mock: brief for design agents

## What this is
`SplitMate — full app UI (1).html` in the project root is a bundle of 67 phone screens (390px wide). Each screen is unpacked into
`docs/design/screens/<Name>.html`. Those files are the only ones you edit. Each is plain HTML with inline styles, rendered by a runtime.
The `<x-dc>` and `<helmet>` wrappers and the `href="Xxx.dc.html"` links must stay as they are.

The screens were already moved mechanically from the old Splitwise-like dark teal to the new brand:
- **Colours:** always `var(--token)`, defined in `docs/design/tokens.css` (injected into each screen's `<helmet>`). Light + dark (via `prefers-color-scheme`) now use the Emerald palette in `docs/design/COLOR_THEME.md` (tokens.css re-based 2026-10-24; the original brief said Warm Minimal sage + Dark Premium). **Never write a raw hex or rgb colour.** Use a token. If a genuinely new role is needed, report it (don't invent one): I own `tokens.css`.
- **Font:** Inter. The weights available are 400, 700 (renders Inter SemiBold) and 900 (renders Inter Bold). Tabular numbers are on globally.

## Brand rules (decided by the user, do not re-litigate)
- Sage (`--brand`) is used sparingly: the primary CTA, selected state, positive amounts, links, and the logo. Everything else stays neutral.
- Money direction is never shown by colour alone. Always pair it with the text "you are owed / you owe / owes you" or a sign.
- Avatar/group colours are only `--av-sage --av-blue --av-sand --av-rose --av-terracotta --av-mint --av-sky --av-peach`, with `--on-accent` text/icon.
- Calm, minimal, clean. No gradients, glows, glassmorphism or emoji icons. Keep the existing stroke-icon style (24 viewBox, 1.8 stroke).
- Touch targets ≥ 44px. Body text ≥ 13px (secondary ≥ 12px). Contrast ≥ 4.5:1 for text in **both** themes.

## Logo (use exactly this, wherever the app shows its logo, e.g. Login, ProfileSetup, DownloadQr, AccountOnline, Account/About)
Mark (Split Coin). Scale it via width/height:
```html
<svg width="56" height="56" viewBox="0 0 32 32" aria-label="SplitMate logo" role="img"><path d="M14.5 2.1A14 14 0 0 0 5.2 25.3L14.5 16.4Z" fill="var(--logo-sand)"/><path d="M14.5 16.4L5.2 25.3A14 14 0 0 0 14.5 29.9Z" fill="var(--logo-olive)"/><path d="M17.5 2.1A14 14 0 0 1 17.5 29.9Z" fill="var(--logo-sage)"/></svg>
```
Wordmark (two-tone, as the user chose): `<span style="font-weight:900;letter-spacing:-0.4px;color:var(--text)">Split<span style="color:var(--brand)">Mate</span></span>`
Remove old placeholder logos (e.g. the ⇄ arrows in a green tile on Login).

## Preview your work (always check light AND dark)
From the project root (`C:\Users\smitv\OneDrive\Desktop\Projects\splitmate`), in the Bash tool:
```
bash docs/design/tools/shot.sh Login,Otp,ProfileSetup          # -> docs/design/shots/Login.png
bash docs/design/tools/shot.sh Login,Otp,ProfileSetup dark     # -> docs/design/shots/Login-dark.png
```
Use at most 4 screens per shot, then open the PNG with the Read tool. Put YOUR first screen name first so your files don't collide with other agents' shots.
Python is `uv run python` (never bare python).

## Out of scope
- Do not touch other agents' screens, `docs/design/tokens.css`, `docs/design/tools/*`, the original bundle, or any Flutter code.
- Don't add screens, and don't change a screen's size/flow or its product behaviour/copy meaning. Fixing typos and clarity in copy is fine.
