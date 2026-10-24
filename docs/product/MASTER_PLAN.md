# SplitMate — Complete Product & Development Plan

> **Updated 2026-10-24:** this plan predates several decisions. Where a section below disagrees, [DECISIONS.md](../engineering/DECISIONS.md) wins: Emerald palette ([COLOR_THEME.md](../design/COLOR_THEME.md)), Inter font, light + dark + system theme, 5 split types with multiple payers, phone contacts in V1, Supabase as the V2 backend, money as integer paise (schema v3, planned). Sections 35-37 (design system, colors, typography) and the V1 contact decision are marked superseded below.

## 1. Project Overview

**Product:** SplitMate  
**Platform:** Mobile-first expense-sharing application  
**Primary target:** Android and iOS (Flutter)  
**Design target:** 390 × 844 px baseline viewport  
**Current stage:** UX/UI design and V1 planning

SplitMate is an expense-sharing app whose main purpose is to make shared expenses simple to record and easy to understand.

The core problem it solves is:

> "I paid for something / someone paid for something. Who owes whom, and how much?"

The product should focus on shared expenses rather than trying to become a complete personal-finance or banking application.

The intended experience is:

**Create group → add people → add expense → calculate balances → settle**

The design should be familiar and easy to understand, using established expense-splitting UX patterns as inspiration while maintaining an original SplitMate visual identity.

---

# 2. Original Product Idea / Initial Feature Notes

The initial handwritten feature plan included:

- Create groups for expenses and non-group expenses
- Add contacts/people from mobile
- Add expenses
- Expense date
- Expense description
- Expense amount
- Optional expense note
- Minimal screen to show money/balances
- Settle up / close account-style functionality
- Categories/icons

The plan was then expanded into a more complete V1 after reviewing common expense-splitting workflows and reference screens.

---

# 3. Product Philosophy

SplitMate should be:

- Minimal
- Fast
- Clear
- Easy to learn
- Easy to use with one hand
- Focused on shared expenses
- Clear about who owes whom
- Consistent across all screens

The app should NOT feel like a complicated fintech dashboard.

The main principle is:

> **Minimal UI does not mean minimal functionality. It means only showing the information and controls needed at the current moment.**

Use progressive disclosure for advanced functionality.

For example:

Instead of showing every settlement option on the main Settle Up screen, show:

**Person → Amount → Settle**

and place optional payment method/note controls under **More options**.

---

# 4. UX Reference Direction

Splitwise screenshots are being used as UX references because their information hierarchy is familiar and easy to understand.

The reference screens include patterns such as:

- Groups
- Group details
- Friends
- Balances
- Activity
- Add expense
- Expense history
- Settle up
- Person-to-person balances

The goal is:

> **Copy the usability pattern and the color palette, typography scale and sizing.**

The Splitwise color palette, font sizes, spacing and flat list style are adopted (see sections 36 to 38).

Wording stays SplitMate's own: short and simple (for example "you are owed", "you owe", "owes you", "settled up"), not Splitwise's longer sentences.

Do NOT copy:

- Splitwise logo
- Splitwise brand name
- Splitwise proprietary illustrations
- Splitwise proprietary visual assets

---

# 5. V1 Scope

V1 should contain the complete core expense-sharing workflow.

V1 is offline: all data stays on the phone. V2 adds going online (phone-number login, sync, shared groups, invites). V3 adds power features. The full feature and page list for every version, with status, is in [FEATURES.md](FEATURES.md). Code structure is in [ARCHITECTURE.md](../engineering/ARCHITECTURE.md).

## Groups

- Create group
- Edit group
- Group name
- Group type/category
- Group icon
- Add people
- Remove people where appropriate
- View members
- Group balance
- Group expense history

## People

V1 must allow manually adding a person by typing a name.

Example:

```text
Add Person

Name:
[ Bhavik ]

[ Add Person ]
```

The person does NOT need to have an account.

### V1 contact decision

> **Updated 2026-10-24:** superseded. Phone contacts moved into V1 on 2026-09-26 (`flutter_contacts`, see DECISIONS G13/G14). Permission denied just hides the suggestions; typing a name still works.

~~Do NOT require phone contact permissions. Use manually entered names for V1.~~

