// The friends list works out each group's debts once. This checks it against the
// old way (every friend redoes every group) on the same data, and prints both
// times. The times are only printed: a time limit would fail on a slow machine.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/domain/balance_engine.dart';
import 'package:splitmate_flutter/domain/engine_rows.dart';
import 'package:splitmate_flutter/domain/models.dart';

const _friends = 20, _groups = 8, _expenses = 600;

void main() {
  test('friend balances match the per-friend calculation', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SplitmateRepository(db);
    final ids = ['me', for (var i = 0; i < _friends; i++) 'f$i'];
    await db.insertPeople([
      for (final id in ids)
        PeopleCompanion.insert(
            id: id, displayName: id, isCurrentUser: Value(id == 'me'), createdAt: 1, updatedAt: 1),
    ]);
    final groupIds = [
      for (var g = 0; g < _groups; g++)
        await repo.createGroup(name: 'G$g', type: 'Trip', iconName: 'beach', memberIds: ids),
    ];
    for (var i = 0; i < _expenses; i++) {
      final payer = ids[i % ids.length];
      final other = ids[(i * 7 + 1) % ids.length];
      final amount = 1000 + i;
      await repo.saveExpense(
        groupId: i % 9 == 0 ? null : groupIds[i % _groups],
        payerPersonId: payer,
        description: 'E$i',
        amount: amount,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: i,
        shares: BalanceEngine.calculateEqualSplit(amount, {payer, other, 'me'}.toList()),
      );
    }

    final expenses = [
      for (final e in await db.select(db.expenses).get())
        (e.groupId, EngineExpenseRow(id: e.id, payerPersonId: e.payerPersonId, amount: e.amount)),
    ];
    final parts = [
      for (final p in await db.select(db.expenseParticipants).get())
        EngineParticipantRow(
            expenseId: p.expenseId, personId: p.personId, shareAmount: p.shareAmount, paidAmount: p.paidAmount),
    ];
    final people = {for (final id in ids) id: Person(id: id, displayName: id)};

    Map<String, int> perFriend() {
      final result = <String, int>{};
      for (final friend in ids.skip(1)) {
        var net = 0;
        for (final groupId in [null, ...groupIds]) {
          final exp = [for (final (g, e) in expenses) if (g == groupId) e];
          final expIds = exp.map((e) => e.id).toSet();
          final debts = BalanceEngine.computePairwiseDebts(
            expenses: exp,
            participants: parts.where((p) => expIds.contains(p.expenseId)).toList(),
            settlements: const [],
            peopleMap: people,
          );
          for (final d in debts) {
            if (d.fromPerson.id == friend && d.toPerson.id == 'me') net += d.amount;
            if (d.fromPerson.id == 'me' && d.toPerson.id == friend) net -= d.amount;
          }
        }
        result[friend] = net;
      }
      return result;
    }

    // Once each to warm up, then timed.
    perFriend();
    await repo.friendsWithBalancesStream.first;
    final oldWatch = Stopwatch()..start();
    final expected = perFriend();
    oldWatch.stop();
    final newWatch = Stopwatch()..start();
    final balances = await repo.friendsWithBalancesStream.first;
    newWatch.stop();

    expect({for (final f in balances) f.person.id: f.netBalance}, expected);
    expect(expected.values.any((v) => v != 0), isTrue);
    // ignore: avoid_print
    print('friend balances, $_friends friends / $_groups groups / $_expenses expenses: '
        'per friend ${oldWatch.elapsedMilliseconds} ms (calculation only), '
        'once per group ${newWatch.elapsedMilliseconds} ms (including reading the database)');
  });
}
