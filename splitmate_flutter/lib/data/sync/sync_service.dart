// Offline-first sync between the local drift DB and Supabase.
// Plan: docs/engineering/plans/2026-10-25-supabase-sync.md (section 3).
//
// The local DB stays the source for the UI. A run is: prepare the account (first
// sign-in on this phone only), push changed rows, pull changed rows. Conflicts are
// last-write-wins per row on updatedAt (= server client_updated_at); deletes are
// tombstones (deletedAt). Pushes are idempotent, so every cursor can safely lag.

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:rxdart/rxdart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../domain/group_request.dart';
import '../database/app_database.dart';
import 'remote_api.dart';
import 'sync_mappers.dart';

/// The few preferences sync needs (cursors, synced uid). SharedPreferences in the
/// app, a map in tests (two fake devices cannot share the SharedPreferences singleton).
abstract class SyncPrefs {
  int? getInt(String key);
  String? getString(String key);
  Future<void> setInt(String key, int value);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
}

class SharedSyncPrefs implements SyncPrefs {
  SharedSyncPrefs(this._p);

  final SharedPreferences _p;

  @override
  int? getInt(String key) => _p.getInt(key);
  @override
  String? getString(String key) => _p.getString(key);
  @override
  Future<void> setInt(String key, int value) => _p.setInt(key, value);
  @override
  Future<void> setString(String key, String value) => _p.setString(key, value);
  @override
  Future<void> remove(String key) => _p.remove(key);
}

/// Pref written by main() after sample data is seeded: the newest updatedAt then.
/// A DB whose newest updatedAt is still <= this holds only untouched sample data.
const sampleMarkerKey = 'sample_data_marker';

const _uidKey = 'sync_uid';
const _lastAtKey = 'sync_last_at';
const _profilePersonKey = 'sync_profile_person';
const _refusedKey = 'sync_refused';
const _requestsKey = 'sync_requests';

/// Groups I left myself on this phone, as a JSON list. Written by the app when I leave.
const leftGroupsKey = 'left_groups';
Set<String> readLeftGroups(String? json) => {for (final id in jsonDecode(json ?? '[]') as List) id as String};

/// Leavings the server knows about, as "group id|time".
const _leftSentKey = 'sync_left_sent';
String _pushedKey(String table) => 'sync_pushed_$table';
/// Like the pushed cursor, but a full resync keeps it.
String _seenKey(String table) => 'sync_seen_$table';
String _pullKey(String table) => 'sync_pull_$table';

const pushBatchSize = 200;
const pullPageSize = 500;
const pullOverlap = Duration(seconds: 5);
const retryDelays = [Duration(seconds: 2), Duration(seconds: 4), Duration(seconds: 8)];

enum SyncPhase { idle, syncing, offline, error }

class SyncStatus {
  const SyncStatus(this.phase, {this.message, this.lastSyncedAt, this.needsErase = false});

  final SyncPhase phase;

  /// Friendly text for `offline` and `error`, and for changes the server refused.
  final String? message;
  final DateTime? lastSyncedAt;

  /// The phone holds another account's data (or data this account cannot merge):
  /// the user must erase local data before syncing.
  final bool needsErase;
}

class _NeedsErase implements Exception {
  const _NeedsErase(this.message);
  final String message;
}

class SyncService {
  SyncService({
    required this._db,
    required this._api,
    required SyncPrefs prefs,
    this.debounce = const Duration(seconds: 3),
    Future<void> Function(Duration)? wait,
    DateTime Function()? clock,
  })  : _prefs = prefs,
        _wait = wait ?? Future<void>.delayed,
        _clock = clock ?? DateTime.now {
    final last = prefs.getInt(_lastAtKey);
    _status = BehaviorSubject.seeded(SyncStatus(
      SyncPhase.idle,
      lastSyncedAt: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
    ));
    _requests = BehaviorSubject.seeded(_readRequests());
  }