### V2 contact decision

Later, V2 can allow:

- identifying friends by their phone number (V2 login is by phone number)
- inviting friends directly via WhatsApp or SMS
- selecting people from phone contacts
- using the phone contact name
- changing the display name inside SplitMate

Important concept:

The phone contact name and the SplitMate display name do not have to be identical.

Example:

```text
Phone contact:
Bhavik Patel

SplitMate display name:
Bhavik
```

---

# 6. Group Invitation

Group invitations are **V2**, not V1. V1 is offline, so an invite could not actually let anyone join. Invites arrive with V2's online sync.

V2 also adds a **Download-app QR code** on the Account/settings page. Scanning it opens the Play Store, App Store or website so a friend can install SplitMate.

The goal is not to build a WhatsApp integration.

Instead:

1. Generate a group invite link.
2. Show a Share Invite action.
3. Use the mobile operating system's native share functionality.
4. The user chooses WhatsApp, SMS, Telegram, Email, etc.

Example:

```text
Invite to Group

Goa Trip

Join my Goa Trip group on SplitMate.

[ Share Invite ]
[ Copy Link ]
```

Do NOT create a fake WhatsApp UI.

---

# 7. Expense System

Expenses are the core of the application.

Every expense needs enough information to calculate the resulting balances.

Core information:

- Description
- Amount
- Who paid
- Who participated
- Split method
- Category
- Date
- Optional note
- Optional receipt

V1 split methods:

- Equal
- Exact amount / Unequal
- Percentage
- By shares (added 2026-09-26)
- By adjustment (added 2026-09-26)

Multiple payers per expense are also in V1 (DECISIONS G24, G27, G28).

---

# 8. Add Expense UX

The Add Expense screen is a high-frequency screen.

It should be fast.

Primary visible structure:

```text
Add Expense

What?
[ Dinner ]

Amount
[ ₹800 ]

Paid by
[ You ]

Split between
[ 4 people ]

Split
[ Equally ]

Category
[ Food ]

Date
[ Today ]

+ Add note

[ Save Expense ]
```

The main screen must NOT show every possible advanced option.

Advanced functionality should use bottom sheets or secondary screens.

The visual hierarchy should be:

**Description → Amount → Payer → Participants → Split → Save**

---

# 9. Split Behaviour

## Equal split

Example:

Total: ₹800

4 participants:

```text
You       ₹200
Jay       ₹200
Bhavik    ₹200
Runal     ₹200
```

## Exact split

Example:

```text
You       ₹200
Jay       ₹250
Bhavik    ₹150
Runal     ₹200
```

Show:

```text
Assigned: ₹800
Remaining: ₹0
```

The user cannot save if the assigned amounts do not equal the expense total.

## Percentage split

Example:

```text
You       25%
Jay       25%
Bhavik    25%
Runal     25%
```

Show:

```text
Total: 100%
```

The user cannot save an invalid total.

---

# 10. Payer and Participant Rules

For V1:

- One payer per expense
- Multiple participants
- User may select/deselect participants
- The payer does not have to be the user
- Participants determine each person's share

Example:

```text
Expense:
Dinner ₹800

Paid by:
Jay

Participants:
You
Jay
Bhavik
Runal

Equal split:
₹200 each
```

The resulting balance must account for:

- amount paid by the payer
- payer's own share
- each participant's share

---

# 11. Balance System

The balance system is the most important piece of business logic.

Every expense changes person-to-person balances.

The UI should always communicate balances using explicit language.

Positive:

```text
You are owed ₹244
Jay owes you ₹145
```

Negative:

```text
You owe Bhavik ₹11
```

Avoid ambiguous wording such as:

```text
Balance: ₹145
```

unless the context clearly explains it.

Color must reinforce meaning but never be the only indicator.

---

# 12. Balance Screen

Example:

```text
Balances

You are owed ₹244 overall

Jay owes you ₹145
Runal owes you ₹110
You owe Bhavik ₹11
```

Actions:

- Settle Up
- Open detailed relationship

Detailed debt explanations can appear one level deeper.

---

# 13. Simplified Debts

Debt simplification can exist as a calculation feature, but it should NOT dominate the V1 UI.

Example:

