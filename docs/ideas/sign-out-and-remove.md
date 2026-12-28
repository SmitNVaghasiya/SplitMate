# Idea: "Sign out and remove data from this phone"

**Problem, and who has it.** Signing out keeps every group and amount on the phone (decisions
A22/A23). Someone lending or selling the phone would expect them to be gone.

**How it works.**
1. Account > Sign out.
2. The sheet asks: "Keep this data on the phone" (as today) or "Remove it from this phone".
3. "Remove" first uploads anything still waiting. If that fails (offline), it says how many changes
   would be lost and does not remove unless confirmed a second time.
4. The database, sync cursors and account id are cleared. The app opens empty.

**Screens.** One bottom sheet with two buttons; the destructive one is red and not the default.

**Data and code.** No schema change. `lib/providers/auth_providers.dart` (`AuthActions.signOut`),
`lib/data/sync/sync_service.dart` (`eraseLocalAndSync` already clears everything; it needs a variant
that does not sync afterwards), `lib/ui/screens/account_screen.dart`.

**What could go wrong.** Deleting unsynced expenses for good. A "waiting to upload" count must be
right, and the upload must finish before anything is cleared.

**Smallest first version.** The second button, allowed only when the last sync succeeded and nothing
changed since.

**Tests.** Pending changes block removal; after removal another account can sign in and sync.

**Size.** S to M.

**Open questions.** It deletes data, so it is the owner's call. Should the pre-migration database
backups be removed too?
