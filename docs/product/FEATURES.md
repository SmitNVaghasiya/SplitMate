# SplitMate Features and Pages

This is the single source of truth for what SplitMate has, which version it belongs to, and its status.

- Product and design rules: [MASTER_PLAN.md](MASTER_PLAN.md)
- Code structure: [ARCHITECTURE.md](../engineering/ARCHITECTURE.md)
- Decisions: [DECISIONS.md](../engineering/DECISIONS.md) · Palette: [COLOR_THEME.md](../design/COLOR_THEME.md)
- Splitwise features we are not building live only in the V4 backlog below.

**Status:** `done` works end to end · `partial` screen or data exists, behaviour missing · `todo` not started.
**(SW)** = Splitwise has it too.

| Version | Theme |
|---|---|
| V1 | Offline app on one phone. Android + iOS. Data stored on the device (drift/SQLite). |
| V2 | Online: email-code login (A24), Supabase cloud sync (decided 2026-10-24), shared groups, invites, notifications. Needs schema v3 first (paise + createdAt/updatedAt/deletedAt). |
| V3 | Power features: multi-currency, recurring, receipt photo, advanced search, export. |
| V4 | Splitwise backlog. Not planned; promote into V1–V3 only if a real need appears. |

---

## Pages

### V1 pages

| Page | Route | Purpose | Status |
|---|---|---|---|
| Groups (tab) | `/groups` | Compact owed/owe summary, filter (All / Outstanding / you owe / owe you), group rows with generated thumbnails, settled-up groups grayed and hidden after 7 days, Non-group row, Start a new group. First steps card on new installs, until done or hidden (A32) | done |
| Friends (tab) | `/friends` | All people with net balance, add person | done |
| Non-group expenses | `/non-group` | People you have one-off (no group) balances with; tap opens Friend detail | done |
| Activity (tab) | `/activity` | Feed of expenses and settlements, newest first | done |
| Account (tab) | `/account` | Profile, preferences, help, about | done (pending device test) |
| Create Group | `/create-group` | Name, type, icon, members | done |
| Group Detail | `/group/:groupId` | Group balance, your own balances (tap to settle) with a "Simplified" chip, members, history; settings icon, "All balances" and history "See all" | done (pending device test) |
| Friend Detail | `/friend/:friendId` | Balance with one person, shared expenses, Settle Up / Add Money | done |
| Add / Edit Expense | `/add-expense`, `/expense/:id/edit` | Splitwise-style layout: "With you and:" picker, category, amount, paid-by/split sentence, date, note; 5 split types, multiple payers, guests | done |
| Expense Detail | `/expense/:expenseId` | Full expense, split breakdown, note, edit, delete | done |
| Settle Up | `/settle-up/:friendId` | Record a payment you made, full or partial, method, note | done |
| Add Money | `/add-money/:friendId` | Record money you received | done |
| Search | `/search` | Lightweight search over people, groups, expenses by name | done (pending device test) |
| Balances | `/group/:groupId/balances` | Splitwise-style per-person balance list for a group (who owes whom, "in total") | done (pending device test) |
| Settlement History | `/settlements` | List of past settlements per friend/group | done (pending device test) |
| Add to SpendWise | expense, payment, save SnackBar | Opens SpendWise 2 with your paid amount and share, or the payment, filled in. Android only | done (pending device test) |
| Contacts picker | `/friends` (sheet), Add Expense picker | Find friends by phone number from phone contacts (`flutter_contacts`), with a "Pick from contacts" sheet with search. Moved to V1 on 2026-09-26 | done |
| Empty / loading / error / success states | all pages | Shared `ErrorView` / `EmptyView` / `LoadingView` (master plan 29–32) | done (pending device test) |

### V2 / V3 pages

| Page | Version | Purpose | Status |
|---|---|---|---|
| Login / email OTP | V2 | Sign in with email + 6-digit code (Supabase). Optional; offline mode when no keys | done (pending 2-account test) |
| Profile setup | V2 | Name and avatar after first login | todo |
| Invite (friend / group) | V2 | Invite via WhatsApp / SMS / share link | todo |
| Download-app QR | V2 | QR on Account page that opens Play Store / App Store / website | todo |
| Comments (on expense) | V2 | Comment thread under Expense Detail, plus edit history (schema v4) | done (pending device test) |
| Notification settings | V2 | Toggle push notification types | todo |
| Group settings | V2 | Rename, change icon/type, members, leave, delete group | done (pending device test) |
| Recurring expenses | V3 | View/edit/stop recurring series | todo |
| Export | V3 | Export group or all data (CSV, PDF) | done (pending device test) |
| Advanced search | V3 | Filter by date, amount, category, person | todo |