If multiple people owe each other through several expenses, the system may calculate a simpler set of repayments.

The user should primarily see the resulting relationships.

Advanced "simplify debts" controls can live inside the group settings or relevant balance screen.

Do not constantly show a large "Simplified Debts Active" card.

---

# 14. Friends

Friends provide a person-centric view across groups and non-group expenses.

Friends screen should show concise relationships:

```text
Friends

Bhavik
You owe ₹30

Darshan
Owes you ₹1,556.67

Jay Patel
Owes you ₹145

Runal
Owes you ₹110
```

Do not show every group breakdown directly on the main Friends list.

Tap a person to see details.

---

# 15. Friend Details

Friend Details should show:

- Person name
- Overall balance
- Related groups
- Non-group expenses
- Settlement action
- Relevant history

Example:

```text
Bhavik

You owe ₹30

Core Group
You owe ₹98

Bro
Bhavik owes you ₹79

[ Settle Up ]
[ Add Expense ]
```

The detailed breakdown can remain one tap away.

---

# 16. Non-Group Expenses

V1 supports expenses that are not attached to a group.

Example:

```text
Non-group Expenses

Darshan
Owes you ₹1,556.67

Jay Patel
Owes you ₹1,050.00
```

These should use the same underlying expense/balance concepts as group expenses.

The UI should remain visually consistent with Friends.

---

# 17. Add Money

"Add Money" is a simple ledger action for recording money received from another person.

It should NOT look like a banking transfer screen.

The target experience is:

```text
Add Money

Bhavik

Record payment received

₹50.00

+ Add note

[ Record ₹50 Received ]
```

Primary hierarchy:

**Person → Amount → Action**

Optional note should not dominate the screen.

Date defaults automatically to today.

Advanced information should stay hidden unless explicitly opened.

---

# 18. Settle Up

Settle Up is used to resolve an existing debt.

The screen should be intentionally minimal.

Target structure:

```text
Settle Up

Bhavik

Bhavik owes you

₹79.00

Amount
[ ₹50.00 ]

₹29.00 will remain

Settle full ₹79

More options

[ Settle Up ₹50 ]
```

Rules:

- Default amount = current balance
- Partial settlement is supported
- Full settlement is supported
- Amount must be greater than zero
- Settlement cannot exceed the current balance
- Remaining balance should update immediately
- Payment method is optional
- Note is optional
- Date defaults automatically to today

Payment methods can be:

- UPI
- Cash
- Other

But these should be under **More options**, not presented as large cards on the main screen.

---

# 19. Settlement History

Show recorded settlements chronologically.

Example:

```text
Settlement History

Sept 16

Bhavik paid you ₹50
Remaining ₹29

Sept 10

Jay paid you ₹145
Settled
```

A settlement should be clearly distinguishable from an expense.

---

# 20. Expense Details

Expense Details should show:

- Description
- Total amount
- Payer
- Participants
- Individual shares
- Category
- Date
- Optional note
- Edit
- Delete

Example:

```text
Dinner
₹800

You paid ₹800

You      ₹200
Jay      ₹200
Bhavik   ₹200
Runal    ₹200

Food
Sept 16
```

Delete requires confirmation.

---

# 21. Edit Expense

Edit Expense should reuse the Add Expense design.

Pre-fill:

- Description
- Amount
- Payer
- Participants
- Split method
- Category
- Date
- Note

Saving changes must recalculate balances.

---

# 22. Delete Expense

Use a simple confirmation dialog.

```text
Delete this expense?

Your balances will be recalculated.

[ Cancel ]    [ Delete ]
```

Do not create a full page for a basic confirmation.

---

# 23. Groups Home Screen

The Groups screen is the primary home screen.

The user should immediately understand their overall position and groups.

Recommended hierarchy:

```text
Groups

You are owed
₹1,781.67

You owe
₹109.00

Your Groups

Goa Trip
You are owed ₹244

Bro
You are owed ₹79

Core Group
You owe ₹98
```

Primary action:

**Add Expense**

Secondary action:

**Create Group**

Do not overwhelm the top with analytics.

---

# 24. Group Details

Group Details should show:

- Group name
- Group icon
- Member count
- Overall group balance
- Person relationships
- Expense history
- Settle Up
- Add Expense

