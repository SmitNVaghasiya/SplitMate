# SplitMate Tasks

Tick `[x]` as you go. Full plan: `docs/engineering/plans/2026-10-24-mobile-fix-plan.md`.
New session? Tell Claude: "read TASKS.md and continue from the first unchecked item".

Status on 2026-10-25 (final pass): all phases done in code. `flutter analyze` 0 issues, `flutter test` 565/565 green. Screenshot test: 28 screens × 3 sizes × text 1.0/1.3 × light/dark, no overflows. Login + sync, QR join, comments + history, export built (pending device and 2-account test). Switching screenshot checks to golden tests.
(Earlier status 2026-10-24: 3 of 9 phases done.)
Priority (your call): **features first, visual touch-ups later.** Android + iOS (friends use iPhones).

---

## ⏳ Waiting on you

- [ ] Commit the Emerald theme work (command at the bottom of this file)
- [x] Delete old `colors.dart` + Lato fonts (done)
- [x] Delete `splitmate_flutter_ShadCn/` (you did it)
- [x] Remove `linux/`, `macos/`, `web/`, `windows/`; keep `ios/` (done)
- [x] Package upgrades: you did them, kept
- [ ] Old sage palette images in `docs/design/brand/palettes/`: keep or delete?
- [x] Tested release build on Samsung: looks right, needs touch-ups later
- [ ] Some files were staged with `git add` by an agent — review with `git status` before committing
- [ ] `docs/engineering/zz_capture_harness.dart.txt` is unused once `screenshots_test.dart` is final — keep or delete?
- [ ] Test the overnight build on the Samsung (Phases 2–6, nothing device-tested yet)
- [ ] Review the overnight decisions in `docs/engineering/DECISIONS.md` (A11–A16, marked "user to review")
- [ ] iOS: Apple Developer account ($99/yr, needed for TestFlight via Codemagic). See `docs/engineering/IOS_RELEASE.md`
- [ ] Commit Phases 2–6 after your device test (nothing committed yet)
- [ ] Roll the Supabase secret key and the other pasted test keys (AWS first)
- [ ] `splitmate_flutter/test/screenshots_out/` is removable (delete after your OK)
- [ ] Two-account sync test on real Supabase (sign in on two phones, check sync both ways)

---

## ✅ Done

### Step 0: Compare both apps
- [x] Screenshots of all 14 screens of both apps (compare page: https://claude.ai/artifact/SSgDQt7bKQpjEsCsUdLcpx)
- [x] Decision: keep `splitmate_flutter`, port ShadCn's color system + Inter, no forui

### Phase D: Organize docs
- [x] All docs moved into one `docs/` tree (product, engineering, design, reference)
- [x] `docs/engineering/DECISIONS.md` created (60 decisions in one table)
- [x] Stale docs updated (colors, font, splits, Supabase), README links fixed
- [x] `.gitignore` fixed (docs tracked; big mockups, shots, screenshots, screens_original ignored; `.claude/agents/` tracked)
- [x] Committed by you (8c4d3ef)

### Phase 1: Emerald theme
- [x] `docs/design/COLOR_THEME.md` written (your table, rules)
- [x] `tokens.dart` + new `theme.dart`, light + dark + follow system
- [x] Inter font, every old color replaced, hardcoded white fixed
- [x] Dark mode: dark-green text on green buttons
- [x] Add expense font bug, Choose payer overflow, "Room SQLite" text fixed
- [x] Account screen grouped-card look (no forui)

### Setup
- [x] `CLAUDE.md` (project rules for every session/agent)
- [x] Agents: `screen-fixer`, `flutter-verifier`, `docs-keeper` in `.claude/agents/`

---

## 🔜 Next (in this order)

▶ **Resume here (2026-10-25, final pass):** all phases done in code, 565/565 tests green. Next, in order: (1) user device test on the Samsung; (2) commit, after your approval; (3) two-account sync test on real Supabase; (4) Later items: recurring, multi-currency, push reminders, receipt scan; (5) gap-audit leftovers: `create_group` drift import, `groups_screen` sums, `adjust_split` shares total helper, history summary stores ₹. Mockup diffs left: decimals display, group detail "Who owes you / Simplified" layout. Decisions: DECISIONS.md A11–A26.

**A. Features first**

### Tooling
- [x] Make the screenshot test permanent (`test/screenshots_test.dart`): every screen, 3 phone sizes, normal + large text, light + dark, fails on overflow

### Phase 4: Money + sync-ready data
- [x] Money stored as whole paise (schema v3) with migration
- [x] createdAt / updatedAt / deletedAt on every table, set automatically
- [x] Delete = soft delete; lists hide deleted rows
- [x] Migration test v2 → v3, balance tests in paise

### Phase 5: Logic out of screens
- [x] `AddExpenseController`
- [x] `SettleUpController`

### Phase 6: Missing screens (from mockups)
- [x] Group settings: edit, delete (only when settled), add/remove member
- [x] Balances page
- [x] Settlement history + edit/delete payment
- [x] Delete friend (blocked while balance not zero)
- [x] Theme picker (light / dark / system) and Currency picker that work
- [x] Activity: date headers, tap a payment to open it
- [x] Friend detail: balance per group
- [x] Global search

**B. Then touch-ups (visual + phone polish)**

### Phase 3: Phone fixes, screen by screen vs mockup
- [x] Long names never break layout (create group, group detail, all rows)
- [x] Keyboard never covers fields; adjust-split fields full width
- [x] No raw error text shown; deleted group closes with a message (no endless spinner)
- [x] Buttons ≥48dp, screen-reader labels on icon buttons
- [x] Remove dead buttons on Account
- [x] Add expense uses the shared top bar
- [x] Large phone text (1.3×) works on every screen (checked at 360 wide; top-bar title clipping and create-group chips fixed)

### Phase 2: Shared helpers
- [x] Indian number format everywhere (₹1,23,456.50), incl. Settle up "₹ 1200.00"
- [x] Remove duplicate money formatting / box styles (group_detail, expense_detail, group_widgets, paid_by, non_group, create_group)
- [x] Split `shared_widgets.dart` (582 lines) into smaller files
- [x] One "Add expense" button style; lists get bottom space so it never covers the last row
- [x] Shared error, empty and loading views
- [x] Sheets with handle + close ✕, styled switches/radios

### Phase 7: Polish
- [x] Amount as the main focus on detail screens, spacing instead of boxes
- [x] Compare every screen with the mockup, final screenshots light + dark (left: decimals display, group detail "Who owes you / Simplified" layout)

---

## 🌱 Later (own plan each)
- [x] Login (email OTP) + sync with Supabase. Built 2026-10-25, test with two real accounts (see supabase plan Status)
- [x] Join group by QR code / invite link. Built (signed-in QR carries the server invite)
- [x] Comments on expenses + edit history. Built (schema v4)
- [ ] Recurring expenses
- [ ] Multi-currency
- [x] Export CSV / PDF. Built (device test pending)
- [ ] Push reminders
- [ ] Receipt scan (future)

---

## Every phase ends with
1. `flutter analyze` 0 issues, `flutter test` green
2. Screenshots checked light + dark
3. You test on the Samsung
4. You approve, then commit
