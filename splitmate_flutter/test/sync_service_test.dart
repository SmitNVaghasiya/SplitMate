// SyncService against an in-memory FakeRemoteApi that emulates the server's
// last-write-wins trigger (schema.sql: sync_touch). Each "device" has its own
// in-memory drift DB and prefs; both talk to one FakeServer.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/data/sync/remote_api.dart';
import 'package:splitmate_flutter/data/sync/sync_mappers.dart';
import 'package:splitmate_flutter/data/sync/sync_service.dart';
import 'package:splitmate_flutter/domain/group_invite.dart';
import 'package:splitmate_flutter/domain/group_request.dart';
import 'package:splitmate_flutter/ui/format.dart';
import 'package:splitmate_flutter/providers/auth_providers.dart';
import 'package:uuid/uuid.dart';

const _t0 = 1700000000000;
const _code = 'ABCD2345ABCD2345';
const _uuidGen = Uuid();

// ---------------------------------------------------------------- fakes

class MemPrefs implements SyncPrefs {
  final Map<String, Object> values = {};

  @override
  int? getInt(String key) => values[key] as int?;
  @override
  String? getString(String key) => values[key] as String?;
  @override
  Future<void> setInt(String key, int value) async => values[key] = value;
  @override
  Future<void> setString(String key, String value) async => values[key] = value;
  @override
  Future<void> remove(String key) async => values.remove(key);
}

class FakeServer {
  final tables = <String, Map<String, Map<String, dynamic>>>{};
  final profiles = <String, RemoteProfile>{};

  /// When true, pull returns only what the row rules in schema.sql let the account read.
  bool rls = false;
  int _tick = 0;

  /// Strictly increasing server clock, 10 ms apart.
  String stamp() =>
      DateTime.utc(2026, 10, 25, 10).add(Duration(milliseconds: ++_tick * 10)).toIso8601String();

  /// Time passes, more than the 5 s overlap of a pull.
  void aMinuteLater() => _tick += 6000;

  Map<String, Map<String, dynamic>> table(String name) => tables.putIfAbsent(name, () => {});

  Iterable<Map<String, dynamic>> _memberships(String uid, Object? g) => table('group_members')
      .values
      .where((m) => m['group_id'] == g && table('people')[m['person_id']]?['user_id'] == uid);

  bool _isMember(String uid, Object? g) => _memberships(uid, g).any((m) {
        final gone = m['deleted_at'] as int?, groupGone = table('groups')[g]?['deleted_at'] as int?;
        return gone == null || (groupGone != null && gone >= groupGone);
      });

  /// was_removed of schema.sql.
  bool wasRemoved(String uid, Object? g) => !_isMember(uid, g) && _memberships(uid, g).isNotEmpty;

  /// The can_access_* / can_see_person helpers of schema.sql.
  bool canRead(String uid, String name, Map<String, dynamic> r) {
    final mine = {for (final p in table('people').values) if (p['user_id'] == uid) p['id']};
    bool group(Object? g) =>
        _isMember(uid, g) || (table('groups')[g]?['owner_id'] == uid && !wasRemoved(uid, g));
    bool expense(Object? id) {
      final e = table('expenses')[id];
      if (e == null) return false;
      return e['owner_id'] == uid ||
          (e['group_id'] != null && group(e['group_id'])) ||
          mine.contains(e['payer_person_id']) ||
          table('expense_participants').values.any((p) => p['expense_id'] == id && mine.contains(p['person_id']));
    }

    bool settlement(Map<String, dynamic> x) =>
        x['owner_id'] == uid ||
        (x['group_id'] != null && group(x['group_id'])) ||
        mine.contains(x['from_person_id']) ||
        mine.contains(x['to_person_id']);
    return switch (name) {
      'people' => r['owner_id'] == uid ||
          r['user_id'] == uid ||
          table('group_members').values.any((m) => m['person_id'] == r['id'] && group(m['group_id'])) ||
          table('expense_participants').values.any((p) => p['person_id'] == r['id'] && expense(p['expense_id'])) ||
          table('expenses').values.any((e) => e['payer_person_id'] == r['id'] && expense(e['id'])) ||
          table('settlements')
              .values
              .any((x) => (x['from_person_id'] == r['id'] || x['to_person_id'] == r['id']) && settlement(x)),
      'groups' => group(r['id']),
      'group_members' => mine.contains(r['person_id']) || group(r['group_id']),
      'expenses' => expense(r['id']),
      'settlements' => settlement(r),
      _ => expense(r['expense_id']),
    };
  }

  /// Row as stored on the server (null when absent).
  Map<String, dynamic>? row(String table, String key) => this.table(table)[key];
}

class FakeRemoteApi implements RemoteApi {
  FakeRemoteApi(this.server, this.userId);

  final FakeServer server;
  @override
  String? userId;

  /// Thrown (in order) by the next remote calls.
  final failures = <RemoteException>[];
  final pullCursors = <String, List<PullCursor?>>{};
  int upsertCalls = 0;
  final uploaded = <String>[]; // table of each upsert call

  /// Requests the server finds something wrong with.
  final wrongEntries = <String>{};

  /// Called before each upload, with the table.
  Future<void> Function(String table)? onUpsert;

  /// Table that cannot be uploaded: no connection.
  String? failOn;

  /// Table whose next pull fails once.
  String? failPull;

  /// Same, but only for a pull that asks for everything.
  String? failFullPull;

  void _maybeFail() {
    if (failures.isNotEmpty) throw failures.removeAt(0);
  }

  static String _key(String table, Map<String, dynamic> r) =>
      syncTables.firstWhere((s) => s.name == table).keyColumns.map((k) => r[k]).join('|');

  @override
  Future<void> upsert(String table, List<Map<String, dynamic>> rows) async {
    _maybeFail();
    await onUpsert?.call(table);
    if (table == failOn) throw const RemoteException(RemoteFailure.network);
    upsertCalls++;
    uploaded.add(table);
    final t = server.table(table);
    if (server.rls) {
      // can_write_expense: an entry of a group is changed by its members only.
      bool outOf(Map<String, dynamic>? entry) =>
          entry?['group_id'] != null && !server.canRead(userId!, 'groups', {'id': entry!['group_id']});
      for (final r in rows) {
        // A row of a group I'm not in is refused, and with it the whole call.
        final old = t[_key(table, r)];
        final outside = r['group_id'] != null && !server.canRead(userId!, 'groups', {'id': r['group_id']});
        final hidden = switch (table) {
          'expense_participants' || 'expense_comments' || 'expense_history' =>
            !server.canRead(userId!, 'expenses', {'id': r['expense_id']}) ||
                outOf(server.row('expenses', r['expense_id'] as String)),
          'expenses' || 'settlements' => outOf(old),
          _ => old != null && !server.canRead(userId!, table, old),
        };
        if (hidden || (outside && (old != null || table != 'group_members'))) {
          throw const RemoteException(RemoteFailure.refused, 'row-level security');
        }
      }
    }
    for (final r in rows) {
      final k = _key(table, r);
      final old = t[k];
      if (old == null) {
        if (table == 'people' && r['user_id'] != null && r['user_id'] != userId) {
          throw const RemoteException(RemoteFailure.other, 'cannot link another user');
        }
        t[k] = {...r, 'owner_id': userId, 'updated_at': server.stamp()};
      } else {
        // sync_touch: a stale or identical write is skipped.
        if ((r['client_updated_at'] as int) <= (old['client_updated_at'] as int)) continue;
        t[k] = {
          ...r,
          'owner_id': old['owner_id'],
          'created_at': old['created_at'],
          if (table == 'people') 'user_id': old['user_id'], // people_guard
          'updated_at': server.stamp(),
        };
      }
    }
  }

  @override
  Future<List<Map<String, dynamic>>> pull(
    String table, {
    required List<String> keyColumns,
    PullCursor? cursor,
    required int limit,
  }) async {
    _maybeFail();
    if (failPull == table || (failFullPull == table && cursor == null)) {
      failPull = failFullPull = null;
      throw const RemoteException(RemoteFailure.other, 'cut');
    }
    pullCursors.putIfAbsent(table, () => []).add(cursor);
    int cmpKey(Map<String, dynamic> r, List<String> key) {
      for (var i = 0; i < key.length; i++) {
        final c = '${r[keyColumns[i]]}'.compareTo(key[i]);
        if (c != 0) return c;
      }
      return 0;
    }

    final rows = server.table(table).values.where((r) {
      if (server.rls && !server.canRead(userId!, table, r)) return false;
      if (cursor == null) return true;
      final rt = DateTime.parse(r['updated_at'] as String);
      final ct = DateTime.parse(cursor.updatedAt);
      if (cursor.afterKey.isEmpty) return !rt.isBefore(ct);
      return rt.isAfter(ct) || (rt.isAtSameMomentAs(ct) && cmpKey(r, cursor.afterKey) > 0);
    }).toList()
      ..sort((a, b) {
        final c = DateTime.parse(a['updated_at'] as String).compareTo(DateTime.parse(b['updated_at'] as String));
        return c != 0 ? c : cmpKey(a, [for (final k in keyColumns) '${b[k]}']);
      });
    return [for (final r in rows.take(limit)) Map<String, dynamic>.from(r)];
  }