Example:

```text
Goa Trip

4 people

You are owed ₹244 overall

Jay owes you ₹145
Runal owes you ₹110
You owe Bhavik ₹11

[ Settle Up ]
[ Balances ]

Today

Dinner
You paid ₹800
You lent ₹600

Tiffin
Jay paid ₹220
You borrowed ₹55

[ + Add Expense ]
```

Avoid large analytics widgets in V1.

---

# 25. Activity

Activity is a chronological history, not another dashboard.

Example:

```text
Activity

Today

You added Dinner
You paid ₹800
You lent ₹600

Bhavik settled
₹50

Yesterday

Jay added Tiffin
You borrowed ₹55
```

Avoid unnecessary:

- milestones
- analytics
- promotional cards
- badges
- extra financial summaries
- "live updates" dashboards

---

# 26. Account

Keep Account simple in V1.

Recommended:

```text
Account

Profile

Edit Profile

Preferences

Currency
Theme

App

Help & FAQ
Privacy & Terms
App Version

[ Log out ]
```

Avoid adding V2 features to V1.

Not required for the minimal V1:

- subscription/pro badge
- advanced security dashboard
- 2FA UI unless authentication architecture requires it
- CSV/PDF export
- banking integrations
- direct bank transfer
- advanced analytics
- AI functionality

---

# 27. Search

Search should be lightweight.

Search across:

- Groups
- Friends
- Expenses

The UI should not become a complicated filter dashboard.

---

# 28. Settings

V1 settings:

- Edit profile
- Notifications
- Currency
- Theme
- Help & FAQ
- Privacy & Terms
- App version
- Log out

Theme options:

- Dark
- Light
- System (follow device; default)

Currency defaults to INR.

---

# 29. Empty States

Create reusable empty states for:

- No groups
- No friends
- No expenses
- No activity
- No settlements
- No search results

Keep them simple.

Example:

```text
No groups yet

Create a group to start splitting expenses.

[ Create Group ]
```

---

# 30. Loading States

Use reusable skeleton states for:

- Groups
- Friends
- Expenses
- Balances
- Activity

Skeletons should resemble the final layout.

---

# 31. Error States

Create concise error states:

- Network error
- Failed expense save
- Failed group creation
- Failed invitation
- Generic error

Example:

```text
Couldn't save expense

Check your connection and try again.

[ Try Again ]
```

---

# 32. Success States

Use lightweight confirmation states:

- Expense saved
- Group created
- Person added
- Settlement recorded
- Invite link copied (V2)

Avoid excessive celebration animations.

---

# 33. Bottom Navigation

Primary bottom navigation:

1. Groups
2. Friends
3. Activity
4. Account

The active item uses the primary mint/emerald accent.

The inactive items are muted.

Do not add more primary tabs in V1.

---

# 34. When Bottom Navigation Is Hidden

Hide bottom navigation on focused workflows such as:

- Login
- Signup
- Add Expense
- Edit Expense
- Expense Details
- Settle Up
- Add Money
- Invite
- Settings subpages
- Full-screen dialogs

---

# 35. Design System

> **Superseded 2026-10-24.** The design direction is now the Emerald palette in [COLOR_THEME.md](../design/COLOR_THEME.md), with light, dark and follow-system themes. The dark-first charcoal and mint direction below is kept as history.

The previous SplitMate design direction was a dark-first charcoal and mint system.

## Brand Direction

The visual identity is:

- Dark-first
- Low-glare
- Modern
- Clean
- Ergonomic
- Friendly
- High readability
- Strong financial hierarchy

Avoid:

- noisy gradients
- excessive illustrations
- skeuomorphic textures
- excessive shadows
- unnecessary decorative UI

---

# 36. Color System

> **Superseded 2026-10-24** by [COLOR_THEME.md](../design/COLOR_THEME.md) (Emerald, light + dark). Values below are the old Splitwise dark palette.

Palette sampled from the Splitwise reference screenshots (dark theme).

Canvas (screens, app bar, bottom navigation):

```text
#212224
```

Raised surfaces (bottom sheets, dialogs, inputs) and borders:

```text
Surface  #2A2B2E
Border   #3A3B3F
```