  final AppDatabase _db;
  final RemoteApi _api;
  final SyncPrefs _prefs;
  final Duration debounce;
  final Future<void> Function(Duration) _wait;
  final DateTime Function() _clock;

  late final BehaviorSubject<SyncStatus> _status;
  StreamSubscription<Set<TableUpdate>>? _updates;
  Timer? _debounceTimer;
  Future<void>? _running;
  bool _again = false;
  bool _applying = false;
  bool _disposed = false;

  late final BehaviorSubject<List<GroupRequest>> _requests;

  /// As of the last sync; kept on the phone, so they also show offline.
  Stream<List<GroupRequest>> get requestsStream => _requests.stream;

  final _payments = BehaviorSubject<List<String>>();
  final _newPayments = <String>[];
  bool _paymentsAreNews = false;

  /// Ids of payments other people recorded, once per sync that brought some.
  Stream<List<String>> get paymentsStream => _payments.stream;

  Stream<SyncStatus> get statusStream => _status.stream;
  SyncStatus get status => _status.value;

  Future<int> _stamp() => _db.nextStamp(_clock().millisecondsSinceEpoch);

  /// Person ids the server did not return; asked for once per app run.
  final _unreadablePeople = <String>{};

  /// Starts watching local writes (3 s debounced sync). Call once after sign-in.
  void start() {
    _updates ??= _db.tableUpdates().listen((_) {
      if (_applying || _disposed) return;
      _debounceTimer?.cancel();
      _debounceTimer = Timer(debounce, () => unawaited(syncNow()));
    });
  }

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _updates?.cancel();
    _status.close();
    _requests.close();
    _payments.close();
  }

  /// Push then pull. Concurrent calls share one run; a call made while running
  /// triggers one more pass afterwards so no write is missed.
  Future<void> syncNow() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _runWithRetry();
    } while (_again && !_disposed && status.phase == SyncPhase.idle);
  }

  void _emit(SyncStatus s) {
    if (!_disposed) _status.add(s);
  }

  Future<void> _runWithRetry() async {
    _emit(SyncStatus(SyncPhase.syncing, lastSyncedAt: status.lastSyncedAt));
    for (var attempt = 0;; attempt++) {
      try {
        await _once();
        final at = _clock();
        await _prefs.setInt(_lastAtKey, at.millisecondsSinceEpoch);
        _emit(SyncStatus(SyncPhase.idle,
            message: _refused.isEmpty ? null : "Some changes couldn't be uploaded. They are saved on this phone.",
            lastSyncedAt: at));
        return;
      } on _NeedsErase catch (e) {
        _emit(SyncStatus(SyncPhase.error,
            message: e.message, needsErase: true, lastSyncedAt: status.lastSyncedAt));
        return;
      } on RemoteException catch (e) {
        debugPrint('sync failed (attempt ${attempt + 1}): $e');
        if (e.retryable && attempt < retryDelays.length) {
          await _wait(retryDelays[attempt]);
          if (_disposed) return;
          continue;
        }
        _emit(SyncStatus(
          e.kind == RemoteFailure.network ? SyncPhase.offline : SyncPhase.error,
          message: switch (e.kind) {
            RemoteFailure.network =>
              "You're offline. Changes are saved on this phone and will sync later.",
            RemoteFailure.server => 'The server had a problem. SplitMate will try again.',
            RemoteFailure.auth => 'Please sign in again.',
            RemoteFailure.refused || RemoteFailure.other => "Couldn't sync. Try again in a moment.",
          },
          lastSyncedAt: status.lastSyncedAt,
        ));
        return;
      } catch (e, st) {
        debugPrint('sync crashed: $e\n$st');
        _emit(SyncStatus(SyncPhase.error,
            message: "Couldn't sync. Try again in a moment.", lastSyncedAt: status.lastSyncedAt));
        return;
      }
    }
  }

  Future<void> _once() async {
    final uid = _api.userId;
    if (uid == null) throw const RemoteException(RemoteFailure.auth, 'signed out');
    await _prepareAccount(uid);
    await _db.rekeyLegacyIds(await _stamp());
    final leaving = await _leaving();
    for (final spec in syncTables) {
      await _push(spec, uid);
      if (spec.name == 'people') await _linkProfile(uid);
    }
    if (leaving.isNotEmpty) await _pushLeaving(leaving, uid);
    try {
      await _pullAll(uid);
    } finally {
      if (_newPayments.isNotEmpty && !_disposed) _payments.add([..._newPayments]);
      _newPayments.clear();
    }
    await _settleRefused(uid);
    await _fetchRequests();
  }

  /// A pull only asks for rows changed since the last one, but old rows can become
  /// readable: a group I just joined, or a contact added to a group I'm in.
  Future<void> _pullAll(String uid) async {
    final firstPull = _prefs.getString(_pullKey('group_members')) == null;
    final before = await _myMemberships(uid);
    var joined = false;
    // Not on a first download, nor when a group I joined comes in: those are old.
    _paymentsAreNews = !firstPull;
    for (final spec in syncTables) {
      try {
        await _pull(spec, uid);
      } finally {
        // In a finally: once my membership is stored, a cut connection must not hide the join.
        if (spec.name == 'group_members' && !firstPull) {
          joined = (await _myMemberships(uid)).difference(before).isNotEmpty;
          if (joined) {
            _paymentsAreNews = false;
            await _clearPullCursors();
          }
        }
      }
    }
    if (joined) {
      for (final spec in syncTables) {
        await _pull(spec, uid);
      }
    }
    final missing = (await _db.unknownPersonIds()).difference(_unreadablePeople);
    if (missing.isEmpty) return;
    await _prefs.remove(_pullKey('people'));
    await _pull(syncTables.firstWhere((s) => s.name == 'people'), uid);
    _unreadablePeople.addAll(missing);
  }

  /// With the time of each: being taken out and added back is a new membership, and
  /// this phone never hears about the "taken out" part.
  Future<Set<String>> _myMemberships(String uid) async {
    final rows = await _db.customSelect(
      'SELECT gm.group_id || gm.updated_at AS id FROM group_members gm JOIN people p ON p.id = gm.person_id '
      'WHERE p.user_id = ? AND gm.deleted_at IS NULL AND p.deleted_at IS NULL',
      variables: [Variable.withString(uid)],
    ).get();
    return {for (final r in rows) r.read<String>('id')};
  }

  // ---- first sign-in on this phone -----------------------------------------

  Future<void> _prepareAccount(String uid) async {
    final synced = _prefs.getString(_uidKey);
    if (synced == uid) return;
    if (synced != null) {
      throw const _NeedsErase(
          'This phone holds data from another account. Erase it to sync this account.');
    }
    final profile = await _api.myProfile();
    if (await _isDisposableLocal()) {
      await _db.clearDatabase();
      await _clearCursors();
    } else if (profile?.personId != null) {
      throw const _NeedsErase(
          'This account already has data on the server. Erase this phone\'s data to sync it.');
    }
    if (profile?.personId == null) await _claimOwnPerson(uid, profile?.email);
    await _prefs.setString(_uidKey, uid);
  }

  /// Empty DB, or only the untouched sample data.
  Future<bool> _isDisposableLocal() async {
    final marker = _prefs.getInt(sampleMarkerKey);
    if (marker != null && await _db.newestUpdate() <= marker) return true;
    for (final t in const ['"groups"', 'expenses', 'settlements']) {
      if (await _count('SELECT COUNT(*) AS c FROM $t WHERE deleted_at IS NULL') > 0) return false;
    }
    return await _count(
            'SELECT COUNT(*) AS c FROM people WHERE deleted_at IS NULL AND is_current_user = 0') ==
        0;
  }

  Future<int> _count(String sql) async => (await _db.customSelect(sql).getSingle()).read<int>('c');

  /// The local "You" row becomes the server-side identity: userId = uid.
  Future<void> _claimOwnPerson(String uid, String? email) async {
    final name = _nameFromEmail(email);
    await _db.transaction(() async {
      final now = await _stamp();
      final me = await _db.getCurrentUserOnce();
      if (me == null) {
        await _db.insertPerson(PeopleCompanion.insert(
          id: const Uuid().v4(),
          displayName: name,
          isCurrentUser: const Value(true),
          userId: Value(uid),
          createdAt: now,
          updatedAt: now,
        ));
      } else {
        // Others will see this name, and "You" means nothing on their phone.
        final rename = me.displayName.trim().toLowerCase() == 'you';
        await (_db.update(_db.people)..where((t) => t.id.equals(me.id))).write(PeopleCompanion(
          userId: Value(uid),
          displayName: rename ? Value(name) : const Value.absent(),
          updatedAt: Value(now),
        ));
      }
    });
  }

  static String _nameFromEmail(String? email) {
    final local = (email ?? '').split('@').first.trim();
    if (local.isEmpty) return 'Me';
    return local[0].toUpperCase() + local.substring(1);
  }

  /// profiles.person_id must point at this user's own people row (RLS requires
  /// that row to exist on the server, hence after the people push).
  Future<void> _linkProfile(String uid) async {
    final me = await _db.getCurrentUserOnce();
    if (me == null || me.userId != uid) return;
    if (_prefs.getString(_profilePersonKey) == me.id) return;
    await _api.setProfilePerson(me.id);
    await _prefs.setString(_profilePersonKey, me.id);
  }

  // ---- push ----------------------------------------------------------------

  Future<void> _push(SyncTableSpec spec, String uid) async {
    final since = _prefs.getInt(_pushedKey(spec.name)) ?? 0;
    final rows = await _db
        .customSelect(
            'SELECT * FROM ${spec.sql} WHERE updated_at >= ? AND ${await _notRemoved(spec)} ORDER BY updated_at',
            variables: [Variable.withInt(since)])
        .get();
    for (var i = 0; i < rows.length; i += pushBatchSize) {
      final batch = rows.skip(i).take(pushBatchSize).toList();
      final remote = [for (final r in batch) toRemote(spec, r.data, myUid: uid)];
      try {
        await _api.upsert(spec.name, remote);
      } on RemoteException catch (e) {
        if (e.kind != RemoteFailure.refused) rethrow;
        // One refused row refuses the whole batch: send them one by one. A refused
        // expense or payment is remembered for _settleRefused; the rest depends on
        // those, or is an old copy of something the server has.
        for (final row in remote) {
          try {
            await _api.upsert(spec.name, [row]);
          } on RemoteException catch (e) {
            if (e.kind != RemoteFailure.refused) rethrow;
            if (_offered.containsKey(spec.name)) await _setRefused({..._refused, '${spec.name}|${row['id']}'});
          }
        }
      }
      final last = batch.last.read<int>('updated_at');
      await _prefs.setInt(_pushedKey(spec.name), last);
      await _prefs.setInt(_seenKey(spec.name), last);
    }
  }

  // ---- removed from a group ------------------------------------------------

  /// SQL that leaves out rows of groups I was removed from: the server refuses them one
  /// by one, which makes a full resync crawl. Only entries newer than the last push go
  /// through, to end up in [_settleRefused]. Of a group I am leaving the server still takes
  /// everything; only my own membership waits for [_pushLeaving]. Read again for every
  /// table: I can leave while a sync runs.
  Future<String> _notRemoved(SyncTableSpec spec) async {
    String list(Iterable<String> ids) => "(${ids.map((id) => "'$id'").join(', ')})";
    final removedFrom = await _db.watchGroupsIWasRemovedFrom().first;
    final leaving = {for (final r in await _leaving()) r.read<String>('group_id')};
    final gone = list(removedFrom.difference(leaving));
    return switch (spec.name) {
      'people' => '1',
      'groups' => 'id NOT IN $gone',
      'group_members' => 'group_id NOT IN $gone AND NOT (deleted_at IS NOT NULL '
          'AND person_id IN (SELECT id FROM people WHERE is_current_user = 1) '
          'AND group_id IN (SELECT id FROM "groups" WHERE deleted_at IS NULL))',
      'expenses' || 'settlements' =>
        '(group_id IS NULL OR group_id NOT IN $gone OR updated_at > ${_prefs.getInt(_seenKey(spec.name)) ?? 0})',
      _ => 'expense_id NOT IN (SELECT id FROM expenses WHERE group_id IN $gone)',
    };
  }

  /// My membership rows of groups I left on this phone that the server does not know about.
  Future<List<QueryRow>> _leaving() async {
    final left = readLeftGroups(_prefs.getString(leftGroupsKey));
    if (left.isEmpty) return const [];
    final sent = readLeftGroups(_prefs.getString(_leftSentKey));
    final rows = await _db
        .customSelect('SELECT gm.* FROM group_members gm JOIN people p ON p.id = gm.person_id '
            'WHERE p.is_current_user = 1 AND gm.deleted_at IS NOT NULL')
        .get();
    return [for (final r in rows) if (left.contains(r.data['group_id']) && !sent.contains(_leftRef(r))) r];
  }

  static String _leftRef(QueryRow r) => '${r.data['group_id']}|${r.data['updated_at']}';

  /// Last of all pushes: once I am out, the server refuses the payment I settled up with.
  Future<void> _pushLeaving(List<QueryRow> leaving, String uid) async {
    final spec = syncTables.firstWhere((s) => s.name == 'group_members');
    for (final r in leaving) {
      try {
        await _api.upsert(spec.name, [toRemote(spec, r.data, myUid: uid)]);
      } on RemoteException catch (e) {
        if (e.kind != RemoteFailure.refused) rethrow; // refused: someone removed me first
      }
      await _prefs.setString(
          _leftSentKey, jsonEncode([...readLeftGroups(_prefs.getString(_leftSentKey)), _leftRef(r)]));
    }
  }

  /// Tables whose refused rows are kept track of, with their kind for offer_entry.
  static const _offered = {'expenses': 'expense', 'settlements': 'settlement'};

  /// Refused rows, as "table|id".
  Set<String> get _refused => {
        for (final v in jsonDecode(_prefs.getString(_refusedKey) ?? '[]') as List) v as String,
      };
  Future<void> _setRefused(Set<String> v) => _prefs.setString(_refusedKey, jsonEncode([...v]));

  /// The server refuses what I add to a group I was removed from. Those entries go to
  /// the group as requests, and leave this phone until someone there accepts them.
  Future<void> _settleRefused(String uid) async {
    if (_refused.isEmpty) return;
    final removedFrom = await _db.watchGroupsIWasRemovedFrom().first;
    for (final ref in _refused) {
      final [table, id] = ref.split('|');
      final spec = syncTables.firstWhere((s) => s.name == table);
      final row = await _db
          .customSelect('SELECT * FROM $table WHERE id = ?', variables: [Variable.withString(id)])
          .getSingleOrNull();
      final groupId = row?.data['group_id'] as String?;
      final entry = row == null ? null : toRemote(spec, row.data, myUid: uid);
      final parts = [
        if (table == 'expenses')
          for (final p in await _db.customSelect(
              'SELECT * FROM expense_participants WHERE expense_id = ? AND deleted_at IS NULL',
              variables: [Variable.withString(id)]).get())
            toRemote(_parts, p.data),
      ];
      try {
        if (removedFrom.contains(groupId)) {
          final answer = await _api.offerEntry(groupId!, _offered[table]!, entry!, parts);
          if (answer['status'] != 'same') await _replaceLocal(spec, id, answer);
        } else if (entry != null && await _isLiveGroup(groupId)) {
          try {
            // Refused for a reason that may have passed, like being back in the group.
            await _api.upsert(table, [entry]);
            if (parts.isNotEmpty) await _api.upsert(_parts.name, parts);
          } on RemoteException catch (e) {
            if (e.kind != RemoteFailure.refused) rethrow;
            // I moved it out of a group I was removed from: the group keeps it.
            await _replaceLocal(spec, id, await _api.offerEntry(groupId ?? '', _offered[table]!, entry, parts));
          }
        }
      } on RemoteException catch (e) {
        if (e.retryable || e.kind == RemoteFailure.auth) rethrow;
        continue; // stays on the phone, tried again with the next sync
      }
      await _setRefused(_refused.difference({ref}));
    }
  }

  static final _parts = syncTables.firstWhere((s) => s.name == 'expense_participants');

  Future<bool> _isLiveGroup(String? id) async =>
      id == null || await _db.watchGroupById(id).first != null;

  /// Swaps the local entry for the group's version, or takes it off this phone.
  Future<void> _replaceLocal(SyncTableSpec spec, String id, Map<String, dynamic> answer) async {
    Future<void> insert(SyncTableSpec s, Object? row) => _db.customStatement(
          'INSERT OR REPLACE INTO ${s.sql} (${s.columns.join(', ')}) VALUES (${List.filled(s.columns.length, '?').join(', ')})',
          fromRemote(s, Map<String, dynamic>.from(row! as Map)),
        );
    _applying = true;
    try {
      await _db.transaction(() async {
        final theirs = answer['entry'];
        if (spec.name == 'settlements') {
          await _db.customStatement('DELETE FROM settlements WHERE id = ?', [id]);
        } else if (theirs == null) {
          await _db.forgetExpenses([id]);
        } else {
          await _db.customStatement('DELETE FROM expense_participants WHERE expense_id = ?', [id]);
        }
        if (theirs == null) return;
        await insert(spec, theirs);
        for (final p in answer['parts'] as List? ?? const []) {
          await insert(_parts, p);
        }
      });
      _db.notifyUpdates({TableUpdate(spec.name), TableUpdate(_parts.name)});
    } finally {
      await Future<void>.delayed(Duration.zero);
      _applying = false;
    }
  }

  List<GroupRequest> _readRequests() => [
        for (final r in jsonDecode(_prefs.getString(_requestsKey) ?? '[]') as List)
          ?GroupRequest.tryFromRemote(Map<String, dynamic>.from(r as Map), myUid: _api.userId),
      ];

  Future<void> _fetchRequests() async {
    try {
      await _prefs.setString(_requestsKey, jsonEncode(await _api.groupRequests()));
    } on RemoteException catch (e) {
      if (e.retryable || e.kind == RemoteFailure.auth) rethrow;
      return; // a server that has not run the newest schema.sql yet
    }
    if (!_disposed) _requests.add(_readRequests());
  }

  /// Answers requests of removed people ([answers]: id -> yes or no), then syncs. Counts
  /// those someone else had answered the other way, and those the server found wrong.
  Future<({int tooLate, int failed})> answerRequests(Map<String, bool> answers) async {
    var tooLate = 0, failed = 0;
    try {
      for (final MapEntry(key: id, value: accept) in answers.entries) {
        try {
          final status = await _api.answerRequest(id, accept: accept);
          if (status != (accept ? 'added' : 'refused')) tooLate++;
        } on RemoteException catch (e) {
          if (e.kind != RemoteFailure.other) rethrow;
          failed++;
        }
      }
    } finally {
      await syncNow();
    }
    return (tooLate: tooLate, failed: failed);
  }

  // ---- pull ----------------------------------------------------------------

  static String _norm(String ts) => DateTime.parse(ts).toUtc().toIso8601String();

  Future<void> _pull(SyncTableSpec spec, String uid) async {
    final saved = _prefs.getString(_pullKey(spec.name));
    var maxTs = saved;
    PullCursor? cursor = saved == null
        ? null
        : PullCursor(DateTime.parse(saved).toUtc().subtract(pullOverlap).toIso8601String());
    while (true) {
      final rows = await _api.pull(spec.name,
          keyColumns: spec.keyColumns, cursor: cursor, limit: pullPageSize);
      if (rows.isEmpty) break;
      if (spec.name == 'settlements' && _paymentsAreNews) await _noteNewPayments(rows, uid);
      await _apply(spec, rows, uid);
      final last = rows.last;
      final lastTs = _norm('${last['updated_at']}');
      if (maxTs == null || DateTime.parse(lastTs).isAfter(DateTime.parse(maxTs))) {
        maxTs = lastTs;
        await _prefs.setString(_pullKey(spec.name), lastTs);
      }
      if (rows.length < pullPageSize) break;
      cursor = PullCursor(lastTs, remoteKey(spec, last));
    }
  }

  Future<void> _noteNewPayments(List<Map<String, dynamic>> rows, String uid) async {
    final known = {for (final r in await _db.customSelect('SELECT id FROM settlements').get()) r.data['id']};
    for (final r in rows) {
      if (r['deleted_at'] == null && r['owner_id'] != uid && !known.contains(r['id'])) {
        _newPayments.add(r['id'] as String);
      }
    }
  }

  /// Insert or update only when the remote edit is newer than the local row.
  Future<void> _apply(SyncTableSpec spec, List<Map<String, dynamic>> rows, String uid) async {
    final cols = spec.columns;
    final updates = [
      for (final c in cols)
        if (!spec.keyColumns.contains(c)) '$c = excluded.$c',
    ];
    final sql = 'INSERT INTO ${spec.sql} (${cols.join(', ')}) '
        'VALUES (${List.filled(cols.length, '?').join(', ')}) '
        'ON CONFLICT(${spec.keyColumns.join(', ')}) DO UPDATE SET ${updates.join(', ')} '
        'WHERE excluded.updated_at > ${spec.sql}.updated_at';
    _applying = true;
    var changed = 0;
    try {
      await _db.transaction(() async {
        String? myPersonId;
        for (final r in rows) {
          changed += await _db.customUpdate(
            sql,
            variables: [for (final v in fromRemote(spec, r)) Variable<Object>(v)],
            updateKind: UpdateKind.insert,
          );
          if (spec.name == 'people' && r['user_id'] == uid && r['deleted_at'] == null) {
            myPersonId = r['id'] as String;
          }
        }
        // Two phones edited one expense offline: both saves inserted their own split
        // rows. Last edit wins for the whole expense, so only the newest save stays
        // (all rows of one save share created_at). Every phone picks the same winner.
        // ponytail: two saves in the same millisecond both survive; add a save id if it ever happens.
        if (spec.name == 'expense_participants') {
          final now = await _stamp();
          changed += await _db.customUpdate(
            'UPDATE expense_participants SET deleted_at = ?, updated_at = MAX(?, updated_at + 1) '
            'WHERE deleted_at IS NULL AND created_at < (SELECT MAX(n.created_at) FROM expense_participants n '
            'WHERE n.expense_id = expense_participants.expense_id AND n.deleted_at IS NULL)',
            variables: [Variable.withInt(now), Variable.withInt(now)],
            updateKind: UpdateKind.update,
          );
        }
        // isCurrentUser is per device: the row linked to my uid is "me".
        if (myPersonId != null) {
          changed += await _db.customUpdate(
            'UPDATE people SET is_current_user = (id = ?) WHERE is_current_user != (id = ?)',
            variables: [Variable.withString(myPersonId), Variable.withString(myPersonId)],
            updateKind: UpdateKind.update,
          );
        }
      });
      if (changed > 0) _db.notifyUpdates({TableUpdate(spec.name)});
    } finally {
      // Let drift deliver the notification above before sync's own writes count again.
      await Future<void>.delayed(Duration.zero);
      _applying = false;
    }
  }

  // ---- maintenance ---------------------------------------------------------

  Future<void> _clearPullCursors() async {
    for (final spec in syncTables) {
      await _prefs.remove(_pullKey(spec.name));
    }
  }

  Future<void> _clearCursors() async {
    for (final spec in syncTables) {
      await _prefs.remove(_pushedKey(spec.name));
    }
    await _clearPullCursors();
    await _prefs.remove(_profilePersonKey);
    await _prefs.remove(_requestsKey);
    if (!_disposed) _requests.add(const []);
  }

  /// Account tile "Full resync": push everything again, pull everything again.
  /// Safe because pushes are idempotent and pulls are last-write-wins.
  Future<void> fullResync() async {
    await _clearCursors();
    await syncNow();
  }

  /// Sign-out: local data stays, cursors reset, synced uid is kept so a
  /// different account on this phone is noticed.
  Future<void> onSignedOut() => _clearCursors();

  /// Wipes this phone's data and syncs from scratch (after a needsErase error).
  Future<void> eraseLocalAndSync() async {
    await _db.clearDatabase();
    await _clearCursors();
    await _prefs.remove(_uidKey);
    await _prefs.remove(_refusedKey);
    await _prefs.remove(leftGroupsKey);
    await _prefs.remove(_leftSentKey);
    for (final spec in syncTables) {
      await _prefs.remove(_seenKey(spec.name));
    }
    await _prefs.remove(sampleMarkerKey);
    await syncNow();
  }

  // ---- invites -------------------------------------------------------------

  Future<InvitePreview> previewInvite(String code) => _api.previewGroup(code);

  /// True when the local "You" has no data, so it can be swapped for a contact
  /// the group owner already created ("I am Bob").
  Future<bool> canClaimContact() => _isDisposableLocal();

  /// Joins the group behind [code]. With [claimPersonId] the caller becomes that
  /// existing contact (only valid when [canClaimContact]); otherwise the caller's
  /// own person is added. Returns the group id once it is pulled onto this phone, or
  /// null when I was removed from the group before: then its members are asked first.
  Future<String?> joinGroup(String code, {String? claimPersonId}) async {
    // The account (own person, profile link) must exist before the RPC.
    if (_prefs.getString(_uidKey) != _api.userId) {
      await syncNow();
      if (status.phase != SyncPhase.idle) {
        throw RemoteException(RemoteFailure.other, status.message ?? 'sync failed');
      }
    }
    final me = await _db.getCurrentUserOnce();
    if (me == null) throw const RemoteException(RemoteFailure.other, 'no local person');
    final String? groupId;
    if (claimPersonId != null && claimPersonId != me.id) {
      groupId = await _api.joinGroup(code, claimPersonId, null);
      if (groupId == null) return _asked();
      await _api.setProfilePerson(claimPersonId);
      await _prefs.setString(_profilePersonKey, claimPersonId);
      // The old empty "You" is replaced by the claimed contact (tombstone, pushed next).
      await _db.softDeletePerson(me.id, await _stamp());
      await _db.customStatement('UPDATE people SET is_current_user = 0 WHERE id = ?', [me.id]);
    } else {
      groupId = await _api.joinGroup(code, me.id, me.displayName);
      if (groupId == null) return _asked();
    }
    await _running; // a pull still going would write its cursor back
    await _clearPullCursors(); // also covers joining again a group this phone still has
    await syncNow();
    return groupId;
  }

  /// Joining turned into a request: fetch it, so the group page shows it waits.
  Future<String?> _asked() async {
    await syncNow();
    return null;
  }
}
