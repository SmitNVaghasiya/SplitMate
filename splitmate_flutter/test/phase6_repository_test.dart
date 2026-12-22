// Phase 6 repository methods: updateGroup, updateSettlement, settlement history /
// by-id streams, and the balance-gated deletes (group, member, friend).
// In-memory database, no device needed.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';

const _old = 1000; // a createdAt/updatedAt far in the past, to see re-stamping

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) =>
    PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: _old,
      updatedAt: _old,
    );

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = SplitmateRepository(db);
    await db.insertPeople([
      _person('me', 'You', isCurrent: true),
      _person('alice', 'Alice'),
      _person('bob', 'Bob'),
    ]);
  });

  tearDown(() async => db.close());

  Future<GroupRow> groupRow(String id) =>
      (db.select(db.groups)..where((t) => t.id.equals(id))).getSingle();
  Future<SettlementRow> settlementRow(String id) =>
      (db.select(db.settlements)..where((t) => t.id.equals(id))).getSingle();

  // me paid 10000 for a group split with alice: alice owes me 5000.
  Future<String> groupWithOpenDebt() async {
    final gid = await repo.createGroup(
        name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: ['me', 'alice', 'bob']);
    await repo.saveExpense(
      groupId: gid,
      payerPersonId: 'me',
      description: 'Dinner',
      amount: 10000,
      splitType: 'EQUAL',
      category: 'Food',
      dateMillis: 5000,
      shares: {'me': 5000, 'alice': 5000},
    );
    return gid;
  }

  group('updateGroup', () {
    test('changes name/type/icon, trims, stamps updatedAt, keeps createdAt', () async {
      await db.insertGroup(GroupsCompanion.insert(
          id: 'g1', name: 'Old', inviteCode: 'OLD-1', createdAt: _old, updatedAt: _old));

      await repo.updateGroup('g1', name: '  New name ', type: 'Home', iconName: 'home');

      final g = await groupRow('g1');
      expect(g.name, 'New name');
      expect(g.type, 'Home');
      expect(g.iconName, 'home');
      expect(g.createdAt, _old);
      expect(g.updatedAt, greaterThan(_old));
      expect(g.deletedAt, isNull);
    });

    test('rejects an empty name and leaves the row alone', () async {
      await db.insertGroup(GroupsCompanion.insert(
          id: 'g1', name: 'Old', inviteCode: 'OLD-1', createdAt: _old, updatedAt: _old));

      expect(() => repo.updateGroup('g1', name: '  ', type: 'Trip', iconName: 'beach'),
          throwsArgumentError);
      expect((await groupRow('g1')).name, 'Old');
    });

    test('does not touch a soft-deleted group', () async {
      final gid = await repo.createGroup(name: 'Gone', type: 'Trip', iconName: 'beach', memberIds: ['me']);
      await repo.deleteGroup(gid);

      await repo.updateGroup(gid, name: 'Revived', type: 'Trip', iconName: 'beach');

      expect((await groupRow(gid)).name, 'Gone');
    });
  });

  group('settlements', () {
    Future<void> add(String id,
        {String? groupId,
        String from = 'alice',
        String to = 'me',
        int amount = 3000,
        int date = 100}) {
      return db.insertSettlement(SettlementsCompanion.insert(
        id: id,
        groupId: Value(groupId),
        fromPersonId: from,
        toPersonId: to,
        amount: amount,
        dateMillis: date,
        createdAt: _old,
        updatedAt: _old,
      ));
    }

    test('updateSettlement edits fields, stamps updatedAt, keeps parties and group', () async {
      await db.insertGroup(GroupsCompanion.insert(
          id: 'g1', name: 'Goa', inviteCode: 'GOA-1', createdAt: _old, updatedAt: _old));
      await add('s1', groupId: 'g1');

      await repo.updateSettlement('s1',
          amount: 4500, paymentMethod: 'UPI', note: '  thanks ', dateMillis: 777);

      final s = await settlementRow('s1');
      expect(s.amount, 4500);
      expect(s.paymentMethod, 'UPI');
      expect(s.note, 'thanks');
      expect(s.dateMillis, 777);
      expect(s.fromPersonId, 'alice');
      expect(s.toPersonId, 'me');
      expect(s.groupId, 'g1');
      expect(s.createdAt, _old);
      expect(s.updatedAt, greaterThan(_old));
    });

    test('blank note becomes null; non-positive amount is rejected', () async {
      await add('s1');
      await repo.updateSettlement('s1', amount: 100, paymentMethod: 'Cash', note: '  ', dateMillis: 1);
      expect((await settlementRow('s1')).note, isNull);

      expect(() => repo.updateSettlement('s1', amount: 0, paymentMethod: 'Cash', dateMillis: 1),
          throwsArgumentError);
      expect((await settlementRow('s1')).amount, 100);
    });

    test('updateSettlement ignores a soft-deleted payment', () async {
      await add('s1');
      await repo.deleteSettlement('s1');

      await repo.updateSettlement('s1', amount: 999, paymentMethod: 'Cash', dateMillis: 1);

      expect((await settlementRow('s1')).amount, 3000);
    });

    test('history is newest first, hides deleted, names the group', () async {
      await db.insertGroup(GroupsCompanion.insert(
          id: 'g1', name: 'Goa', inviteCode: 'GOA-1', createdAt: _old, updatedAt: _old));
      await add('old', date: 100);
      await add('new', groupId: 'g1', date: 300);
      await add('mid', date: 200);
      await add('dead', date: 400);
      await repo.deleteSettlement('dead');

      final all = await repo.settlementHistoryStream().first;

      expect(all.map((s) => s.id), ['new', 'mid', 'old']);
      expect(all.first.groupName, 'Goa');
      expect(all.last.groupName, isNull);
      expect(all.first.fromPerson.displayName, 'Alice');
      expect(all.first.toPerson.isCurrentUser, isTrue);
    });

    test('history filters by group and by friend', () async {
      await add('a-nogroup', from: 'alice', to: 'me', date: 100);
      await add('a-goa', groupId: 'g1', from: 'me', to: 'alice', date: 200);
      await add('b-goa', groupId: 'g1', from: 'bob', to: 'me', date: 300);
      await add('a-b', from: 'alice', to: 'bob', date: 400); // not with me

      final goa = await repo.settlementHistoryStream(groupId: 'g1').first;
      expect(goa.map((s) => s.id), ['b-goa', 'a-goa']);

      final alice = await repo.settlementHistoryStream(friendId: 'alice').first;
      expect(alice.map((s) => s.id), ['a-goa', 'a-nogroup']);

      final aliceInGoa = await repo.settlementHistoryStream(groupId: 'g1', friendId: 'alice').first;
      expect(aliceInGoa.map((s) => s.id), ['a-goa']);
    });

    test('settlementStream returns one payment, null once deleted or unknown', () async {
      await add('s1', amount: 1234);

      expect((await repo.settlementStream('s1').first)?.amount, 1234);
      expect(await repo.settlementStream('nope').first, isNull);

      await repo.deleteSettlement('s1');
      expect(await repo.settlementStream('s1').first, isNull);
    });
  });

  group('balance-gated deletes', () {
    test('group with an open debt is not settled and is not deleted', () async {
      final gid = await groupWithOpenDebt();

      expect(await repo.isGroupSettled(gid), isFalse);
      expect(await repo.deleteGroupIfSettled(gid), isFalse);
      expect((await groupRow(gid)).deletedAt, isNull);
    });

    test('group is deleted once the debt is paid; unknown group counts as settled', () async {
      final gid = await groupWithOpenDebt();
      await repo.recordSettlement(groupId: gid, fromPersonId: 'alice', toPersonId: 'me', amount: 5000);

      expect(await repo.isGroupSettled(gid), isTrue);
      expect(await repo.deleteGroupIfSettled(gid), isTrue);
      final g = await groupRow(gid);
      expect(g.deletedAt, isNotNull);
      expect(g.updatedAt, greaterThan(_old));
      expect(await repo.isGroupSettled('nope'), isTrue);
    });

    test('member with a balance cannot be removed; a settled member can', () async {
      final gid = await groupWithOpenDebt();

      expect(await repo.removeMemberIfSettled(gid, 'alice'), isFalse);
      // Bob is in the group but owes nothing.
      expect(await repo.removeMemberIfSettled(gid, 'bob'), isTrue);

      final detail = await repo.getGroupDetailStream(gid).first;
      expect(detail!.members.map((m) => m.id), unorderedEquals(['me', 'alice']));
    });

    test('friend with a balance is blocked, settled friend is soft-deleted', () async {
      final gid = await groupWithOpenDebt();

      expect(await repo.isFriendSettled('alice'), isFalse);
      expect(await repo.deleteFriendIfSettled('alice'), isFalse);

      await repo.recordSettlement(groupId: gid, fromPersonId: 'alice', toPersonId: 'me', amount: 5000);
      expect(await repo.isFriendSettled('alice'), isTrue);
      expect(await repo.deleteFriendIfSettled('alice'), isTrue);

      final row = await (db.select(db.people)..where((t) => t.id.equals('alice'))).getSingle();
      expect(row.deletedAt, isNotNull);
      final friends = await repo.friendsWithBalancesStream.first;
      expect(friends.map((f) => f.person.id), isNot(contains('alice')));
    });

    test('the current user and unknown ids can never be deleted as friends', () async {
      expect(await repo.deleteFriendIfSettled('me'), isFalse);
      expect(await repo.deleteFriendIfSettled('nope'), isFalse);
      final me = await (db.select(db.people)..where((t) => t.id.equals('me'))).getSingle();
      expect(me.deletedAt, isNull);
    });
  });
}