---

## V1 features (offline)

### Groups

| Feature | Notes | Page | Status |
|---|---|---|---|
| Create group (SW) | Name, type, icon, members | Create Group | done |
| Group list with your balance (SW) | "you are owed / you owe" per group. Fixed: balances now include settlements, not just expenses | Groups | done |
| Overall balance summary (SW) | Compact "You are owed / You owe" row, half the height of the old card | Groups | done |
| Groups filter | All / Outstanding balances / Groups you owe / Groups that owe you, bottom sheet | Groups | done |
| Generated group thumbnails | Stable per-group generated square thumbnail (seeded by group id), icon by group type | Groups | done |
| Unsettled member lines on group rows | Up to 3 "owes you / you owe" lines per group row, then "+N more" | Groups | done |
| Settled-up groups grayed and hidden | Gray "settled up" text, no member lines; groups settled >7 days hidden behind "Show N settled-up groups" | Groups | done |
| Non-group expenses row + page | Pseudo-group row always last in the list; opens a dedicated Non-group page listing people with non-group balances (not in Splitwise) | Groups, Non-group | done |
| Group balance and expense history (SW) | History list, tap to open expense | Group Detail | done |
| Group members view | Horizontal avatar row | Group Detail | done |
| Add member to existing group | Group settings page | Group Settings | done (pending device test) |
| Remove member | Blocked while member has a non-zero balance (A17); the row says who pays whom. The removed person is told, and what they added offline goes to the group to accept (A38) | Group Settings | done (pending device test) |
| Edit group (name, type, icon) | Group settings page | Group Settings | done (pending device test) |
| Delete group | Only when settled; soft delete (A17) | Group Settings | done (pending device test) |
| Simplify debts toggle (SW) | Per-group switch, recalculates balances | Group Settings; Group Detail shows a "Simplified" chip that opens it | done |
| Group invite share | Removed from V1 (A15). Invite comes in V2 | Group Detail | done (pending device test) |
| Join group by QR (local copy) | Group settings "Invite via QR / link" shows a QR + share link (`splitmate://join?d=...`); Groups app bar "Join a group" scans or pastes, previews, creates a copy with the same members (matched by phone, then name). Offline: no expenses copied. Signed in: the QR carries the server invite (see V2 Groups) | Group Settings, Groups | done (pending device test) |

### People / Friends

| Feature | Notes | Page | Status |
|---|---|---|---|
| Add person by name | No account or contact permission needed | Friends, Create Group | done |
| Friends list with net balance (SW) | "owes you / you owe / settled up" | Friends | done |
| Friend detail with combined balance (SW) | Across groups and non-group | Friend Detail | done |
| Per-group breakdown under a friend (SW) | "You owe X ₹98 for Core Group" lines | Friends / Friend Detail | done (pending device test) |
| Rename / delete person | Rename (app bar menu, shows phone under name if set). Delete blocked while balance is not zero (A17) | Friend Detail | done (pending device test) |
| Duplicate-name guard | Master plan phase 5 | Friends | todo |
| Find friends by phone number from contacts (SW) | `flutter_contacts`; Android `READ_CONTACTS` / iOS `NSContactsUsageDescription`; denial hides suggestions, typing a name still works; permission result cached for the app session. Moved to V1 on 2026-09-26 | Friends, Add Expense | done |

### Expenses and splits