Positive / primary:

```text
Amount text   #ACE4D4
Brand/action  #1CC09C   (outline buttons, active tab, links)
FAB           #18A582   (Add expense button)
```

Positive meaning:

- You are owed money
- Another person owes you
- Incoming settlement
- Primary action
- Active navigation

Debit / money owed by user:

```text
Amount text     #F89064
Settle up fill  #D44408
```

Neutral text:

```text
Primary    #FCFCFC
Secondary  #B8C0C8
Muted      #8C8C90
```

Important rule:

> Color is never the only communicator of debit or credit.

Always combine color with explicit wording such as:

- "You are owed"
- "You owe"
- "Owes you"

---

# 37. Typography

Primary font:

> **Superseded 2026-10-24:** the font is **Inter** (bundled in `assets/fonts/`, tabular figures for amounts).

~~**Lato** (bundled with the app, closest free match to the Splitwise typeface)~~

Core hierarchy (sp):

- Overall balance line: 22
- Page titles: 22, bold
- Group / person name: 20
- Balance amount line: 20
- Detail lines ("Bhavik owes you ₹79"): 16
- Dates, labels, metadata: 14
- Bottom navigation labels: 14

Sizes:

- Group tile: 72dp rounded square
- Avatar: 48dp circle
- Screen side padding: 16dp
- List row vertical spacing: 20dp

Lists are flat on the canvas; cards are not used for list rows.

Financial amounts should have stronger visual prominence than secondary metadata.

Numbers should use tight tracking where appropriate.

---

# 38. Spacing

Primary mobile screen margin:

Approximately 16px.

Wider screens may expand to approximately 20px.

Common spacing rhythm:

```text
4px
8px
12px
16px
20px
24px
32px
```

Touch targets should generally be at least 48px.

---

# 39. Shape Language

Cards:

16px radius

Buttons:

14–16px radius

Pills:

Fully rounded

Inputs:

14px radius

Bottom sheets/dialogs:

Approximately 24px top corner radius

Avoid inconsistent corner radii.

---

# 40. Elevation

Prefer tonal surfaces and subtle borders instead of heavy shadows.

Visual levels:

Level 0:
Deep canvas

Level 1:
Standard cards

Level 2:
Bottom sheets / dialogs / dropdowns

Level 3:
Floating primary actions

Use shadows/glows very sparingly.

---

# 41. Component System

Create reusable components.

Core components:

- AppBar
- BottomNavigation
- BalanceSummary
- GroupCard
- FriendRow
- ExpenseRow
- SettlementRow
- Avatar
- AmountText
- PrimaryButton
- SecondaryButton
- DestructiveButton
- TextInput
- AmountInput
- SearchBar
- Checkbox
- Radio
- Toggle
- CategorySelector
- MemberSelector
- BottomSheet
- Dialog
- Snackbar
- EmptyState
- LoadingSkeleton

Never create visually different versions of the same component without a clear reason.

---

# 42. Mobile Interaction Rules

Design for one-handed mobile use.

Important principles:

- Large touch targets
- Bottom-friendly primary actions
- Short forms
- Minimal taps
- Clear feedback
- Predictable back navigation
- Bottom sheets for selections
- Dialogs for destructive confirmations
- Dedicated pages for complex tasks

---

# 43. Minimalism Rules

These rules are extremely important.

## Rule 1

Do not fill empty space just because it exists.

## Rule 2

Do not turn every screen into a dashboard.

## Rule 3

Do not put secondary information on the primary screen.

## Rule 4

Do not make every item a card.

## Rule 5

Do not duplicate information across several components.

## Rule 6

Use progressive disclosure.

## Rule 7

Primary task should be obvious within approximately two seconds.

## Rule 8

The number of visible controls should be limited.

## Rule 9

A new feature should first be designed in its smallest useful form.

## Rule 10

If something can be removed without damaging the user's ability to complete the task, consider removing it.

---

# 44. Information Hierarchy

Use three levels.

## Level 1 — Always visible

Examples:

- Current balance
- Amount
- Person
- Primary action

## Level 2 — Useful context

Examples:

- Who owes whom
- Group name
- Participant list
- Related group

## Level 3 — Secondary details

