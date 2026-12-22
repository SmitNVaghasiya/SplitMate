# Plan: email-OTP login + Supabase sync (offline-first)

Status: built 2026-10-25, not yet run against the real server (see "Status" at the end). Implements A6 (Supabase). SQL: `splitmate_flutter/supabase/schema.sql`. The local drift DB stays the source for the UI; screens, providers and `BalanceEngine` do not change.

## 0. Packages and config
- `supabase_flutter ^2.18.3` (pub.dev, current stable; 3.0 is dev-only). Use only: `auth.signInWithOtp(email:, shouldCreateUser: true)`, `auth.verifyOTP(email:, token:, type: OtpType.email)`, `from(t).upsert(...)/select()`, `rpc()`. No custom auth or crypto. Flutter 3.47.7 / Dart 3.12 is above its floor; `flutter pub add` confirms.
- Init: `Supabase.initialize(url: kUrl, publishableKey: kKey)`. In 2.18.x `publishableKey` is the parameter; `anonKey` still works but is `@Deprecated` (removed next major). The new `sb_publishable_...` key goes in either.
- Config: `--dart-define-from-file=supabase.env.json` (keys `SUPABASE_URL`, `SUPABASE_ANON_KEY`, file is gitignored), read with `String.fromEnvironment`. Never ship the secret/service key.
- Android release needs `<uses-permission android:name="android.permission.INTERNET"/>` in the main manifest (today only debug/profile have it).
- Offline mode (item 5): empty URL or key means `Supabase.initialize` is never called, `syncServiceProvider` is `null`, the login screen and sync tile are hidden. The app behaves exactly as today. Login is opt-in even when configured.

## 1. Identity
- Local `people` stay contacts. New server `profiles` (id = `auth.uid()`, email, display_name, `person_id`) is auto-created by a trigger on `auth.users`. Co-members can read each other's profile.
- A person row is "a real user" when `people.user_id` is set. `isCurrentUser` is **not synced** (it is per device); on pull it is derived as `user_id == my uid`.
- First sign-in: the local "You" row gets `userId = uid`, is pushed, and `profiles.person_id` is set to it.
- Joining by invite (`join_group`, QR): the new member either **claims** an unclaimed contact of that group ("I am Bob", via `preview_group` list) or is added as a new person. Claim on a fresh install: local empty "You" is re-keyed to the claimed id. If the joiner already has data, they join as a new person and the owner merges the duplicate contact (existing delete/merge UI, see 9).
- Email auto-claim is deferred. Phone numbers are unverified, so they are never trusted for linking; invite code is the credential.
- Signed in on a second phone: profile already has `person_id`; the empty local DB is wiped and pull fills it.
- Different account on the same phone: store `synced_uid` in prefs; if it differs, require "erase local data" before syncing. Sign-out keeps local data and clears cursors.

## 2. Ids and local schema v5 (additive, no data loss)
Ids are already UUID v4 `text` (`_uuid.v4()` in the repository), so the server uses `text` ids and no mapping table is needed. Exceptions: seed data uses `person_you`, `group_trip` and similar, which would collide across users. Fix:
- `_migrateToV5`: `m.addColumn(people, people.userId)` (nullable text). Group invite codes become 16-hex random (server default has the same shape); existing groups get a new code and `updatedAt` bumped (old codes were `ABC-1234`, 9000 guessable values).
- `createGroup` generates the new code with `Random.secure()`. Server `unique` guards collisions.
- First sync only: `rekeyLegacyIds()` in one transaction rewrites any non-UUID id (`person_you`, `group_*`) and every column that references it, bumping `updatedAt`. If the DB still holds only untouched sample data (pref `seeded_sample`), wipe it instead and start clean. `seedIfEmpty` is skipped when sync is configured and the user has chosen sign-in first.
- Bump `schemaVersion` to 5 (or the next free number if the comments/history agent already took 5), add a snapshot and a `schema_v5_test.dart`.