| Feature | Notes | Page | Status |
|---|---|---|---|
| Group and non-group expenses (SW) | Group chip or "Non-group" | Add Expense | done |
| Description, amount, payer, participants (SW) | Participants start as only You (or group members / chosen friend when preselected); the "With you and:" picker adds others | Add Expense | done |
| Category with icon (SW) | Icon button opens a bottom-sheet grid | Add Expense | done |
| Optional note | | Add Expense | done |
| Date picker (optional, defaults to today) | `showDatePicker`, can't pick a future date; label shows "Today"/"Yesterday"/"d MMM". Editing now keeps the expense's original date (Kotlin bug fixed) | Add Expense | done |
| Split equally (SW) | | Add Expense | done |
| Split by exact amounts (SW) | Validated to sum to total | Add Expense | done |
| Split by percentage (SW) | Must total exactly 100% (A13); leftover paise go to the largest remainders (A8) | Add Expense | done |
| Edit expense (SW) | Title reads "Edit expense" in edit mode (fixed; was "Add Expense") | Add / Edit Expense | done |
| Delete expense (SW) | Confirm dialog, balances recalc | Expense Detail | done |
| Expense detail (SW) | Split breakdown, note | Expense Detail | done |
| Double-tap save guard | Check icon disables itself (`_saving` flag) while a save is in flight, so a second tap can't fire | Add Expense | done |
| "With you and:" picker | Chips + text input; sections for Groups, Friends and Contacts, plus "Add as a new person"; one group max, people outside the group show a "· guest" label | Add Expense | done |
| Guests on group expenses | People added to one group expense without joining the group; shown in a "Guests" section in Group Detail with balance and "Add to group" button (differs from Splitwise, on purpose) | Group Detail, Add Expense | done |
| Split by shares and adjustment | "By shares" (units per person) and "By adjustment" (+/- ₹ on an equal split of the remainder), both full tabs on the "Adjust split" page alongside Equally/Unequally/By percentages | Add Expense | done |
| Multiple payers | "Choose payer" page (single payer) plus "Enter paid amounts" (multiple payers, ₹ field per person, footer shows amount left); stored as `ExpenseParticipants.paidAmount` | Add Expense | done |

### Balances

| Feature | Notes | Page | Status |
|---|---|---|---|
| Balance engine (equal / exact / %) | Pure Dart, unit tested | domain | done |
| Per-friend and per-group balances (SW) | | Friends, Groups, Group Detail | done |
| Pairwise "who owes whom" in group (SW) | | Balances page (Group Detail shows your own) | done |
| Balances page (SW) | Per-person totals with expand to detail, Settle up per row, "You get back / You owe in total" row | Balances | done (pending device test) |

### Settle up

| Feature | Notes | Page | Status |
|---|---|---|---|
| Full or partial settlement (SW) | Double-tap save issue applies here too | Settle Up | done |
| Payment method (UPI / cash / other) | "More options" shows without animation | Settle Up | done |
| Optional note | | Settle Up, Add Money | done |
| Record money received | | Add Money | done |
| Settlement history | Per friend and per group ("See all" links) | Settlement History | done (pending device test) |
| Delete / edit a settlement | Edit page; delete is a soft delete | Settlement History | done (pending device test) |

### Activity

| Feature | Notes | Page | Status |
|---|---|---|---|
| Activity feed (SW) | Expenses and settlements merged by date | Activity | done |
| Tap settlement in feed | Opens the payment edit page; date headers in the feed | Activity | done (pending device test) |

### Search

| Feature | Notes | Page | Status |
|---|---|---|---|
| Filter groups by name | Inline search toggle | Groups | done |
| Filter friends by name | Inline search toggle | Friends | done |
| Global lightweight search | People, groups, expenses by name in one place | Search | done (pending device test) |

### Account / settings

| Feature | Notes | Page | Status |
|---|---|---|---|
| Currency preference (INR default) | Picker, symbol only, no conversion (A11). Saved on device (A12) | Account | done (pending device test) |
| Theme (dark / light / system) | Picker: light / dark / system, default follow system (A3). Saved on device (A12) | Account | done (pending device test) |
| Help & FAQ | Dialog | Account | done |
| Privacy & offline info | Kotlin leftover text ("Room SQLite") removed | Account | done (pending device test) |
| Reset to sample data | Debug builds only (it wipes all data) | Account | done |
| Sample data seeded on first launch | Debug builds only; release builds start empty | app start | done |

### App-wide

| Feature | Notes | Page | Status |
|---|---|---|---|
| Bottom nav: Groups, Friends, Activity, Account (SW) | Hidden on detail pages | all | done |
| Add expense FAB on Groups, Friends, Activity, Non-group, Group detail, Friend detail (not Account) | Detail pages preselect group/friend | all | done |
| Splitwise dark palette, Lato, Splitwise sizes | **Superseded 2026-10-24:** Emerald palette ([COLOR_THEME.md](../design/COLOR_THEME.md)), Inter, light + dark + system. Ported into `splitmate_flutter` | theme | done (pending device test) |
| Empty states | Shared `EmptyView` on all lists | all | done (pending device test) |
| Loading states | Shared `LoadingView` (spinner; skeleton not built) | all | done (pending device test) |
| Error states | Shared `ErrorView`; no raw error text (`runAction()`) | all | done (pending device test) |
| Success feedback | Snackbar + pop via `runAction()` | forms | done |
| iOS build | Codemagic config and `IOS_RELEASE.md` written; no build run yet (needs Apple Developer account, A18) | app | partial |

