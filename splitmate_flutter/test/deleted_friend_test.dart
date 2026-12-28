// A deleted friend leaves the lists, but keeps their name wherever they are part of the past.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;
  late String groupId;
  late String expenseId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = SplitmateRepository(db);
    await db.insertPeople([
      PeopleCompanion.insert(
          id: 'me', displayName: 'You', isCurrentUser: const Value(true), createdAt: 1, updatedAt: 1),
      PeopleCompanion.insert(id: 'asha', displayName: 'Asha', createdAt: 1, updatedAt: 1),
    ]);
    groupId = await repo.createGroup(name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: ['me']);
    // Asha is a guest: in the group's expense without being a member.
    await repo.saveExpense(
      groupId: groupId,
      payerPersonId: 'asha',
      description: 'Lunch',
      amount: 10000,
      splitType: 'EQUAL',
      category: 'Food',
      dateMillis: 1,
      shares: {'me': 5000, 'asha': 5000},
    );
    expenseId = (await db.select(db.expenses).get()).single.id;
    await db.into(db.expenseComments).insert(ExpenseCommentsCompanion.insert(
        id: 'c1', expenseId: expenseId, personId: 'asha', body: 'Paid', createdAt: 1, updatedAt: 1));
    await db.into(db.expenseHistory).insert(ExpenseHistoryCompanion.insert(
        id: 'h1', expenseId: expenseId, personId: 'asha', action: 'EDITED', summary: 'x', createdAt: 1, updatedAt: 1));
    await repo.recordSettlement(groupId: groupId, fromPersonId: 'me', toPersonId: 'asha', amount: 5000);
    expect(await repo.deleteFriendIfSettled('asha'), isTrue);
  });
  tearDown(() async => db.close());

  test('activity and the group page', () async {
    final feed = await repo.activityFeedStream.first;
    expect(feed.whereType<ExpenseActivityItem>().single.expense.payer.displayName, 'Asha');
    expect(feed.whereType<SettlementActivityItem>().single.settlement.toPerson.displayName, 'Asha');
    final d = (await repo.getGroupDetailStream(groupId).first)!;
    expect(d.expenses.single.payer.displayName, 'Asha');
    expect(d.expenses.single.participants.map((p) => p.person.displayName), containsAll(['You', 'Asha']));
    expect(d.settlements.single.toPerson.displayName, 'Asha');
    expect(d.guests, isEmpty); // "Add to group" makes no sense for them
  });

  test('payments, comments and history', () async {
    expect((await repo.settlementHistoryStream().first).single.toPerson.displayName, 'Asha');
    expect((await repo.commentsStream(expenseId).first).single.authorName, 'Asha');
    expect((await repo.historyStream(expenseId).first).map((h) => h.authorName), contains('Asha'));
  });

  test('they stay out of the friends list', () async {
    expect((await repo.friendsWithBalancesStream.first).map((f) => f.person.id), isNot(contains('asha')));
    expect((await repo.allPeopleStream.first).map((p) => p.id), ['me']);
  });
}