## 3. Sync algorithm (`SyncService.syncNow()`)
Server columns per table: `updated_at` (server clock, set by trigger, the pull cursor), `client_updated_at` (= local `updatedAt`, decides conflicts), `created_at`, `deleted_at` (tombstone). Local column `updatedAt` maps to `client_updated_at`. Mapping local<->remote is a generic camelCase->snake_case conversion on drift's row JSON, minus `isCurrentUser`.
1. Order (parents first): people, groups, group_members, expenses, expense_participants, settlements, expense_comments, expense_history. No server FKs, so out-of-order arrival never fails.
2. **Push** per table: rows with `updatedAt >= lastPushedAt[table]`, in batches of 200, `upsert(onConflict: pk)`. After success `lastPushedAt = max(updatedAt pushed)`. Idempotent, so re-pushing is safe.
3. **Pull** per table: rows where `(updated_at, id) > cursor`, ordered by `updated_at, id`, pages of 500 until empty. Cursor starts 5 s before the saved value (overlap: commit order can differ from timestamp order; upserts are idempotent). Apply inside one drift transaction: insert or update only if `client_updated_at > local.updatedAt` (last-write-wins). Tombstones are applied as `deletedAt` (reads already filter them).
4. Conflicts: the trigger `sync_touch` skips a write whose `client_updated_at <= server's`, so a stale offline edit cannot overwrite a newer one and an echo of a pulled row is a no-op. Granularity is per row: two people editing different fields of one expense offline, the later edit wins whole. Child rows (participants) are separate rows.
5. Clock skew: ordering uses device clocks only to choose between two edits of the same row, so up to a few seconds of skew is harmless for a friend group. A device whose clock was set back may skip pushing rows; the Account tile has "Full resync" (resets `lastPushedAt` to 0, safe because pushes are idempotent). `updated_at` (pull cursor) is server-side, so skew never loses pulls.
6. Triggers: app start (once a session exists), app resume, pull-to-refresh on Groups/Friends/Activity, and 3 s debounced after any local write (listen to drift `tableUpdates`; sync's own writes set a `_syncing` flag so they do not retrigger).
7. Retry: 3 attempts per run with backoff 2/4/8 s; network or 5xx failures set status `offline`, other errors `error` with a friendly message. Next trigger retries. Status stream: `idle | syncing | offline | error(msg) | lastSyncedAt`. Realtime is out of scope (later).

## 4. Server (`schema.sql`)
Tables mirror local ones in snake_case; money `bigint` paise; each has `owner_id default auth.uid()`. RLS (all policies `to authenticated`, no DELETE policy, so soft delete only):
- groups/group_members/group expenses/settlements: readable and writable by group members (member = a non-deleted `group_members` row whose person has `user_id = auth.uid()`) and the creator.
- Non-group expenses/settlements: creator, payer or any participant (linked person).
- participants/comments/history follow their parent expense. people: owner, the user themself, or visible through group/expense/settlement. profiles: self + co-members.
- Helper functions are `security definer` to avoid policy recursion. `people_guard` stops clients from setting another `user_id` or changing it later; only RPCs link contacts.
- `groups.invite_code`: unique, random default. `preview_group(code)` returns the name and unclaimed contacts; `join_group(code, person_id, name)` adds the caller (or claims a contact), sets `profiles.person_id` if empty. The QR encodes the plain invite code. Any member can edit or soft-delete a group (acceptable for friends; tighten later with an `owner` check).

## 5. Files
- `lib/data/sync/remote_api.dart`: `abstract RemoteApi { userId; upsert(table, rows); pull(table, cursor, limit); previewGroup(code); joinGroup(code, personId, name); }` + `SupabaseRemoteApi`.
- `lib/data/sync/sync_service.dart`: algorithm above, cursor storage (prefs), status stream. Uses `AppDatabase` helpers (`rowsUpdatedSince`, `applyRemote`), not the repository's UI methods.
- `lib/data/sync/sync_mappers.dart`: row <-> remote map conversion.
- Repository additions: `rekeyLegacyIds`, `claimPerson(oldYouId, claimedId)`, `joinGroupLocal`.
- `lib/providers/auth_providers.dart`: `supabaseConfiguredProvider`, `authStateProvider` (session stream), `syncServiceProvider` (nullable), `syncStatusProvider`.
- `lib/ui/screens/login_screen.dart`: email -> 6-digit code (2 steps, resend after 30 s, `.when` for errors, no raw errors). Route `Routes.login`.
- Account screen: "Sync" tile (account email, status, last synced, Sync now, Sign out). Group detail: Invite (QR via existing `qr_flutter`) and a Join-with-code screen (`mobile_scanner` already a dependency).
- Tests: `test/sync_service_test.dart` with `FakeRemoteApi` (in-memory tables, emulates LWW trigger): push/pull round trip, tombstone, stale write skipped, echo no-op, retry/backoff, cursor overlap, offline mode (`null` service); `schema_v5_test.dart`; `rekey_legacy_ids_test.dart`.

## 6. Build order
1. Schema v5 + invite code + rekey + tests. 2. RemoteApi + SyncService + fake tests. 3. Auth providers, login screen, Account tile, main.dart init. 4. Invite/QR/join/claim. 5. Docs (FEATURES, DECISIONS A19+, ARCHITECTURE section 9), device test with two phones or emulator + phone.

## 7. Steps for the user
1. supabase.com > New project (done). Copy Project URL and the publishable key into `splitmate_flutter/supabase.env.json` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`; confirm it is in `.gitignore`).
2. Dashboard > SQL Editor > paste `splitmate_flutter/supabase/schema.sql` > Run. Check Table Editor shows 9 tables with RLS on.
3. Authentication > Sign In / Providers: Email enabled, "Confirm email" on. Authentication > Email Templates: edit **both** "Magic Link" and "Confirm signup" and put `{{ .Token }}` in the body (e.g. `Your SplitMate code: {{ .Token }}`) so a 6-digit code is emailed instead of a link.
4. Built-in email is limited to a few emails per hour per project. For the whole group set a custom SMTP (Authentication > SMTP Settings; Gmail app password or Resend free tier).
5. Run: `flutter run --dart-define-from-file=supabase.env.json`. Without the flag the app stays offline-only.
6. Optional: delete the sample `todos` table/policies if the dashboard created them.

## 8. Risks
- RLS bugs leak or hide data: test with two real accounts before inviting the group.
- OTP email delivery is the weakest link (SMTP above).
- Per-row LWW can drop one of two concurrent offline edits to the same expense. Accepted.

## 9. Open questions for the user
- Duplicate contact merge: is "owner merges manually" fine for v1, or build a merge screen first?
- Who may delete a group: any member (now) or owner only?

## 10. Status (2026-10-25, built overnight)
Built, `flutter analyze` clean. **Not run against the real Supabase project**; the new tests use an in-memory `FakeRemoteApi`, and the new test files were written without being executed by the author (the test run belongs to the test-fixer step), so run `flutter test` first.

Built:
- `supabase_flutter ^2.18.3`; `Supabase.initialize(url, publishableKey)` only when `SUPABASE_URL` and `SUPABASE_ANON_KEY` are set (`--dart-define-from-file=supabase.env.json`). Empty = offline mode: no login, no sync tile, no sync service. INTERNET permission added.
- Schema v5: `people.userId`, new 16-char invite codes (old groups regenerated, `updatedAt` bumped), snapshot `drift_schema_v5.json`, `test/generated_migrations/schema_v5.dart`, `test/schema_v5_test.dart`, backup `.pre_v5.bak` for user_version 4. `AppDatabase.rekeyLegacyIds` replaces non-UUID ids (sample data) in every referencing table in one transaction; it runs at the start of every sync run, not in the migration (so the migration stays purely additive).
- `lib/data/sync/`: `remote_api.dart` (`RemoteApi`, `SupabaseRemoteApi`), `sync_mappers.dart` (table specs; local SQL names equal the server names), `sync_service.dart` (push `updatedAt >= lastPushed`, batches of 200; pull `(updated_at, key)` keyset in pages of 500 with a 5 s overlap; LWW on `updated_at > local`; tombstones; retries at 2/4/8 s; status stream; debounced 3 s after local writes; full resync; erase-and-resync; invite preview/join/claim). Cursors and the synced uid live in shared_preferences.
- `lib/providers/auth_providers.dart` (`supabaseReadyProvider`, `sessionProvider`, `remoteApiProvider`, `syncServiceProvider` (nullable), `syncStatusProvider`, `AuthActions`), `login_screen.dart` (email, 6-digit code, 30 s resend, friendly errors), Account "Sync" section (sign in, signed-in email, Sync now + status, Full resync, Erase this phone's data when needed, Sign out), `Routes.login`. Sync also runs at start, on app resume and by pull-to-refresh on Groups/Friends/Activity.
- Invites: signed in, the group QR/link is a v2 payload with the server invite code (`encodeServerInvite`); the join screen previews through `preview_group`, offers "Which one are you?" (only while the local You has no data) or joins as new through `join_group`. Offline keeps the v1 local-snapshot flow; v1 decode is unchanged.
- `schema.sql` was not changed by this work.

Differences from the plan text: `rekeyLegacyIds` lives in `AppDatabase` (not the repository); the wipe-sample-data rule uses a `sample_data_marker` pref (newest `updatedAt` right after seeding); `SyncService` takes a small `SyncPrefs` interface (shared_preferences in the app, a map in tests). `seedIfEmpty` now returns that marker. Retry: 1 try + 3 retries (2, 4, 8 s).

Known gaps / to check on devices:
- Everything against the real server: RLS paths, `join_group`, `preview_group`, PostgREST `or` filters for the pull cursor, the profile `person_id` link.
- Sign-out does not push pending edits first (they stay on the phone and push at the next sign-in).
- Sync trigger on connectivity change is not built (next write, resume or pull-to-refresh retries).
- No realtime; the other phone sees changes after its next sync.
- Two-account test is required before inviting the group (plan section 8).
- Decisions A20-A22 in DECISIONS.md were made without the user.