---

## V2 features (online)

| Area | Feature | Notes | Status |
|---|---|---|---|
| Account | Email login (6-digit code) | Identity = Supabase account; phone numbers are never trusted for linking. Account screen: sign in / sign out / sync status | done (pending 2-account test) |
| Account | Cloud sync with offline cache (SW) | Supabase; push/pull, last-write-wins per row (whole expense incl. split rows, A27), tombstones, retry, debounced after writes, on start/resume, pull-to-refresh, "Sync now"/"Full resync". Local DB stays the UI source | done (pending 2-account test) |
| Friends | Invite friend via WhatsApp / SMS (SW) | Native share with app link | todo |
| Groups | Shared groups across phones (SW) | Signed-in QR/link carries the server invite code; joiner picks "which one are you?" (claims an unclaimed contact) or joins as new. Offline keeps the local-copy QR | done (pending 2-account test) |
| Groups | Group invite link (SW) | Share link in the QR screen works; WhatsApp / SMS invite not built | partial |
| Groups | Group settings: leave / delete (SW) | Both only when settled (A17, A39) | done (pending device test) |
| Account | Download-app QR code | Opens Play Store / App Store / website | todo |
| Expenses | Comments on expenses (SW) | Thread under Expense Detail, plus edit history | done (pending device test) |
| Notifications | Payment someone else recorded | One sentence inside the app when a sync brings it (A40) | done (pending device test) |
| Notifications | Push notifications (SW) | New expense, settlement, comment, also with the app closed | todo |
| Reminders | Manual "remind" to a friend (SW) | Friend page shares a short text through the share sheet (WhatsApp, SMS, ...); push reminders not built | partial (pending device test) |

## V3 features (power)

| Area | Feature | Notes | Status |
|---|---|---|---|
| Currency | Multi-currency expenses (SW) | Per-expense currency, totals per currency | todo |
| Expenses | Recurring expenses (SW) | Weekly / monthly / yearly | todo |
| Expenses | Receipt photo attach (SW) | Photo only, no OCR | todo |
| Search | Advanced search and filters (SW) | Date, amount, category, person | todo |
| Data | Export to CSV / PDF | Per group or all groups; share sheet; Export screen | done (pending device test) |

---

## V4 Splitwise backlog (not planned)

| Feature | What it does | Why deferred |
|---|---|---|
| Group totals and charts | Total spend and category charts | Reporting, not core loop |
| Receipt OCR scan | Reads total/date from a photo | Out of scope (master plan 54) |
| Receipt itemization | Assign receipt line items to people | Depends on OCR |
| Bank / card transaction import | Import purchases from a linked card | Out of scope (master plan 54) |
| Venmo / PayPal / Paytm / Pay by bank | Pay inside the app | No payment integration (master plan 54) |
| Default split settings | Auto-apply a saved split method | Nice-to-have |
| Expense edit history | Change log per expense | Needs audit data; low value offline. **Built 2026-10-25 with comments (A26)** |
| Restore deleted group / expense | Undo deletes | Expense: Undo on the message right after deleting (A33). Group restore not built |
| Threshold auto-reminders | Auto-nudge when debt crosses an amount | Needs notifications system |
| Monthly summary email | Email recap of balances | No email system |
| Email notifications | Email mirror of push events | Push covers it |
| Real-time currency conversion | Live exchange rates | Needs rates API; after V3 multi-currency |
| Full JSON backup | Complete data export | CSV export covers first need |
| Group cover photo | Custom image per group | Icons are enough |
| Group edit permissions | Restrict who can edit expenses | Only matters with many online users |
| Multi-language | App in several languages | Out of scope (master plan 54) |
| Account change history | Log of account changes | Low value |
| Web app | Browser version | Android + iOS only |
| Trip Pass | Gift paid features to a group | No paid tier |

## Never

- Paywall, Pro tier or daily expense limit
- Ads or add-expense cooldowns
- Splitwise logo, name, illustrations or other proprietary assets
