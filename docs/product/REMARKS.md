# 26/09/2026

> User feedback notes. The fixes were done (see [sessions](../engineering/sessions.md)); kept as the original record.

## 1. Improve Add Expense UI

* The **Add Expense screen** currently has all the required features, but the UI doesn't look polished or user-friendly.
* Improve the overall design and make the screens cleaner and more visually consistent.
* Other screens have the same issue — they work correctly but need UI improvements. **(1.1)**

### Add Expense Flow

* Currently, clicking **Add Expense** directly opens the expense form.
* Instead, it should first ask **who the expense is being split with**.
* The existing behavior of automatically selecting the current **user or group** is working correctly.
* **Issue:** When the user is inside a group, the screen shows all the group members at the top instead of showing the **group name**.
* Show the **group name directly** to keep the UI clean. If the user wants to add another person, they should still be able to easily search/select them by name.

## 2. Fix Settle Up Logic

* Currently, when settling up, the system treats the transaction as **money I owe the other person**.
* This is incorrect.
* A settle-up transaction should be recorded as **money paid by the user to settle the existing balance**.
* Correct the calculation and transaction logic accordingly. **(2)**

## 3. Improve Friends Page

* The Friends page currently looks too much like an **AI-generated UI** because it has too many cards and unnecessary UI elements.
* Simplify the design and make it more similar to **Splitwise's clean and simple Friends page**.
* Focus on a clean list-based layout instead of using cards everywhere.