  @override
  Future<RemoteProfile?> myProfile() async {
    _maybeFail();
    return server.profiles[userId];
  }

  @override
  Future<void> setProfilePerson(String personId) async {
    _maybeFail();
    final old = server.profiles[userId];
    server.profiles[userId!] = RemoteProfile(email: old?.email, personId: personId);
  }

  Map<String, dynamic>? _groupByCode(String code) => server
      .table('groups')
      .values
      .where((g) => g['invite_code'] == code.trim().toUpperCase() && g['deleted_at'] == null)
      .firstOrNull;

  @override
  Future<InvitePreview> previewGroup(String code) async {
    _maybeFail();
    final g = _groupByCode(code);
    if (g == null) throw const RemoteException(RemoteFailure.other, 'invalid invite code');
    final people = server.table('people');
    final unclaimed = [
      for (final m in server.table('group_members').values)
        if (m['group_id'] == g['id'] &&
            m['deleted_at'] == null &&
            people[m['person_id']] != null &&
            people[m['person_id']]!['user_id'] == null)
          (id: m['person_id'] as String, name: people[m['person_id']]!['display_name'] as String),
    ];
    return InvitePreview(groupId: g['id'] as String, name: g['name'] as String, unclaimed: unclaimed);
  }

  /// Thrown by every request call: a server without the newest schema.sql.
  RemoteException? noRequests;

  @override
  Future<List<Map<String, dynamic>>> groupRequests() async {
    _maybeFail();
    if (noRequests != null) throw noRequests!;
    return [
      for (final r in server.table('group_requests').values)
        if (r['owner_id'] == userId ||
            (r['status'] == 'pending' && server.canRead(userId!, 'groups', {'id': r['group_id']})))
          Map.of(r),
    ];
  }

  void _request(String id, String group, String kind, String status, [Object? entry, Object? parts]) =>
      server.table('group_requests').putIfAbsent(id, () => {
            'id': id, 'group_id': group, 'owner_id': userId, 'kind': kind, 'status': status, 'entry': entry,
            'parts': parts, 'person_id': server._memberships(userId!, group).first['person_id'],
          });

  @override
  Future<Map<String, dynamic>> offerEntry(
      String groupId, String kind, Map<String, dynamic> entry, List<Map<String, dynamic>> parts) async {
    _maybeFail();
    if (noRequests != null) throw noRequests!;
    final table = kind == 'expense' ? 'expenses' : 'settlements';
    final id = entry['id'] as String;
    final theirs = server.row(table, id);
    final real = theirs?['group_id'] as String? ?? groupId;
    final elsewhere = theirs != null && !server.wasRemoved(userId!, real);
    if (!server.wasRemoved(userId!, elsewhere ? groupId : real)) {
      throw const RemoteException(RemoteFailure.other, 'not a removed member');
    }
    if (!elsewhere) groupId = real;
    if (theirs == null) {
      if (entry['deleted_at'] != null) return {'status': 'gone'};
      _request(id, groupId, kind, 'pending', entry, parts);
      return {'status': 'pending'};
    }
    if ((entry['client_updated_at'] as int) <= (theirs['client_updated_at'] as int)) return {'status': 'same'};
    if (!elsewhere) _request('$id:${entry['client_updated_at']}', groupId, 'change', 'refused', entry);
    return {
      'status': 'exists',
      if (server.canRead(userId!, table, theirs)) ...{
        'entry': theirs,
        'parts': [
          for (final p in server.table('expense_participants').values)
            if (p['expense_id'] == id) p,
        ],
      },
    };
  }

  @override
  Future<String> answerRequest(String id, {required bool accept}) async {
    _maybeFail();
    final r = server.row('group_requests', id)!;
    if (accept && wrongEntries.contains(id)) throw const RemoteException(RemoteFailure.other, 'bad entry');
    if (r['status'] != 'pending') return r['status'] as String;
    r['status'] = accept ? 'added' : 'refused';
    if (!accept) return 'refused';
    Map<String, dynamic> taken(Object? row) {
      final m = Map<String, dynamic>.from(row! as Map);
      return {...m, 'client_updated_at': (m['client_updated_at'] as int) + 1, 'owner_id': userId, 'updated_at': server.stamp()};
    }

    switch (r['kind']) {
      case 'join':
        final m = server.row('group_members', '${r['group_id']}|${r['person_id']}')!;
        m
          ..['deleted_at'] = null
          ..['client_updated_at'] = (m['client_updated_at'] as int) + 1
          ..['updated_at'] = server.stamp();
      case 'expense':
        server.table('expenses')[id] = taken(r['entry']);
        for (final p in r['parts'] as List) {
          server.table('expense_participants')[(p as Map)['id'] as String] = taken(p);
        }
      case 'settlement':
        server.table('settlements')[id] = taken(r['entry']);
    }
    return 'added';
  }

  @override
  Future<String?> joinGroup(String code, String personId, String? displayName) async {
    _maybeFail();
    final g = _groupByCode(code);
    if (g == null) throw const RemoteException(RemoteFailure.other, 'invalid invite code');
    if (server.wasRemoved(userId!, g['id'])) {
      _request('join|${g['id']}|$userId', g['id'] as String, 'join', 'pending');
      return null;
    }
    final people = server.table('people');
    final p = people[personId];
    final now = DateTime.now().millisecondsSinceEpoch;
    if (p != null) {
      if (p['user_id'] != null && p['user_id'] != userId) {
        throw const RemoteException(RemoteFailure.other, 'person already claimed');
      }
      p['user_id'] = userId;
      p['client_updated_at'] = (p['client_updated_at'] as int) + 1;
      p['updated_at'] = server.stamp();
    } else {
      people[personId] = {
        'id': personId, 'owner_id': userId, 'user_id': userId, 'display_name': displayName ?? 'Member',
        'avatar_color_hex': '#10B981', 'phone': null, 'created_at': now, 'client_updated_at': now,
        'deleted_at': null, 'updated_at': server.stamp(),
      };
    }
    server.table('group_members')['${g['id']}|$personId'] = {
      'group_id': g['id'], 'person_id': personId, 'owner_id': userId, 'created_at': now,
      'client_updated_at': now, 'deleted_at': null, 'updated_at': server.stamp(),
    };
    return g['id'] as String;
  }
}

class Device {
  Device(this.server, this.uid, {String? email})
      : db = AppDatabase(NativeDatabase.memory()),
        prefs = MemPrefs() {
    server.profiles.putIfAbsent(uid, () => RemoteProfile(email: email ?? '$uid@example.com'));
    api = FakeRemoteApi(server, uid);
    service = SyncService(
      db: db,
      api: api,
      prefs: prefs,
      debounce: const Duration(milliseconds: 20),
      wait: (d) async => delays.add(d),
    );
  }

  final FakeServer server;
  final String uid;
  final AppDatabase db;
  final MemPrefs prefs;
  late final FakeRemoteApi api;
  late final SyncService service;
  final delays = <Duration>[];

  Future<void> dispose() async {
    service.dispose();
    await db.close();
  }

  Future<String> expenseDescription(String id) async =>
      (await (db.select(db.expenses)..where((t) => t.id.equals(id))).getSingle()).description;

  Future<void> setExpense(String id, String description, int updatedAt) => db.customStatement(
      'UPDATE expenses SET description = ?, updated_at = ? WHERE id = ?', [description, updatedAt, id]);
}

class Ledger {
  Ledger(this.me, this.bob, this.group, this.expense);

  final String me, bob, group, expense;
}

