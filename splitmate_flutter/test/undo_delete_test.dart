// Undo after deleting an expense.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/ui/widgets/shared_widgets.dart';

void main() {
  testWidgets('the deleted message offers Undo', (tester) async {
    late BuildContext screen;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (context) {
        screen = context;
        return const SizedBox();
      })),
    ));
    var undone = 0;
    await runAction(screen, () async {},
        success: 'Expense deleted', failure: 'Failed', popOnSuccess: false, onUndo: () async => undone++);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undone, 1);
  });

  test('restore brings back the expense, its shares and the balances', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SplitmateRepository(db);
    await db.insertPeople([
      PeopleCompanion.insert(id: 'me', displayName: 'You', isCurrentUser: const Value(true), createdAt: 1, updatedAt: 1),
      PeopleCompanion.insert(id: 'asha', displayName: 'Asha', createdAt: 1, updatedAt: 1),
    ]);
    Future<void> save(String? id, int amount) => repo.saveExpense(
          id: id,
          groupId: null,
          payerPersonId: 'me',
          description: 'Lunch',
          amount: amount,
          splitType: 'EQUAL',
          category: 'Food',
          dateMillis: 0,
          shares: {'me': amount ~/ 2, 'asha': amount ~/ 2},
        );
    await save(null, 10000);
    final id = (await db.select(db.expenses).get()).single.id;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await save(id, 8000); // leaves an older, deleted pair of shares behind
    await Future<void>.delayed(const Duration(milliseconds: 5));
    Future<int> owed() async => (await repo.friendsWithBalancesStream.first).single.netBalance;
    expect(await owed(), 4000);

    await repo.deleteExpense(id);
    expect(await owed(), 0);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await repo.restoreExpense(id);

    expect(await owed(), 4000);
    final live = (await db.select(db.expenseParticipants).get()).where((p) => p.deletedAt == null);
    expect({for (final p in live) p.personId: p.shareAmount}, {'me': 4000, 'asha': 4000});
    expect(live, hasLength(2));
    final history = await db.select(db.expenseHistory).get();
    expect(history.map((h) => h.action), contains('restored'));
  });
}