Examples:

- Notes
- Payment metadata
- Exact split calculations
- Detailed history
- Advanced settings

Level 3 should usually be one tap deeper.

---

# 45. Core Navigation Structure

```text
SplitMate
│
├── Groups
│   ├── Group Details
│   │   ├── Balances
│   │   ├── Members
│   │   ├── Expense Details
│   │   ├── Edit Expense
│   │   └── Settle Up
│   │
│   ├── Create Group
│   ├── Add Person
│   └── Invite to Group (V2)
│
├── Friends
│   ├── Friend Details
│   ├── Add Person
│   └── Non-group Expenses
│
├── Activity
│   ├── Expense Details
│   └── Settlement Details
│
└── Account
    ├── Edit Profile
    ├── Notifications
    ├── Currency
    ├── Theme
    ├── Help
    └── Privacy & Terms
```

---

# 46. Add Expense Navigation

```text
Add Expense
    ↓
Who Paid?
    ↓
Who Participated?
    ↓
Split Method
    ↓
Split Details
    ↓
Preview (where useful)
    ↓
Save
    ↓
Updated Balances
```

Not every step must be a full page.

Use bottom sheets where a selection is simple.

---

# 47. Settlement Navigation

```text
Balance
    ↓
Settle Up
    ↓
Amount
    ↓
More Options (optional)
    ↓
Record Settlement
    ↓
Updated Balance
```

---

# 48. Add Money Navigation

```text
Friend / Balance
    ↓
Add Money
    ↓
Person
    ↓
Amount
    ↓
Optional Note
    ↓
Record
    ↓
Updated Balance
```

---

# 49. Group Creation Navigation

```text
Groups
    ↓
Create Group
    ↓
Group Name
    ↓
Group Type
    ↓
Optional Icon
    ↓
Create Group
    ↓
Group Details
```

People can be added immediately or later.

---

# 50. Data/Business Model — Proposed

This section is an implementation plan, not an already-final technical decision.

A clean data model should conceptually contain:

## User

```text
id
name
email
profileImage
currency
preferences
createdAt
updatedAt
```

## Person / Contact

Represents a person used in expenses.

```text
id
ownerUserId
displayName
phoneContactReference (optional, future)
linkedUserId (optional)
createdAt
updatedAt
```

A person does not need a registered account.

## Group

```text
id
ownerUserId
name
type
icon
currency
createdAt
updatedAt
```

## Group Member

```text
id
groupId
personId
role
status
joinedAt
```

## Expense

```text
id
groupId (optional)
createdBy
description
amount
currency
payerPersonId
category
date
note
receiptReference
createdAt
updatedAt
```

## Expense Split

```text
id
expenseId
personId
splitType
shareAmount
percentage
```

## Settlement

```text
id
groupId (optional)
fromPersonId
toPersonId
amount
currency
paymentMethod
note
date
createdAt
```

The exact database structure can be changed during implementation, but the core concepts should remain.

---

# 51. Balance Calculation Engine

This should be treated as a separate core service/module.

For each expense:

1. Determine total amount.
2. Determine payer.
3. Determine participants.
4. Calculate each participant's share.
5. Subtract each person's share from their responsibility.
6. Apply the payer's payment.
7. Update pairwise balances.
8. Include previous expenses.
9. Apply settlements.
10. Return current balances.

Example:

```text
Dinner = ₹800

Paid by:
You

Participants:
You, Jay, Bhavik, Runal

Equal split:
₹200 each

You paid:
₹800

Your own share:
₹200

Therefore you effectively lent:
₹600
```

The engine should be independently testable.

---

# 52. Important Calculation Tests

Before calling the expense engine complete, test:

- 2 people, equal split
- 3 people, equal split
- 10+ people
- User pays
- Another person pays
- User is not participating
- Payer is not participating, if product rules permit
- Exact split
- Percentage split
- Decimal values
- Different currencies where supported
- Multiple expenses between the same people
- Full settlement
- Partial settlement
- Multiple settlements
- Expense editing
- Expense deletion
- Group member with zero balance
- Simplified debts

The primary requirement is:

> **Balances must remain mathematically correct.**

---

# 53. Suggested Development Phases

## Phase 1 — UI Prototype

