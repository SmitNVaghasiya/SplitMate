// Verifies that SplitmateRepository streams actually re-emit on data changes.
// Uses drift's in-memory NativeDatabase.memory() so no device is needed.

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
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;

  setUp(() {
    db = _makeInMemoryDb();
    repo = SplitmateRepository(db);
  });

  tearDown(() async => db.close());

  group('Repository reactive streams', () {
    test('overallSummaryStream re-emits when an expense is added', () async {
      // Seed current user + friend
      await db.insertPeople([_person('me', 'You', isCurrent: true), _person('alice', 'Alice')]);

      final emissions = <int>[];
      final sub = repo.overallSummaryStream.listen((s) => emissions.add(s.owedToUser));

      // Let first emission settle
      await Future.delayed(const Duration(milliseconds: 50));

      // Add an expense: me pays 100, alice owes 100 → owedToUser should jump to 100
      await repo.saveExpense(
        groupId: null,
        payerPersonId: 'me',
        description: 'Test',
        amount: 10000,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: DateTime.now().millisecondsSinceEpoch,
        shares: {'me': 0, 'alice': 10000},
      );

      await Future.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emissions.length, greaterThanOrEqualTo(2),
          reason: 'Stream must emit at least twice (initial + after expense)');
      expect(emissions.last, equals(10000),
          reason: 'owedToUser must equal 100 after alice owes me 100');
    });

    test('groupsWithBalancesStream re-emits when group is created', () async {
      await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob')]);

      final emissions = <int>[];
      final sub = repo.groupsWithBalancesStream.listen((groups) => emissions.add(groups.length));

      await Future.delayed(const Duration(milliseconds: 50));
      expect(emissions.first, equals(0), reason: 'Initially 0 groups');

      await repo.createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);

      await Future.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emissions.length, greaterThanOrEqualTo(2),
          reason: 'Stream must emit again after group created');
      expect(emissions.last, equals(1), reason: 'One group after creation');
    });

    test('activityFeedStream re-emits when settlement is recorded', () async {
      await db.insertPeople([_person('me', 'You', isCurrent: true), _person('carol', 'Carol')]);

      final emissions = <int>[];
      final sub = repo.activityFeedStream.listen((items) => emissions.add(items.length));

      await Future.delayed(const Duration(milliseconds: 50));
      expect(emissions.first, equals(0));

      await repo.recordSettlement(
        fromPersonId: 'carol',
        toPersonId: 'me',
        amount: 5000,
        paymentMethod: 'UPI',
      );

      await Future.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(emissions.length, greaterThanOrEqualTo(2),
          reason: 'Stream must emit again after settlement');
      expect(emissions.last, equals(1), reason: 'One activity item after settlement');
    });

    test('friendsWithBalancesStream re-emits when expense deleted', () async {
      await db.insertPeople([_person('me', 'You', isCurrent: true), _person('dave', 'Dave')]);

      // Start: dave owes me 60
      await repo.saveExpense(
        groupId: null,
        payerPersonId: 'me',
        description: 'Lunch',
        amount: 6000,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: DateTime.now().millisecondsSinceEpoch,
        shares: {'me': 0, 'dave': 6000},
      );

      await Future.delayed(const Duration(milliseconds: 50));

      final netBalances = <int>[];
      // Get expense id to delete
      final allExpenses = await db.watchAllExpenses().first;
      expect(allExpenses.length, equals(1));

      final sub = repo.friendsWithBalancesStream
          .listen((friends) => netBalances.add(friends.isNotEmpty ? friends.first.netBalance : 0));

      await Future.delayed(const Duration(milliseconds: 50));
      expect(netBalances.first, equals(6000), reason: 'Dave owes me 60 before delete');

      await repo.deleteExpense(allExpenses.first.id);

      await Future.delayed(const Duration(milliseconds: 100));
      await sub.cancel();

      expect(netBalances.length, greaterThanOrEqualTo(2),
          reason: 'Stream must re-emit after expense deleted');
      expect(netBalances.last, equals(0), reason: 'Balance clears to 0 after delete');
    });
  });
}