/// You + Bob, a group with both, one 100.00 expense paid by You, split equally.
Future<Ledger> seedLedger(AppDatabase db) async {
  final me = _uuidGen.v4(), bob = _uuidGen.v4(), g = _uuidGen.v4(), e = _uuidGen.v4();
  await db.insertPeople([
    PeopleCompanion.insert(
        id: me, displayName: 'You', isCurrentUser: const Value(true), createdAt: _t0, updatedAt: _t0),
    PeopleCompanion.insert(id: bob, displayName: 'Bob', createdAt: _t0, updatedAt: _t0),
  ]);
  await db.insertGroup(
      GroupsCompanion.insert(id: g, name: 'Trip', inviteCode: _code, createdAt: _t0, updatedAt: _t0));
  await db.insertGroupMembers([
    GroupMembersCompanion.insert(groupId: g, personId: me, createdAt: _t0, updatedAt: _t0),
    GroupMembersCompanion.insert(groupId: g, personId: bob, createdAt: _t0, updatedAt: _t0),
  ]);
  await db.saveExpenseWithParticipants(
    ExpensesCompanion.insert(
        id: e, groupId: Value(g), payerPersonId: me, description: 'Dinner', amount: 10000,
        dateMillis: _t0, createdAt: _t0, updatedAt: _t0),
    [
      ExpenseParticipantsCompanion.insert(
          id: _uuidGen.v4(), expenseId: e, personId: me, shareAmount: 5000, paidAmount: const Value(10000),
          createdAt: _t0, updatedAt: _t0),
      ExpenseParticipantsCompanion.insert(
          id: _uuidGen.v4(), expenseId: e, personId: bob, shareAmount: 5000, createdAt: _t0, updatedAt: _t0),
    ],
    _t0,
  );
  return Ledger(me, bob, g, e);
}

// ---------------------------------------------------------------- tests