Build the navigation and screens using mock data.

Main screens:

- Groups
- Friends
- Activity
- Account
- Group Details
- Add Expense
- Balances
- Add Money
- Settle Up

Goal:

Validate the user experience before implementing backend logic.

---

## Phase 2 — Core Expense Engine

Implement:

- Equal split
- Exact split
- Percentage split
- Payer logic
- Participant logic
- Balance calculation
- Settlement calculation

Goal:

Make calculations reliable.

---

## Phase 3 — Database / Backend

Implement persistence for:

- Users
- People
- Groups
- Members
- Expenses
- Splits
- Settlements

Goal:

Turn the prototype into a persistent application.

---

## Phase 4 — Core Product Features

Implement:

- Create group
- Add person
- Group members
- Add expense
- Edit/delete expense
- Balances
- Friends
- Non-group expenses
- Settle Up
- Add Money
- Settlement history
- Activity

---

## Phase 5 — Validation / Edge Cases

Test:

- Invalid split totals
- Duplicate people
- Empty group
- Removing members
- Expense edits
- Partial settlement
- Full settlement
- Zero balance
- Large amounts
- Decimal amounts
- Long names
- Offline/network failure
- Failed saves
- Duplicate submissions

---

## Phase 6 — UI Polish

Add:

- Loading states
- Empty states
- Error states
- Success states
- Animations where helpful
- Keyboard behavior
- Accessibility improvements
- Responsive behavior
- Final spacing adjustments

Do not add new product features during this phase unless necessary.

---

# 54. V1 Features Explicitly NOT Planned

These should NOT be part of the initial minimal release unless a real user need appears.

- AI expense categorization
- AI assistant
- OCR receipt scanning
- Voice expense entry
- SMS transaction detection
- Bank account integration
- UPI payment integration
- Direct payment processing
- Investment tracking
- Personal budgeting dashboard
- Cryptocurrency
- Complex financial analytics
- Advanced recurring expenses
- Subscription management
- Large reporting system
- CSV/PDF exports
- Complex notification system
- Multi-language support
- Advanced contact synchronization
- Premium subscription system

These can become V2+ features only after the core product is stable and users actually need them.

---

# 55. Why These Features Are Deferred

The purpose of deferring them is NOT that they are useless.

The reason is product focus.

The first release should answer one question:

> **Can SplitMate make shared-expense tracking simpler than manually calculating who owes whom?**

If yes, then future functionality can be layered on.

---

# 56. Current UI Decision

The first generated SplitMate UI established a strong visual identity:

- Dark charcoal
- Mint/emerald positive balance
- Orange/coral negative balance
- Plus Jakarta Sans
- Rounded surfaces
- Modern line icons
- Bottom navigation
- Floating Add Expense action
- Clear balance hierarchy

This visual system should remain.

The next design iterations should primarily reduce **information density**, not completely redesign the visual language.

---

# 57. Current Minimal UI Corrections

Some generated screens were visually polished but became too feature-heavy.

The agreed direction is:

## Groups

Keep the main balance and group cards.

Reduce analytics and unnecessary dashboard elements.

## Group Details

Keep:

- overall balance
- person relationships
- expense history
- Settle Up
- Add Expense

Reduce unnecessary analytics/statistics.

## Add Expense

Keep the functionality but simplify the visible form.

## Friends

Show concise person-level balances.

Put detailed group breakdowns one tap deeper.

## Activity

Keep chronological history.

Remove unnecessary dashboard-like widgets, milestones, badges, promotional content, and excessive metadata.

## Account

Keep profile, preferences, help/privacy/version/logout.

Do not make it a feature dashboard.

## Settle Up

Make it extremely minimal:

**Person → Current balance → Amount → Settle**

Advanced options go under More options.

## Add Money

Make it extremely minimal:

**Person → Amount → Record**

---

# 58. Desired Add Money Screen

Target:

```text
←  Add Money


       Bhavik

Record payment received

       ₹50.00

      + Add note


 [ Record ₹50 Received ]
```

Large whitespace is intentional.

Do not add unnecessary cards.

---

# 59. Desired Settle Up Screen

Target:

