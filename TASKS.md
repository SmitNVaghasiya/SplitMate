# SplitMate Tasks

Tick `[x]` as you go. Full plan: `docs/engineering/plans/2026-10-24-mobile-fix-plan.md`.
New session? Tell Claude: "read TASKS.md and continue from the first unchecked item".

Status on 2026-10-24: **3 of 9 phases done**, about **38 tasks left**.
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

**A. Features first**

### Tooling
- [ ] Make the screenshot test permanent (`test/screenshots_test.dart`): every screen, 3 phone sizes, normal + large text, light + dark, fails on overflow

### Phase 4: Money + sync-ready data
- [ ] Money stored as whole paise (schema v3) with migration
- [ ] createdAt / updatedAt / deletedAt on every table, set automatically
- [ ] Delete = soft delete; lists hide deleted rows
- [ ] Migration test v2 → v3, balance tests in paise

### Phase 5: Logic out of screens
- [ ] `AddExpenseController`
- [ ] `SettleUpController`

### Phase 6: Missing screens (from mockups)
- [ ] Group settings: edit, delete (only when settled), add/remove member
- [ ] Balances page
- [ ] Settlement history + edit/delete payment
- [ ] Delete friend (blocked while balance not zero)
- [ ] Theme picker (light / dark / system) and Currency picker that work
- [ ] Activity: date headers, tap a payment to open it
- [ ] Friend detail: balance per group
- [ ] Global search

**B. Then touch-ups (visual + phone polish)**

### Phase 3: Phone fixes, screen by screen vs mockup
- [ ] Long names never break layout (create group, group detail, all rows)
- [ ] Keyboard never covers fields; adjust-split fields full width
- [ ] No raw error text shown; deleted group closes with a message (no endless spinner)
- [ ] Buttons ≥48dp, screen-reader labels on icon buttons
- [ ] Remove dead buttons on Account
- [ ] Add expense uses the shared top bar
- [ ] Large phone text (1.3×) works on every screen

### Phase 2: Shared helpers
- [ ] Indian number format everywhere (₹1,23,456.50), incl. Settle up "₹ 1200.00"
- [ ] Remove duplicate money formatting / box styles (group_detail, expense_detail, group_widgets, paid_by, non_group, create_group)
- [ ] Split `shared_widgets.dart` (582 lines) into smaller files
- [ ] One "Add expense" button style; lists get bottom space so it never covers the last row
- [ ] Shared error, empty and loading views
- [ ] Sheets with handle + close ✕, styled switches/radios

### Phase 7: Polish
- [ ] Amount as the main focus on detail screens, spacing instead of boxes
- [ ] Compare every screen with the mockup, final screenshots light + dark

---

## 🌱 Later (own plan each)
- [ ] Login (phone OTP) + sync with Supabase
- [ ] Join group by QR code / invite link
- [ ] Comments on expenses + edit history
- [ ] Recurring expenses
- [ ] Multi-currency
- [ ] Export CSV / PDF
- [ ] Push reminders
- [ ] Receipt scan (future)

---

## Every phase ends with
1. `flutter analyze` 0 issues, `flutter test` green
2. Screenshots checked light + dark
3. You test on the Samsung
4. You approve, then commit