void main() {
  late FakeServer server;
  late List<Device> devices;

  Device device(String uid, {String? email}) {
    final d = Device(server, uid, email: email);
    devices.add(d);
    return d;
  }

  setUp(() {
    server = FakeServer();
    devices = [];
  });
  tearDown(() async {
    for (final d in devices) {
      await d.dispose();
    }
  });

  test('two phones edit one expense offline: only the newest split survives everywhere', () async {
    final a = device('ua', email: 'alice@example.com');
    final l = await seedLedger(a.db);
    await a.service.syncNow();
    final b = device('ub', email: 'bob@example.com');
    await b.service.syncNow();

    Future<void> edit(Device d, int amount, int at) => d.db.saveExpenseWithParticipants(
          ExpensesCompanion.insert(
              id: l.expense, groupId: Value(l.group), payerPersonId: l.me, description: 'Dinner',
              amount: amount, dateMillis: _t0, createdAt: at, updatedAt: at),
          [
            for (final p in [l.me, l.bob])
              ExpenseParticipantsCompanion.insert(
                  id: _uuidGen.v4(), expenseId: l.expense, personId: p, shareAmount: amount ~/ 2,
                  createdAt: at, updatedAt: at),
          ],
          at,
        );
    await edit(a, 12000, _t0 + 1000);
    await edit(b, 20000, _t0 + 2000); // newest edit wins

    for (final d in [a, b, a, b]) {
      await d.service.syncNow();
      expect(d.service.status.phase, SyncPhase.idle);
    }

    for (final d in [a, b]) {
      expect((await d.db.getLiveExpense(l.expense))!.amount, 20000);
      final parts = await d.db.getLiveParticipants(l.expense);
      expect(parts.map((p) => p.shareAmount), [10000, 10000]);
    }
    // The losing rows are tombstoned on the server too.
    final live = server.table('expense_participants').values.where((r) => r['deleted_at'] == null);
    expect(live.map((r) => r['share_amount']), [10000, 10000]);
  });

  group('push / pull round trip', () {
    test('device A pushes its ledger, empty device B pulls it', () async {
      final a = device('ua', email: 'alice@example.com');
      final l = await seedLedger(a.db);

      await a.service.syncNow();
      expect(a.service.status.phase, SyncPhase.idle);
      expect(a.service.status.lastSyncedAt, isNotNull);
      expect(server.table('people'), hasLength(2));
      expect(server.table('groups'), hasLength(1));
      expect(server.table('group_members'), hasLength(2));
      expect(server.table('expenses'), hasLength(1));
      expect(server.table('expense_participants'), hasLength(2));
      // Remote shape: client_updated_at, boolean, no local-only column.
      final remoteGroup = server.table('groups').values.single;
      expect(remoteGroup['client_updated_at'], _t0);
      expect(remoteGroup['simplify_debts'], isFalse);
      expect(server.table('people').values.every((p) => !p.containsKey('is_current_user')), isTrue);
      // First sign-in: "You" is linked to the account and named after the email.
      final me = await a.db.getCurrentUserOnce();
      expect(me!.id, l.me);
      expect(me.userId, 'ua');
      expect(me.displayName, 'Alice');
      expect(server.profiles['ua']!.personId, l.me);

      final b = device('ub', email: 'bob@example.com');
      await b.service.syncNow();
      expect(b.service.status.phase, SyncPhase.idle);
      expect(await b.db.select(b.db.groups).get(), hasLength(1));
      expect(await b.db.select(b.db.expenses).get(), hasLength(1));
      expect(await b.db.select(b.db.expenseParticipants).get(), hasLength(2));
      expect(await b.db.select(b.db.groupMembers).get(), hasLength(2));
      final pulled = await (b.db.select(b.db.expenses)..where((t) => t.id.equals(l.expense))).getSingle();
      expect(pulled.amount, 10000);
      expect(pulled.description, 'Dinner');
      // isCurrentUser is per device: B's own person, not A's.
      final bMe = await b.db.getCurrentUserOnce();
      expect(bMe!.userId, 'ub');
      expect(bMe.id, isNot(l.me));
      final aOnB = await (b.db.select(b.db.people)..where((t) => t.id.equals(l.me))).getSingle();
      expect(aOnB.isCurrentUser, isFalse);
      expect(aOnB.userId, 'ua');
    });

    test('a second run with no changes pushes nothing new (echo is a no-op)', () async {
      final a = device('ua');
      final l = await seedLedger(a.db);
      await a.service.syncNow();
      final before = Map<String, dynamic>.from(server.row('expenses', l.expense)!);
      await a.service.syncNow();
      expect(server.row('expenses', l.expense)!['updated_at'], before['updated_at']);
      expect(a.service.status.phase, SyncPhase.idle);
    });

    test('pulls in pages of 500 until empty', () async {
      for (var i = 0; i < 1100; i++) {
        final id = 'c${i.toString().padLeft(5, '0')}';
        server.table('expense_comments')[id] = {
          'id': id, 'owner_id': 'ux', 'expense_id': 'e', 'person_id': 'p', 'body': 'hi $i',
          'created_at': _t0, 'client_updated_at': _t0, 'deleted_at': null, 'updated_at': server.stamp(),
        };
      }
      final b = device('ub');
      await b.service.syncNow();
      expect(await b.db.select(b.db.expenseComments).get(), hasLength(1100));
      expect(b.api.pullCursors['expense_comments'], hasLength(3));
    });

    test('the second pull starts 5 s before the saved cursor', () async {
      final a = device('ua');
      await seedLedger(a.db);
      await a.service.syncNow();
      final saved = DateTime.parse(a.prefs.getString('sync_pull_expenses')!);
      await a.service.syncNow();
      final cursor = a.api.pullCursors['expenses']!.last!;
      expect(cursor.afterKey, isEmpty);
      expect(DateTime.parse(cursor.updatedAt), saved.subtract(const Duration(seconds: 5)));
    });
  });

  group('conflicts and tombstones', () {
    Future<(Device, Device, Ledger)> twoSynced() async {
      final a = device('ua');
      final l = await seedLedger(a.db);
      await a.service.syncNow();
      final b = device('ub');
      await b.service.syncNow();
      return (a, b, l);
    }

    test('last write wins: the newer edit survives on both devices', () async {
      final (a, b, l) = await twoSynced();
      await a.setExpense(l.expense, 'A edit', _t0 + 2000);
      await b.setExpense(l.expense, 'B edit', _t0 + 3000);

      await b.service.syncNow(); // B reaches the server first
      await a.service.syncNow(); // A's older edit is skipped by the server, B's is pulled

      expect(server.row('expenses', l.expense)!['description'], 'B edit');
      expect(await a.expenseDescription(l.expense), 'B edit');
      expect(await b.expenseDescription(l.expense), 'B edit');
    });

    test('a stale edit that arrives later cannot overwrite a newer one', () async {
      final (a, b, l) = await twoSynced();
      await a.setExpense(l.expense, 'A newer', _t0 + 9000);
      await b.setExpense(l.expense, 'B older', _t0 + 5000);

      await a.service.syncNow();
      await b.service.syncNow(); // pushes a stale row, pulls A's

      expect(server.row('expenses', l.expense)!['description'], 'A newer');
      expect(await b.expenseDescription(l.expense), 'A newer');
      // And a pulled row never replaces a newer local one.
      await b.setExpense(l.expense, 'B local newest', _t0 + 20000);
      await a.setExpense(l.expense, 'A again', _t0 + 15000);
      await a.service.syncNow();
      await b.service.syncNow();
      expect(await b.expenseDescription(l.expense), 'B local newest');
      expect(server.row('expenses', l.expense)!['description'], 'B local newest');
    });

    test('a deleted expense is a tombstone that reaches the other device', () async {
      final (a, b, l) = await twoSynced();
      await a.db.softDeleteExpense(l.expense, _t0 + 4000);

      await a.service.syncNow();
      expect(server.row('expenses', l.expense)!['deleted_at'], _t0 + 4000);
      await b.service.syncNow();

      final onB = await (b.db.select(b.db.expenses)..where((t) => t.id.equals(l.expense))).getSingle();
      expect(onB.deletedAt, _t0 + 4000);
      expect(await b.db.watchAllExpenses().first, isEmpty);
      expect(await b.db.watchAllExpenseParticipants().first, isEmpty);
    });
  });

  group('first sign-in', () {
    test('a release install starts with only "You", and uploads just that person', () async {
      final a = device('ua');
      final repo = SplitmateRepository(a.db);
      final marker = await repo.seedIfEmpty(sample: false);
      expect(marker, isNotNull);
      expect((await a.db.select(a.db.people).get()).single.isCurrentUser, isTrue);
      expect(await a.db.select(a.db.groups).get(), isEmpty);
      expect(await a.db.select(a.db.expenses).get(), isEmpty);
      expect(await a.db.select(a.db.settlements).get(), isEmpty);
      expect(await repo.seedIfEmpty(sample: false), isNull);

      await a.prefs.setInt(sampleMarkerKey, marker!);
      await a.service.syncNow();
      expect(a.service.status.phase, SyncPhase.idle);
      expect(server.table('people'), hasLength(1));
      expect(server.table('groups'), isEmpty);
    });

    test('untouched sample data is wiped, not uploaded', () async {
      final a = device('ua');
      final repo = SplitmateRepository(a.db);
      final marker = await repo.seedIfEmpty();
      expect(marker, isNotNull);
      await a.prefs.setInt(sampleMarkerKey, marker!);

      await a.service.syncNow();

      expect(a.service.status.phase, SyncPhase.idle);
      expect(server.table('groups'), isEmpty);
      expect(server.table('expenses'), isEmpty);
      expect(server.table('people'), hasLength(1));
      final people = await a.db.select(a.db.people).get();
      expect(people, hasLength(1));
      expect(people.single.isCurrentUser, isTrue);
      expect(people.single.userId, 'ua');
    });

    test('edited sample data is kept, and its legacy ids are replaced before upload', () async {
      final a = device('ua');
      final repo = SplitmateRepository(a.db);
      final marker = await repo.seedIfEmpty();
      await a.prefs.setInt(sampleMarkerKey, marker!);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await repo.addPerson('Zed'); // a user edit after seeding

      await a.service.syncNow();

      expect(a.service.status.phase, SyncPhase.idle);
      expect(server.table('groups'), hasLength(2));
      final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
      for (final t in ['people', 'groups', 'expenses']) {
        expect(server.table(t).values.every((r) => uuid.hasMatch(r['id'] as String)), isTrue, reason: t);
      }
      expect(server.table('people').keys.any((k) => k.startsWith('person_')), isFalse);
    });

    test('an account that already has data refuses to merge with different local data', () async {
      final a = device('ua');
      await seedLedger(a.db);
      await a.service.syncNow();

      // Same account on a second phone that already has its own data.
      final c = Device(server, 'ua');
      devices.add(c);
      await seedLedger(c.db);
      await c.service.syncNow();

      expect(c.service.status.phase, SyncPhase.error);
      expect(c.service.status.needsErase, isTrue);
      expect(c.service.status.message, isNotEmpty);
      expect(await c.db.select(c.db.groups).get(), hasLength(1)); // nothing was touched
    });

    test('an account that already has data downloads it onto an empty second phone', () async {
      final a = device('ua');
      final l = await seedLedger(a.db);
      await a.service.syncNow();

      final c = Device(server, 'ua');
      devices.add(c);
      await c.service.syncNow();

      expect(c.service.status.phase, SyncPhase.idle);
      final me = await c.db.getCurrentUserOnce();
      expect(me!.id, l.me); // the profile's own person, not a new one
      expect(await c.db.select(c.db.expenses).get(), hasLength(1));
    });

    test('a different account on the same phone needs an erase first', () async {
      final a = device('ua');
      await seedLedger(a.db);
      await a.service.syncNow();

      a.api.userId = 'uz';
      server.profiles['uz'] = const RemoteProfile(email: 'zed@example.com');
      await a.service.syncNow();
      expect(a.service.status.phase, SyncPhase.error);
      expect(a.service.status.needsErase, isTrue);

      await a.service.eraseLocalAndSync();
      expect(a.service.status.phase, SyncPhase.idle);
      expect(a.service.status.needsErase, isFalse);
      expect(a.prefs.getString('sync_uid'), 'uz');
    });
  });

  group('retry and status', () {
    test('network failures are retried after 2, 4 and 8 s', () async {
      final a = device('ua');
      await seedLedger(a.db);
      a.api.failures.addAll(List.filled(2, const RemoteException(RemoteFailure.network)));

      await a.service.syncNow();
      expect(a.delays, [const Duration(seconds: 2), const Duration(seconds: 4)]);
      expect(a.service.status.phase, SyncPhase.idle);

      final b = device('ub');
      await seedLedger(b.db);
      b.api.failures.addAll(List.filled(4, const RemoteException(RemoteFailure.network)));
      await b.service.syncNow();
      expect(b.delays, [const Duration(seconds: 2), const Duration(seconds: 4), const Duration(seconds: 8)]);
      expect(b.service.status.phase, SyncPhase.offline);
      expect(b.service.status.message, isNotEmpty);
      expect(b.service.status.message, isNot(contains('RemoteException')));

      await b.service.syncNow(); // next trigger recovers
      expect(b.service.status.phase, SyncPhase.idle);
    });

    test('a non-retryable error shows a friendly message at once', () async {
      final a = device('ua');
      await seedLedger(a.db);
      a.api.failures.add(const RemoteException(RemoteFailure.other, 'boom: secret detail'));
      await a.service.syncNow();
      expect(a.delays, isEmpty);
      expect(a.service.status.phase, SyncPhase.error);
      expect(a.service.status.message, isNot(contains('boom')));
    });

    test('full resync pushes everything again and stays consistent', () async {
      final a = device('ua');
      final l = await seedLedger(a.db);
      await a.service.syncNow();
      final calls = a.api.upsertCalls;
      await a.service.fullResync();
      expect(a.api.upsertCalls, greaterThan(calls));
      expect(server.table('expenses'), hasLength(1));
      expect(await a.expenseDescription(l.expense), 'Dinner');
    });

    test('a local write triggers a debounced sync', () async {
      final a = device('ua');
      await seedLedger(a.db);
      await a.service.syncNow();
      a.service.start();

      final id = _uuidGen.v4();
      final now = DateTime.now().millisecondsSinceEpoch; // real writes are stamped "now", after the sync watermark
      await a.db.insertPerson(
          PeopleCompanion.insert(id: id, displayName: 'Carol', createdAt: now, updatedAt: now));

      for (var i = 0; i < 60 && server.row('people', id) == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(server.row('people', id), isNotNull);
    });
  });

  group('joining a group', () {
    test('a new member claims the unclaimed contact "Bob" and gets the group', () async {
      final a = device('ua');
      final l = await seedLedger(a.db);
      await a.service.syncNow();

      final b = device('ub', email: 'bobby@example.com');
      expect(await b.service.canClaimContact(), isTrue);
      final preview = await b.service.previewInvite(_code);
      expect(preview.name, 'Trip');
      expect(preview.unclaimed.map((u) => u.id), [l.bob]);

      final groupId = await b.service.joinGroup(_code, claimPersonId: l.bob);

      expect(groupId, l.group);
      final me = await b.db.getCurrentUserOnce();
      expect(me!.id, l.bob);
      expect(me.userId, 'ub');
      expect(server.profiles['ub']!.personId, l.bob);
      expect(await b.db.select(b.db.groups).get(), hasLength(1));
      expect(await b.db.select(b.db.expenses).get(), hasLength(1));
      // The empty "You" created at sign-in is gone (tombstone), not a second identity.
      final live = await b.db.watchAllPeople().first;
      expect(live.where((p) => p.userId == 'ub'), hasLength(1));
    });

    test('joining as a new person adds the caller to the group', () async {
      final a = device('ua');
      final l = await seedLedger(a.db);
      await a.service.syncNow();

      final b = device('ub');
      final groupId = await b.service.joinGroup(_code);
      expect(groupId, l.group);
      final me = await b.db.getCurrentUserOnce();
      final members = server.table('group_members').values.where((m) => m['group_id'] == l.group);
      expect(members.map((m) => m['person_id']), contains(me!.id));
    });

    test('a bad code is reported, not thrown away silently', () async {
      final b = device('ub');
      await expectLater(b.service.previewInvite('NOPE'), throwsA(isA<RemoteException>()));
    });
  });

  // Rows can become readable without changing, so they are older than the pull cursor.
  group('rows that become readable later', () {
    Future<(Device, Device, Ledger)> aliceAndZed() async {
      server.rls = true;
      final a = device('ua', email: 'alice@example.com');
      final l = await seedLedger(a.db);
      await a.service.syncNow();
      server.aMinuteLater();
      final z = device('uz', email: 'zed@example.com');
      await z.service.syncNow(); // Zed's own row moves the people cursor past Alice and Bob
      return (a, z, l);
    }

    Future<String> zedsOwnGroup(Device z, String zed) async {
      final repo = SplitmateRepository(z.db);
      final id = await repo.createGroup(name: 'Flat', type: 'Home', iconName: 'home', memberIds: [zed]);
      await repo.saveExpense(
          groupId: id, payerPersonId: zed, description: 'Rent', amount: 100, splitType: 'EQUAL',
          category: 'Food', dateMillis: _t0, shares: {zed: 100});
      return id;
    }

    test('someone who signs in and then joins sees the names of the members', () async {
      final (_, z, l) = await aliceAndZed();
      await z.service.joinGroup(_code);
      final names = (await z.db.watchMembersForGroup(l.group).first).map((p) => p.displayName).toSet();
      expect(names, {'Alice', 'Bob', 'Zed'});
    });

    test('joining a second, older group downloads its expenses', () async {
      final (_, z, l) = await aliceAndZed();
      final repo = SplitmateRepository(z.db);
      final me = (await z.db.getCurrentUserOnce())!.id;
      final own = await repo.createGroup(name: 'Flat', type: 'Home', iconName: 'home', memberIds: [me]);
      await repo.saveExpense(
          groupId: own, payerPersonId: me, description: 'Rent', amount: 100, splitType: 'EQUAL',
          category: 'Food', dateMillis: _t0, shares: {me: 100});
      await z.service.syncNow();

      await z.service.joinGroup(_code);

      expect((await z.db.watchAllGroups().first).map((g) => g.name).toSet(), {'Flat', 'Trip'});
      expect(await z.db.watchExpensesForGroup(l.group).first, hasLength(1));
      expect(await z.db.getLiveParticipants(l.expense), hasLength(2));
    });

    test('being added to a group by a friend downloads it on the next sync, also after a cut connection', () async {
      final (a, z, l) = await aliceAndZed();
      final zed = (await z.db.getCurrentUserOnce())!;
      await SplitmateRepository(z.db)
          .createGroup(name: 'Flat', type: 'Home', iconName: 'home', memberIds: [zed.id]);
      await z.service.syncNow();
      // Alice knows Zed's person (from another group) and adds it to Trip.
      final now = DateTime.now().millisecondsSinceEpoch;
      server.table('group_members')['${l.group}|${zed.id}'] = {
        'group_id': l.group, 'person_id': zed.id, 'owner_id': a.uid, 'created_at': now,
        'client_updated_at': now, 'deleted_at': null, 'updated_at': server.stamp(),
      };

      z.api.failPull = 'expenses';
      await z.service.syncNow();
      expect(z.service.status.phase, SyncPhase.error);
      await z.service.syncNow();

      expect((await z.db.watchAllGroups().first).map((g) => g.name).toSet(), {'Flat', 'Trip'});
      expect(await z.db.watchExpensesForGroup(l.group).first, hasLength(1));
      expect((await z.db.watchMembersForGroup(l.group).first).map((p) => p.displayName).toSet(), {'Alice', 'Bob', 'Zed'});
    });

    test('being taken out of a group and added back brings the expenses made in between', () async {
      final (a, z, l) = await aliceAndZed();
      await z.service.joinGroup(_code);
      await a.service.syncNow();
      final zed = (await z.db.getCurrentUserOnce())!.id;
      final alice = SplitmateRepository(a.db);
      server.aMinuteLater();
      await alice.removeMemberFromGroup(l.group, zed);
      await a.service.syncNow(); // Zed can't read this any more, so his phone still shows the group
      await alice.saveExpense(
          groupId: l.group, payerPersonId: l.me, description: 'Gap', amount: 100, splitType: 'EQUAL',
          category: 'Food', dateMillis: _t0, shares: {l.me: 50, l.bob: 50});
      await a.service.syncNow();
      server.aMinuteLater();
      await zedsOwnGroup(z, zed);
      await z.service.syncNow(); // his cursors are now newer than Gap
      server.aMinuteLater();

      await alice.addMemberToGroup(l.group, zed);
      await a.service.syncNow();
      await z.service.syncNow();
      expect((await z.db.watchExpensesForGroup(l.group).first).map((e) => e.description), contains('Gap'));
    });

    test('a connection cut while asking for names does not hide a later join', () async {
      final (a, z, l) = await aliceAndZed();
      final zed = (await z.db.getCurrentUserOnce())!.id;
      final carol = await SplitmateRepository(a.db).addPerson('Carol');
      await a.service.syncNow();
      final own = await zedsOwnGroup(z, zed);
      server.aMinuteLater();
      await SplitmateRepository(z.db).renamePerson(zed, 'Zed Z');
      await z.service.syncNow();
      void addMember(String group, String person) {
        final now = DateTime.now().millisecondsSinceEpoch;
        server.table('group_members')['$group|$person'] = {
          'group_id': group, 'person_id': person, 'owner_id': a.uid, 'created_at': now,
          'client_updated_at': now, 'deleted_at': null, 'updated_at': server.stamp(),
        };
      }

      addMember(own, carol); // Zed's phone doesn't know Carol, so it asks for people again
      z.api.failFullPull = 'people';
      await z.service.syncNow();
      expect(z.service.status.phase, SyncPhase.error);
      addMember(l.group, zed);
      await z.service.syncNow();
      expect(await z.db.watchExpensesForGroup(l.group).first, hasLength(1));
    });

    test('an old contact added to a shared group shows with a name', () async {
      final (a, z, l) = await aliceAndZed();
      final repo = SplitmateRepository(a.db);
      final carol = await repo.addPerson('Carol');
      await a.service.syncNow();
      await z.service.joinGroup(_code);
      server.aMinuteLater();
      await SplitmateRepository(z.db).renamePerson((await z.db.getCurrentUserOnce())!.id, 'Zed Z');
      await z.service.syncNow(); // the people cursor is now newer than Carol

      await repo.addMemberToGroup(l.group, carol);
      await a.service.syncNow();
      await z.service.syncNow();

      final names = (await z.db.watchMembersForGroup(l.group).first).map((p) => p.displayName);
      expect(names, contains('Carol'));
    });
  });

  group('settling up and leaving', () {
    /// Alice and Zed in Trip, both phones in sync; Zed owes Alice 50.
    Future<(Device, Device, Ledger, String)> zedOwes() async {
      server.rls = true;
      final a = device('ua', email: 'alice@example.com');
      final l = await seedLedger(a.db);
      await a.service.syncNow();
      final z = device('uz', email: 'zed@example.com');
      await z.service.syncNow();
      await z.service.joinGroup(_code);
      await a.service.syncNow();
      final zed = (await z.db.getCurrentUserOnce())!.id;
      await SplitmateRepository(a.db).saveExpense(
          groupId: l.group, payerPersonId: l.me, description: 'Tea', amount: 100, splitType: 'EQUAL',
          category: 'Food', dateMillis: _t0, shares: {l.me: 50, zed: 50});
      await a.service.syncNow();
      server.aMinuteLater();
      await z.service.syncNow();
      return (a, z, l, zed);
    }

    Future<void> pay(Device d, Ledger l, String zed, int amount) => SplitmateRepository(d.db)
        .recordSettlement(groupId: l.group, fromPersonId: zed, toPersonId: l.me, amount: amount);

    Future<void> leave(Device d, Ledger l, String zed) async {
      await d.prefs.setString(leftGroupsKey, '["${l.group}"]');
      expect(await SplitmateRepository(d.db).removeMemberIfSettled(l.group, zed), isTrue);
    }

    test('the others hear about a payment once, the payer does not', () async {
      final (a, z, l, zed) = await zedOwes();
      final toldAlice = <List<String>>[], toldZed = <List<String>>[];
      a.service.paymentsStream.listen(toldAlice.add);
      z.service.paymentsStream.listen(toldZed.add);
      await pay(z, l, zed, 20);
      await z.service.syncNow();
      await a.service.syncNow();
      await a.service.syncNow(); // the last rows are pulled again: not news
      await z.service.syncNow();
      expect(toldAlice, hasLength(1));
      expect(toldZed, isEmpty);
      final news = (await SplitmateRepository(a.db).paymentNews(toldAlice.single)).single;
      expect(paymentNewsText(news), 'Zed paid you ₹0.20 in Trip.');
      expect(news.payerDone, isFalse);

      server.aMinuteLater();
      await pay(z, l, zed, 30);
      await z.service.syncNow();
      await a.service.syncNow();
      final done = (await SplitmateRepository(a.db).paymentNews(toldAlice.last)).single;
      expect(paymentNewsText(done), 'Zed paid you ₹0.30 in Trip. Zed owes nothing more there.');
    });

    test('old payments are no news on a new phone or for a new member', () async {
      final (_, z, l, zed) = await zedOwes();
      await pay(z, l, zed, 20);
      await z.service.syncNow();
      final a2 = device('ua'), c = device('uc', email: 'cat@example.com');
      await c.service.syncNow();
      final told = <List<String>>[];
      a2.service.paymentsStream.listen(told.add);
      c.service.paymentsStream.listen(told.add);
      await a2.service.syncNow();
      await c.service.joinGroup(_code);
      expect(await a2.db.watchSettlementsForGroup(l.group).first, hasLength(1));
      expect(await c.db.watchSettlementsForGroup(l.group).first, hasLength(1));
      expect(told, isEmpty);
    });

    test('settle up and leave without internet: the payment arrives first, as a normal one', () async {
      final (a, z, l, zed) = await zedOwes();
      await SplitmateRepository(z.db).saveExpense(
          groupId: l.group, payerPersonId: zed, description: 'Cake', amount: 100, splitType: 'EQUAL',
          category: 'Food', dateMillis: _t0, shares: {l.me: 50, zed: 50});
      await pay(z, l, zed, 20);
      await SplitmateRepository(z.db)
          .recordSettlement(groupId: l.group, fromPersonId: l.me, toPersonId: zed, amount: 20);
      await leave(z, l, zed);
      await z.service.syncNow();
      expect(z.service.status.message, isNull);
      expect(server.table('group_requests'), isEmpty);
      await a.service.syncNow();
      final detail = (await SplitmateRepository(a.db).getGroupDetailStream(l.group).first)!;
      expect(detail.members.map((m) => m.id), isNot(contains(zed)));
      expect(detail.expenses.map((e) => e.description), containsAll(['Tea', 'Cake']));
      expect(detail.pairwiseDebts.where((d) => d.fromPerson.id == zed || d.toPerson.id == zed), isEmpty);

      z.api.uploaded.clear();
      await z.service.fullResync();
      expect(z.api.uploaded.toSet(), {'people'}, reason: 'left for good: nothing of it is sent again');
    });

    test('leaving while a sync runs: nothing is sent without its split', () async {
      final (a, z, l, zed) = await zedOwes();
      await pay(z, l, zed, 50);
      await SplitmateRepository(z.db).saveExpense(
          groupId: l.group, payerPersonId: zed, description: 'Cake', amount: 100, splitType: 'EQUAL',
          category: 'Food', dateMillis: _t0, shares: {l.me: 50, zed: 50});
      await SplitmateRepository(z.db)
          .recordSettlement(groupId: l.group, fromPersonId: l.me, toPersonId: zed, amount: 50);
      final own = await SplitmateRepository(z.db)
          .createGroup(name: 'Flat', type: 'Home', iconName: 'home', memberIds: [zed, l.me]);
      await SplitmateRepository(z.db).saveExpense(
          groupId: own, payerPersonId: zed, description: 'Rent', amount: 100, splitType: 'EQUAL',
          category: 'Home', dateMillis: _t0, shares: {l.me: 50, zed: 50});
      z.api.onUpsert = (table) async {
        if (table != 'expenses') return;
        z.api.onUpsert = null;
        await leave(z, l, zed);
      };
      await z.service.syncNow();
      await z.service.syncNow();
      await a.service.syncNow();
      final detail = (await SplitmateRepository(a.db).getGroupDetailStream(l.group).first)!;
      expect(detail.members.map((m) => m.id), isNot(contains(zed)));
      expect(detail.expenses.map((e) => e.description), containsAll(['Tea', 'Cake']));
      expect(detail.pairwiseDebts.where((d) => d.fromPerson.id == zed || d.toPerson.id == zed), isEmpty);
      expect(server.table('group_requests'), isEmpty);
    });

    test('a cut connection while leaving: the next sync finishes it', () async {
      final (a, z, l, zed) = await zedOwes();
      await pay(z, l, zed, 50);
      await leave(z, l, zed);
      z.api.failOn = 'settlements';
      await z.service.syncNow();
      expect(z.service.status.phase, SyncPhase.offline);
      z.api.failOn = null;
      await z.service.syncNow();
      await a.service.syncNow();
      expect((await a.db.watchMembersForGroup(l.group).first).map((m) => m.id), isNot(contains(zed)));
      expect(await a.db.watchSettlementsForGroup(l.group).first, hasLength(1));
    });
  });

  group('someone removed from a group', () {
    /// Alice's Trip with Bob and Zed; Zed's phone is in sync, then Alice removes him.
    Future<(Device, Device, Ledger, String)> zedIsRemoved() async {
      server.rls = true;
      final a = device('ua', email: 'alice@example.com');
      final l = await seedLedger(a.db);
      await a.service.syncNow();
      server.aMinuteLater();
      final z = device('uz', email: 'zed@example.com');
      await z.service.syncNow();
      expect(await z.service.joinGroup(_code), l.group);
      await a.service.syncNow();
      final zed = (await z.db.getCurrentUserOnce())!.id;
      await SplitmateRepository(a.db).removeMemberFromGroup(l.group, zed);
      await a.service.syncNow();
      server.aMinuteLater();
      return (a, z, l, zed);
    }

    /// An expense [d] pays for, split with [other].
    Future<void> tea(Device d, String group, String me, String other, {String what = 'Tea', String? id}) =>
        SplitmateRepository(d.db).saveExpense(
            id: id, groupId: group, payerPersonId: me, description: what, amount: 100, splitType: 'EQUAL',
            category: 'Food', dateMillis: _t0, shares: {me: 50, other: 50});

    Future<List<String>> expensesIn(Device d, String group) async =>
        [for (final e in await d.db.watchExpensesForGroup(group).first) e.description]..sort();

    test('their phone finds out, and the rest keeps syncing', () async {
      final (_, z, l, zed) = await zedIsRemoved();
      final own = await SplitmateRepository(z.db)
          .createGroup(name: 'Flat', type: 'Home', iconName: 'home', memberIds: [zed]);
      await tea(z, own, zed, l.me);
      expect(await z.db.watchGroupsIWasRemovedFrom().first, isEmpty);
      await z.service.syncNow();

      expect(z.service.status.phase, SyncPhase.idle);
      expect(await z.db.watchGroupsIWasRemovedFrom().first, {l.group});
      expect(server.table('groups').keys, contains(own));
      expect(await expensesIn(z, l.group), ['Dinner']); // the old copy stays
    });

    test('new entries go to the group; accepted ones come back, the others do not', () async {
      final (a, z, l, zed) = await zedIsRemoved();
      await tea(z, l.group, zed, l.me);
      await tea(z, l.group, zed, l.me, what: 'Cake');
      await SplitmateRepository(z.db)
          .recordSettlement(groupId: l.group, fromPersonId: zed, toPersonId: l.me, amount: 20);
      await z.service.syncNow();
      expect(z.service.status.message, isNull);
      expect(await expensesIn(z, l.group), ['Dinner']);
      final sent = await z.service.requestsStream.first;
      expect(sent.map((r) => (r.mine, r.pending)), everyElement((true, true)));

      await a.service.syncNow();
      expect(await expensesIn(a, l.group), ['Dinner']);
      final asked = await a.service.requestsStream.first;
      expect(asked.map((r) => r.description), unorderedEquals(['Tea', 'Cake', null]));
      expect(asked.map((r) => r.amount), unorderedEquals([100, 100, 20]));
      expect(asked.every((r) => !r.mine && r.personId == zed), isTrue);

      await a.service.answerRequests({for (final r in asked) r.id: r.description != 'Cake'});
      server.aMinuteLater();
      await z.service.syncNow();
      for (final d in [a, z]) {
        expect(await expensesIn(d, l.group), ['Dinner', 'Tea']);
        expect((await d.db.watchSettlementsForGroup(l.group).first).map((s) => s.amount), [20]);
        final net = (await SplitmateRepository(d.db).getGroupDetailStream(l.group).first)!
            .pairwiseDebts
            .where((x) => x.fromPerson.id == l.me && x.toPerson.id == zed)
            .map((x) => x.amount);
        expect(net, [70]); // 50 for the tea, and 20 Zed paid on top
      }
      expect((await z.service.requestsStream.first).map((r) => r.status).toSet(),
          {GroupRequestStatus.added, GroupRequestStatus.refused});
      expect(await a.service.requestsStream.first, isEmpty);
    });

    test('a change to an old expense is undone on their phone, not sent', () async {
      final (a, z, l, zed) = await zedIsRemoved();
      await tea(z, l.group, zed, l.bob, what: 'Mine now', id: l.expense);
      await z.service.syncNow();
      await a.service.syncNow();
      expect(await expensesIn(a, l.group), ['Dinner']);
      expect(await expensesIn(z, l.group), isEmpty); // not in it, so not told what it says now
      final r = (await z.service.requestsStream.first).single;
      expect((r.kind, r.status, r.description), (GroupRequestKind.change, GroupRequestStatus.refused, 'Mine now'));
      expect(await a.service.requestsStream.first, isEmpty);
    });

    test('a full resync does not send the old copy of the group', () async {
      final (_, z, _, _) = await zedIsRemoved();
      await z.service.syncNow();
      z.api.uploaded.clear();
      await z.service.fullResync();
      expect(z.api.uploaded.toSet(), {'people'});
      expect(server.table('group_requests'), isEmpty);
    });

    test('without the newest database rules nothing is lost or stuck', () async {
      final (a, z, l, zed) = await zedIsRemoved();
      z.api.noRequests = const RemoteException(RemoteFailure.other, 'function not found');
      await tea(z, l.group, zed, l.me);
      await z.service.syncNow();
      expect(z.service.status.phase, SyncPhase.idle);
      expect(z.service.status.message, contains('saved on this phone'));
      expect(await expensesIn(z, l.group), ['Dinner', 'Tea']);

      z.api.noRequests = null; // the owner ran the new file
      await z.service.syncNow();
      await a.service.syncNow();
      expect(z.service.status.message, isNull);
      expect((await a.service.requestsStream.first).single.description, 'Tea');
    });

    test('let back in before the entries were offered: they upload as usual', () async {
      final (a, z, l, zed) = await zedIsRemoved();
      z.api.noRequests = const RemoteException(RemoteFailure.other, 'function not found');
      await tea(z, l.group, zed, l.me);
      await z.service.syncNow();
      await SplitmateRepository(a.db).addMemberToGroup(l.group, zed);
      await a.service.syncNow();
      await z.service.syncNow();
      await z.service.syncNow();
      await a.service.syncNow();
      expect(await expensesIn(a, l.group), ['Dinner', 'Tea']);
      expect(await a.db.getLiveParticipants((await a.db.watchExpensesForGroup(l.group).first)
          .firstWhere((e) => e.description == 'Tea').id), hasLength(2));
    });

    test('the old invite asks, and a yes brings the group back', () async {
      final (a, z, l, zed) = await zedIsRemoved();
      await z.service.syncNow();
      expect(await z.service.joinGroup(_code), isNull);
      expect(await z.db.watchGroupsIWasRemovedFrom().first, {l.group});
      expect((await z.service.requestsStream.first).single.kind, GroupRequestKind.join);
      await tea(a, l.group, l.me, l.bob, what: 'Meanwhile');
      await a.service.syncNow();
      final ask = (await a.service.requestsStream.first).single;
      expect((ask.kind, ask.personId), (GroupRequestKind.join, zed));

      await a.service.answerRequests({ask.id: true});
      server.aMinuteLater();
      await z.service.syncNow();
      expect(await z.db.watchGroupsIWasRemovedFrom().first, isEmpty);
      expect(await expensesIn(z, l.group), ['Dinner', 'Meanwhile']);
    });

    /// Zed and Alice share Tea, Zed paid his 50 back, then he is removed.
    Future<(Device, Device, Ledger, String, String)> zedSharedTea() async {
      server.rls = true;
      final a = device('ua', email: 'alice@example.com');
      final l = await seedLedger(a.db);
      await a.service.syncNow();
      final z = device('uz', email: 'zed@example.com');
      await z.service.syncNow();
      await z.service.joinGroup(_code);
      await a.service.syncNow();
      final zed = (await z.db.getCurrentUserOnce())!.id;
      await tea(a, l.group, l.me, zed);
      await SplitmateRepository(a.db)
          .recordSettlement(groupId: l.group, fromPersonId: zed, toPersonId: l.me, amount: 50);
      await a.service.syncNow();
      server.aMinuteLater();
      await z.service.syncNow();
      expect(await SplitmateRepository(a.db).removeMemberIfSettled(l.group, zed), isTrue);
      await a.service.syncNow();
      server.aMinuteLater();
      final id = (await a.db.watchExpensesForGroup(l.group).first).firstWhere((e) => e.description == 'Tea').id;
      return (a, z, l, zed, id);
    }

    Future<void> nothingChanged(Device a, Device z, Ledger l, String zed) async {
      server.aMinuteLater();
      await a.service.syncNow();
      expect(z.service.status.message, isNull);
      for (final d in [a, z]) {
        expect(await expensesIn(d, l.group), contains('Tea'));
        final detail = (await SplitmateRepository(d.db).getGroupDetailStream(l.group).first)!;
        expect(detail.pairwiseDebts.where((x) => x.fromPerson.id == zed || x.toPerson.id == zed), isEmpty);
      }
    }

    test('deleting an old expense they shared changes nobody\'s balance', () async {
      final (a, z, l, zed, id) = await zedSharedTea();
      await SplitmateRepository(z.db).deleteExpense(id);
      await z.service.syncNow();
      await nothingChanged(a, z, l, zed);
    });

    test('an old expense cannot be moved out of the group', () async {
      final (a, z, l, zed, id) = await zedSharedTea();
      await SplitmateRepository(z.db).saveExpense(
          id: id, groupId: null, payerPersonId: l.me, description: 'Tea', amount: 100, splitType: 'EQUAL',
          category: 'Food', dateMillis: _t0, shares: {l.me: 50, zed: 50});
      await z.service.syncNow();
      await nothingChanged(a, z, l, zed);
    });

    test('an expense moved into the group they are out of goes back where it was', () async {
      final (a, z, l, zed) = await zedIsRemoved();
      final own = await SplitmateRepository(z.db)
          .createGroup(name: 'Flat', type: 'Home', iconName: 'home', memberIds: [zed]);
      await tea(z, own, zed, l.me);
      await z.service.syncNow(); // Flat is up, and the removal is known
      final id = (await z.db.watchExpensesForGroup(own).first).single.id;
      await tea(z, l.group, zed, l.me, id: id);
      for (var i = 0; i < 2; i++) {
        await z.service.syncNow();
        expect(z.service.status.message, isNull);
      }
      expect(await expensesIn(z, own), ['Tea']);
      expect(await expensesIn(z, l.group), ['Dinner']);
      await a.service.syncNow();
      expect(await expensesIn(a, l.group), ['Dinner']);
    });

    test('a request that makes no sense does not stop sync', () async {
      final (a, _, l, zed) = await zedIsRemoved();
      server.table('group_requests')['bad'] = {'id': 'bad', 'group_id': l.group, 'status': 'pending', 'kind': 'nonsense'};
      server.table('group_requests')['odd'] = {
        'id': 'odd', 'group_id': l.group, 'person_id': zed, 'owner_id': 'uz', 'status': 'pending',
        'kind': 'expense', 'entry': {'amount': 5}, 'parts': [{'id': 'zz'}],
      };
      await a.service.syncNow();
      expect(a.service.status.phase, SyncPhase.idle);
      expect((await a.service.requestsStream.first).map((r) => r.id), ['odd']);
    });

    test('answers: someone else was first, or the entry is wrong; the rest still counts', () async {
      final (a, z, l, zed) = await zedIsRemoved();
      for (final what in ['Tea', 'Cake', 'Bus']) {
        await tea(z, l.group, zed, l.me, what: what);
      }
      await z.service.syncNow();
      await a.service.syncNow();
      final ids = {for (final r in await a.service.requestsStream.first) r.description: r.id};
      a.api.wrongEntries.add(ids['Tea']!);
      server.row('group_requests', ids['Cake']!)!['status'] = 'refused';
      final result = await a.service.answerRequests({for (final id in ids.values) id: true});
      expect((result.tooLate, result.failed), (1, 1));
      expect(await expensesIn(a, l.group), ['Bus', 'Dinner']);
    });
  });

  test('a deleted group leaves every member\'s phone and is not shown as a removal', () async {
    server.rls = true;
    final a = device('ua', email: 'alice@example.com');
    final l = await seedLedger(a.db);
    await a.service.syncNow();
    server.aMinuteLater();
    final z = device('uz', email: 'zed@example.com');
    await z.service.syncNow();
    await z.service.joinGroup(_code);
    server.aMinuteLater();
    await a.service.syncNow();
    await SplitmateRepository(a.db).deleteGroup(l.group);
    await a.service.syncNow();
    await z.service.syncNow();
    expect(await z.db.watchAllGroups().first, isEmpty);
    expect(await z.db.watchAllExpenses().first, isEmpty);
    expect(await z.db.watchGroupsIWasRemovedFrom().first, isEmpty);
  });

  // Every phone has its own clock; none of them may lose an edit because of it.
  group('clocks that disagree', () {
    const hour = 3600000;

    Future<(Device, Device, Ledger)> aliceAndFastBob() async {
      final a = device('ua', email: 'alice@example.com');
      final l = await seedLedger(a.db);
      await a.service.syncNow();
      final b = device('ub', email: 'bob@example.com');
      await b.service.syncNow();
      // Bob's clock runs an hour fast.
      await b.setExpense(l.expense, 'From the future', DateTime.now().millisecondsSinceEpoch + hour);
      await b.service.syncNow();
      await a.service.syncNow();
      expect(await a.expenseDescription(l.expense), 'From the future');
      await a.service.syncNow(); // echoes Bob's row
      return (a, b, l);
    }

    test('a new expense still uploads after a friend with a fast clock', () async {
      final (a, _, l) = await aliceAndFastBob();
      await SplitmateRepository(a.db).saveExpense(
          groupId: l.group, payerPersonId: l.me, description: 'Tea', amount: 100, splitType: 'EQUAL',
          category: 'Food', dateMillis: _t0, shares: {l.me: 50, l.bob: 50});
      await a.service.syncNow();
      expect(server.table('expenses').values.map((e) => e['description']), contains('Tea'));
    });

    test('the edit history still shows this phone\'s own time', () async {
      final (a, _, l) = await aliceAndFastBob();
      await SplitmateRepository(a.db).deleteExpense(l.expense);
      final entry = (await SplitmateRepository(a.db).historyStream(l.expense).first)
          .firstWhere((h) => h.action == 'deleted');
      expect(entry.createdAt, lessThanOrEqualTo(DateTime.now().millisecondsSinceEpoch));
    });

    test('an edit made after seeing the friend\'s version wins on both phones', () async {
      final (a, b, l) = await aliceAndFastBob();
      await SplitmateRepository(a.db).saveExpense(
          id: l.expense, groupId: l.group, payerPersonId: l.me, description: 'Corrected', amount: 20000,
          splitType: 'EQUAL', category: 'Food', dateMillis: _t0, shares: {l.me: 10000, l.bob: 10000});
      await a.service.syncNow();
      await b.service.syncNow();
      for (final d in [a, b]) {
        expect(await d.expenseDescription(l.expense), 'Corrected');
        expect((await d.db.getLiveParticipants(l.expense)).map((p) => p.shareAmount), [10000, 10000]);
      }
    });
  });

  test('undo of a delete beats an edit made on another phone before the delete', () async {
    final a = device('ua', email: 'alice@example.com');
    final l = await seedLedger(a.db);
    await a.service.syncNow();
    final b = device('ub', email: 'bob@example.com');
    await b.service.syncNow();
    await SplitmateRepository(b.db).saveExpense(
        id: l.expense, groupId: l.group, payerPersonId: l.me, description: 'Dinner', amount: 30000,
        splitType: 'EQUAL', category: 'Food', dateMillis: _t0, shares: {l.me: 15000, l.bob: 15000});
    final repo = SplitmateRepository(a.db);
    final before = (await a.db.getLiveExpense(l.expense))!;
    await repo.deleteExpense(l.expense);
    await b.service.syncNow();
    await a.service.syncNow();
    await repo.restoreExpense(l.expense);
    for (final d in [a, b, a, b]) {
      await d.service.syncNow();
    }
    for (final d in [a, b]) {
      expect((await d.db.getLiveExpense(l.expense))!.amount, before.amount);
      final shares = (await d.db.getLiveParticipants(l.expense)).map((p) => p.shareAmount);
      expect(shares.fold(0, (x, y) => x + y), before.amount);
    }
  });

  group('offline mode', () {
    test('without Supabase there is no session and no sync service', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(supabaseReadyProvider), isFalse);
      expect(c.read(supabaseClientProvider), isNull);
      expect(c.read(remoteApiProvider), isNull);
      expect(c.read(syncServiceProvider), isNull);
      expect(c.read(signedInUidProvider), isNull);
      c.listen(syncStatusProvider, (_, _) {}); // Riverpod 3 pauses unlistened stream providers
      expect(await c.read(syncStatusProvider.future), isNull);
    });
  });

  group('sign-out safety (pushPending)', () {
    AuthActions actionsFor(SyncService? service) {
      final c = ProviderContainer(overrides: [syncServiceProvider.overrideWithValue(service)]);
      addTearDown(c.dispose);
      return c.read(authActionsProvider);
    }

    test('offline mode has nothing to push', () async {
      expect(await actionsFor(null).pushPending(), isTrue);
    });

    test('pending edits reach the server before sign-out', () async {
      final a = device('ua');
      final l = await seedLedger(a.db);
      expect(await actionsFor(a.service).pushPending(), isTrue);
      expect(server.row('expenses', l.expense), isNotNull);
    });

    test('a failed push is reported so the UI can warn', () async {
      final a = device('ua');
      await seedLedger(a.db);
      a.api.failures.addAll(List.filled(20, const RemoteException(RemoteFailure.network)));
      expect(await actionsFor(a.service).pushPending(), isFalse);
      expect(server.table('expenses'), isEmpty);
    });
  });

  group('mappers', () {
    final people = syncTables.firstWhere((s) => s.name == 'people');
    final groups = syncTables.firstWhere((s) => s.name == 'groups');

    test('toRemote renames updated_at, drops other users\' user_id and converts booleans', () {
      final row = {
        'id': 'p', 'display_name': 'X', 'is_current_user': 1, 'avatar_color_hex': '#fff', 'phone': null,
        'user_id': 'other', 'created_at': 1, 'updated_at': 2, 'deleted_at': null,
      };
      final mine = toRemote(people, row, myUid: 'me');
      expect(mine.containsKey('user_id'), isFalse);
      expect(mine['client_updated_at'], 2);
      expect(mine.containsKey('updated_at'), isFalse);
      expect(mine.containsKey('is_current_user'), isFalse);
      expect(toRemote(people, {...row, 'user_id': 'me'}, myUid: 'me')['user_id'], 'me');

      final g = toRemote(groups, {
        'id': 'g', 'name': 'n', 'type': 'Trip', 'icon_name': 'beach', 'invite_code': 'C',
        'simplify_debts': 1, 'created_at': 1, 'updated_at': 2, 'deleted_at': null,
      });
      expect(g['simplify_debts'], isTrue);
    });

    test('fromRemote maps back in column order and ignores server-only columns', () {
      final values = fromRemote(groups, {
        'id': 'g', 'name': 'n', 'type': 'Trip', 'icon_name': 'beach', 'invite_code': 'C',
        'simplify_debts': true, 'created_at': 1, 'client_updated_at': 2, 'deleted_at': null,
        'owner_id': 'u', 'updated_at': '2026-01-01T00:00:00Z',
      });
      expect(values, ['g', 'n', 'Trip', 'beach', 'C', 1, 1, 2, null]);
    });
  });

  group('server invite payload (v2)', () {
    test('round trip, bare code, and v1 payloads stay separate', () {
      final payload = encodeServerInvite(_code);
      expect(decodeServerInvite(payload), _code);
      expect(decodeServerInvite(inviteLink(payload).split('d=').last), _code);
      expect(decodeServerInvite(_code), _code);
      expect(decodeServerInvite(_code.toLowerCase()), _code);
      expect(decodeGroupInvite(payload), isNull); // v2 is not a v1 snapshot

      final v1 = encodeGroupInvite(const GroupInvite(name: 'Trip', type: 'Trip', icon: 'beach', members: []))!;
      expect(decodeServerInvite(v1), isNull);
      expect(decodeGroupInvite(v1), isNotNull);
    });

    test('garbage is rejected', () {
      expect(decodeServerInvite(null), isNull);
      expect(decodeServerInvite(''), isNull);
      expect(decodeServerInvite('abc'), isNull);
      expect(decodeServerInvite('not a code!'), isNull);
      expect(decodeServerInvite(encodeServerInvite('x y')), isNull);
    });
  });
}
