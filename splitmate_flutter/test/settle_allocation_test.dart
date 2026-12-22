// Remarks 26/09/2026 #2: settling up from the friend page must reduce the
// balance where it lives (group / non-group), not create a reverse
// non-group "you owe" debt.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/domain/balance_engine.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );

GroupDebtBreakdown _b(String id, int amount, bool owedToUser) =>
    GroupDebtBreakdown(groupId: id, groupName: id, amount: amount, isOwedToUser: owedToUser);

void main() {
  group('allocateSettlement', () {
    test('full amount settles every bucket in its own direction', () {
      final result = BalanceEngine.allocateSettlement(
        breakdowns: [_b('g1', 10000, true), _b('g2', 3000, false)],
        amount: 7000,
        friendOwesUser: true,
      );
      expect(result.length, 2);
      expect(result[0].groupId, 'g1');
      expect(result[0].friendPays, isTrue);
      expect(result[0].amount, 10000);
      expect(result[1].groupId, 'g2');
      expect(result[1].friendPays, isFalse);
      expect(result[1].amount, 3000);
    });

    test('partial fills net-direction buckets largest first, non_group maps to null', () {
      final result = BalanceEngine.allocateSettlement(
        breakdowns: [_b('non_group', 2000, true), _b('g1', 5000, true)],
        amount: 6000,
        friendOwesUser: true,
      );
      expect(result.map((a) => (a.groupId, a.amount)).toList(), [('g1', 5000), (null, 1000)]);
    });

    test('overpay leftover goes to non-group', () {
      final result = BalanceEngine.allocateSettlement(
        breakdowns: [_b('g1', 5000, false)],
        amount: 8000,
        friendOwesUser: false,
      );
      expect(result.map((a) => (a.groupId, a.friendPays, a.amount)).toList(),
          [('g1', false, 5000), (null, false, 3000)]);
    });
  });

  test('settle from friend page clears a group-only debt without a non-group reverse debt', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = SplitmateRepository(db);
    addTearDown(db.close);

    await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bhavik', 'Bhavik')]);
    final groupId = await repo.createGroup(name: 'Bro', type: 'OTHER', iconName: 'group', memberIds: ['me', 'bhavik']);
    await repo.saveExpense(
      groupId: groupId,
      payerPersonId: 'me',
      description: 'Dinner',
      amount: 15800,
      splitType: 'EQUAL',
      category: 'Food',
      dateMillis: DateTime.now().millisecondsSinceEpoch,
      shares: {'me': 7900, 'bhavik': 7900},
    );

    final before = (await repo.friendsWithBalancesStream.first).firstWhere((f) => f.person.id == 'bhavik');
    expect(before.netBalance, equals(7900));

    await repo.settleUpWithFriend(
      friendId: 'bhavik',
      currentUserId: 'me',
      breakdowns: before.groupBreakdowns,
      amount: 7900,
      friendOwesUser: true,
    );

    final after = (await repo.friendsWithBalancesStream.first).firstWhere((f) => f.person.id == 'bhavik');
    expect(after.netBalance, equals(0));
    expect(after.groupBreakdowns, isEmpty);
    expect((await repo.nonGroupSummaryStream.first).userNetBalance, equals(0));
  });
}
