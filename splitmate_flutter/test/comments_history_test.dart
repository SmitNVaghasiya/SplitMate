// Expense comments and edit history (schema v4), through the repository.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = SplitmateRepository(db);
    await db.insertPeople([
      PeopleCompanion.insert(
          id: 'me', displayName: 'Me', isCurrentUser: const Value(true), createdAt: 1, updatedAt: 1),
      PeopleCompanion.insert(id: 'alice', displayName: 'Alice', createdAt: 1, updatedAt: 1),
      PeopleCompanion.insert(id: 'bob', displayName: 'Bob', createdAt: 1, updatedAt: 1),
    ]);
  });
  tearDown(() async => db.close());

  // Returns the id of the expense just created.
  Future<String> addExpense({String description = 'Dinner', int amount = 9000}) async {
    final before = (await db.select(db.expenses).get()).map((e) => e.id).toSet();
    await repo.saveExpense(
      groupId: null,
      payerPersonId: 'me',
      description: description,
      amount: amount,
      splitType: 'EQUAL',
      category: 'Food',
      dateMillis: 5,
      shares: {'me': amount ~/ 3, 'alice': amount ~/ 3, 'bob': amount ~/ 3},
    );
    return (await db.select(db.expenses).get()).firstWhere((e) => !before.contains(e.id)).id;
  }

  Future<void> edit(
    String id, {
    String payer = 'me',
    int amount = 9000,
    String splitType = 'EQUAL',
    String category = 'Food',
    required Map<String, int> shares,
  }) =>
      repo.saveExpense(
        id: id,
        groupId: null,
        payerPersonId: payer,
        description: 'Dinner',
        amount: amount,
        splitType: splitType,
        category: category,
        dateMillis: 5,
        shares: shares,
      );

  group('comments', () {
    test('addComment stores a trimmed comment by the current user, oldest first', () async {
      final id = await addExpense();
      await repo.addComment(id, '  first  ');
      await repo.addComment(id, 'second');

      final comments = await repo.commentsStream(id).first;
      expect(comments.map((c) => c.body), ['first', 'second']);
      expect(comments.first.authorName, 'Me');
      expect(comments.first.isCurrentUser, isTrue);
      final row = (await db.select(db.expenseComments).get()).first;
      expect(row.personId, 'me');
      expect(row.deletedAt, isNull);
      expect(row.updatedAt, row.createdAt);
    });

    test('a blank comment is rejected', () async {
      final id = await addExpense();
      await expectLater(repo.addComment(id, '   '), throwsArgumentError);
      expect(await db.select(db.expenseComments).get(), isEmpty);
    });

    test('comments only show on their own expense', () async {
      final a = await addExpense(description: 'A');
      final b = await addExpense(description: 'B');
      await repo.addComment(a, 'on a');
      expect((await repo.commentsStream(a).first).map((c) => c.body), ['on a']);
      expect(await repo.commentsStream(b).first, isEmpty);
    });

    test('softDeleteComment hides the comment but keeps the row', () async {
      final id = await addExpense();
      await repo.addComment(id, 'keep');
      await repo.addComment(id, 'remove');
      final remove = (await repo.commentsStream(id).first).last;

      await repo.softDeleteComment(remove.id);

      expect((await repo.commentsStream(id).first).map((c) => c.body), ['keep']);
      final rows = await db.select(db.expenseComments).get();
      expect(rows, hasLength(2));
      final gone = rows.firstWhere((r) => r.id == remove.id);
      expect(gone.deletedAt, isNotNull);
      expect(gone.updatedAt, gone.deletedAt);
    });
  });

  group('history', () {
    test('creating an expense records a created row', () async {
      final id = await addExpense();
      final history = await repo.historyStream(id).first;
      expect(history, hasLength(1));
      expect(history.single.action, 'created');
      expect(history.single.summary, '"Dinner" ₹90, paid by You, split Equal');
      expect(history.single.isCurrentUser, isTrue);
    });

    test('editing records the changed fields only', () async {
      final id = await addExpense();
      await edit(id, amount: 12000, splitType: 'EXACT', shares: {'me': 6000, 'alice': 3000, 'bob': 3000});

      final history = await repo.historyStream(id).first;
      expect(history.map((h) => h.action), ['edited', 'created']);
      expect(history.first.summary, 'Amount ₹90 → ₹120; Split Equal → Exact');
    });

    test('editing the payer and a participant shows names', () async {
      final id = await addExpense();
      await edit(id, payer: 'alice', shares: {'me': 4500, 'alice': 4500});
      final summary = (await repo.historyStream(id).first).first.summary;
      expect(summary, 'Paid by You → Alice; Participants −Bob');
    });

    test('saving with nothing tracked changed still leaves an edited row', () async {
      final id = await addExpense();
      await edit(id, category: 'Travel', shares: {'me': 3000, 'alice': 3000, 'bob': 3000});
      final first = (await repo.historyStream(id).first).first;
      expect(first.action, 'edited');
      expect(first.summary, 'Other details updated');
    });

    test('deleting records a deleted row, and only once', () async {
      final id = await addExpense();
      await repo.deleteExpense(id);
      await repo.deleteExpense(id); // already deleted: no second row

      final history = await repo.historyStream(id).first;
      expect(history.map((h) => h.action), ['deleted', 'created']);
      expect(history.first.summary, '"Dinner" ₹90');
      // The expense itself is still a soft delete.
      expect((await db.select(db.expenses).get()).single.deletedAt, isNotNull);
    });

    test('history rows are timestamped and not deleted', () async {
      final id = await addExpense();
      final row = (await db.select(db.expenseHistory).get()).single;
      expect(row.expenseId, id);
      expect(row.personId, 'me');
      expect(row.createdAt, greaterThan(0));
      expect(row.updatedAt, row.createdAt);
      expect(row.deletedAt, isNull);
    });
  });
}
