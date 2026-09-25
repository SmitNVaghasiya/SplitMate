// Repository tests for Phase B: nonGroupSummaryStream and nonGroupBalancesStream.
// Uses drift's in-memory NativeDatabase.memory(), same pattern as repository_stream_test.dart.

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:drift/drift.dart' show Value;

AppDatabase _makeInMemoryDb() => AppDatabase(NativeDatabase.memory());

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) =>
    PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;

  setUp(() {
    db = _makeInMemoryDb();
    repo = SplitmateRepository(db);
  });

  tearDown(() async => db.close());

  group('nonGroupSummaryStream / nonGroupBalancesStream', () {
    test('non-group expense plus partial settlement nets correctly', () async {
      await db.insertPeople([
        _person('me', 'You', isCurrent: true),
        _person('alice', 'Alice'),
      ]);

      // Alice owes me 100 from a non-group expense.
      await repo.saveExpense(
        groupId: null,
        payerPersonId: 'me',
        description: 'Dinner',
        amount: 100.0,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: DateTime.now().millisecondsSinceEpoch,
        shares: {'me': 0.0, 'alice': 100.0},
      );

      // Alice pays back 40, leaving 60 owed.
      await repo.recordSettlement(
        groupId: null,
        fromPersonId: 'alice',
        toPersonId: 'me',
        amount: 40.0,
      );

      await Future.delayed(const Duration(milliseconds: 100));

      final summary = await repo.nonGroupSummaryStream.first;
      expect(summary.userNetBalance, closeTo(60.0, 0.01));
      expect(summary.userDebts.length, 1);
      expect(summary.userDebts.first.amount, closeTo(60.0, 0.01));
      expect(summary.userDebts.first.fromPerson.id, 'alice');
      expect(summary.userDebts.first.toPerson.id, 'me');
      expect(summary.lastActivityMillis, isNotNull);

      final balances = await repo.nonGroupBalancesStream.first;
      expect(balances.length, 1);
      expect(balances.first.person.id, 'alice');
      expect(balances.first.netBalance, closeTo(60.0, 0.01));
      expect(balances.first.statusText, contains('Owes you'));
    });

    test('group expenses are excluded from non-group streams', () async {
      await db.insertPeople([
        _person('me', 'You', isCurrent: true),
        _person('bob', 'Bob'),
      ]);
      final groupId = await repo.createGroup(
        name: 'Trip',
        type: 'Trip',
        iconName: 'beach',
        memberIds: ['me', 'bob'],
      );

      await repo.saveExpense(
        groupId: groupId,
        payerPersonId: 'me',
        description: 'Hotel',
        amount: 200.0,
        splitType: 'EQUAL',
        category: 'Stay',
        dateMillis: DateTime.now().millisecondsSinceEpoch,
        shares: {'me': 0.0, 'bob': 200.0},
      );

      await Future.delayed(const Duration(milliseconds: 100));

      final summary = await repo.nonGroupSummaryStream.first;
      expect(summary.userNetBalance, 0.0);
      expect(summary.userDebts, isEmpty);
      expect(summary.lastActivityMillis, isNull);

      final balances = await repo.nonGroupBalancesStream.first;
      expect(balances, isEmpty);
    });

    test('a fully settled person still appears with ~0 balance', () async {
      await db.insertPeople([
        _person('me', 'You', isCurrent: true),
        _person('carol', 'Carol'),
      ]);

      await repo.saveExpense(
        groupId: null,
        payerPersonId: 'me',
        description: 'Snacks',
        amount: 50.0,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: DateTime.now().millisecondsSinceEpoch,
        shares: {'me': 0.0, 'carol': 50.0},
      );

      await repo.recordSettlement(
        groupId: null,
        fromPersonId: 'carol',
        toPersonId: 'me',
        amount: 50.0,
      );

      await Future.delayed(const Duration(milliseconds: 100));

      final summary = await repo.nonGroupSummaryStream.first;
      expect(summary.userNetBalance, closeTo(0.0, 0.01));
      expect(summary.userDebts, isEmpty);

      final balances = await repo.nonGroupBalancesStream.first;
      expect(balances.length, 1);
      expect(balances.first.person.id, 'carol');
      expect(balances.first.netBalance, closeTo(0.0, 0.01));
      expect(balances.first.statusText, 'Settled up');
    });
  });
}