```text
←  Settle Up


       Bhavik

   Bhavik owes you

       ₹79.00


Amount

      ₹50.00

   ₹29.00 will remain

      Settle full ₹79

       More options


   [ Settle Up ₹50 ]
```

The exact visual arrangement can adapt to the existing SplitMate design system.

The key principle is:

> **Do not make simple tasks look like financial forms.**

---

# 60. Stitch / AI Design Workflow

The project is being designed using Stitch.

The workflow should be:

1. Provide a master DESIGN.md.
2. Attach the Splitwise reference screenshots.
3. Tell Stitch that the screenshots are UX inspiration only.
4. Establish the SplitMate design system.
5. Generate the initial main screens.
6. Ask for missing screens while explicitly preserving existing screens.
7. Refine individual screens rather than constantly redesigning the whole application.

When creating a new screen later, the instruction should always emphasize:

> "Create a new screen using the existing SplitMate design system. Do not introduce a new visual language."

---

# 61. Rule for Generating Future Screens

Whenever a new screen is requested:

1. Identify the user's main task.
2. Show only the information required for that task.
3. Reuse an existing SplitMate component pattern.
4. Use the same typography.
5. Use the same colors.
6. Use the same spacing.
7. Use the same corner radius.
8. Use the same buttons and inputs.
9. Keep secondary information behind a tap.
10. Do not create a dashboard unless the feature genuinely requires one.

A new screen must look like a natural extension of SplitMate.

---

# 62. Example Future Screen Prompt Pattern

For a future new screen, an AI design model can be told:

```text
Create a new [SCREEN NAME] screen for the existing SplitMate application.

Do not modify existing screens.

Use the existing SplitMate design system.

Purpose:
[what the user needs to accomplish]

Primary information:
[minimum required information]

Primary action:
[main action]

Optional information:
[secondary information]

Keep the screen minimal and use progressive disclosure for advanced options.

Reuse existing SplitMate components, typography, colors, spacing, icons, buttons, and navigation patterns.
```

---

# 63. Technical Architecture Principle

The implementation should keep these concerns separate:

```text
UI
│
├── Navigation
├── Screens
├── Components
└── State

Business Logic
│
├── Expense calculations
├── Split calculations
├── Balance calculations
└── Settlement calculations

Data
│
├── API
├── Database
└── Local persistence/cache
```

This separation is important because balance calculation logic must not become tightly coupled to individual screens.

The exact programming stack is intentionally left open in this product document unless decided separately. Decided since: Flutter + drift + Riverpod + go_router locally, Supabase for the V2 backend, money as integer paise (see [ARCHITECTURE.md](../engineering/ARCHITECTURE.md) and [DECISIONS.md](../engineering/DECISIONS.md)).

---

# 64. Definition of V1 Complete

V1 should be considered complete when a real user can:

1. Create a group.
2. Add people manually.
3. (Moved to V2: invite people using a share link.)
4. Add an expense.
5. Select the payer.
6. Select participants.
7. Split equally.
8. Split by exact amount.
9. Split by percentage.
10. View the resulting balance.
11. Understand who owes whom.
12. Edit an expense.
13. Delete an expense.
14. Settle a full balance.
15. Settle a partial balance.
16. Record money received.
17. View settlement history.
18. View group expense history.
19. View friends and non-group balances.
20. View activity.
21. Manage basic account preferences.

Most importantly:

> **The calculations must remain correct through all of these operations.**

---

# 65. Product Success Criteria

The first release should be judged by usability rather than feature count.

A good V1 should allow someone unfamiliar with the app to:

- understand their balance immediately
- add an expense quickly
- see who owes whom
- settle a balance without confusion
- navigate back without getting lost

The product should feel:

**simple, fast, clear, and trustworthy.**

---

# 66. Final Product Vision

SplitMate is not trying to be the biggest finance app.

The vision is to create a focused expense-sharing tool where the entire experience can be summarized as:

```text
Who paid?
      ↓
Who shared it?
      ↓
How much does each person owe?
      ↓
Who owes whom?
      ↓
Settle.
```

The product should remove the mental work from shared-expense calculations while keeping the interface extremely simple.

The guiding principle for every future decision is:

> **Build the simplest interface that solves the user's expense-sharing problem correctly.**

