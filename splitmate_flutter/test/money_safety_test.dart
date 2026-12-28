// A tap must never record money twice, and money received must pay off the
// balance where it lives.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/add_money_screen.dart';
import 'package:splitmate_flutter/ui/screens/create_group_screen.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: 1,
      updatedAt: 1,
    );

Widget _wrap(AppDatabase db, Widget screen) {
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => screen)]);
  return ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: MaterialApp.router(routerConfig: router),
  );
}

Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob')]);
  });

  tearDown(() async => db.close());

  Future<String> groupWhereBobOwes50() async {
    final repo = SplitmateRepository(db);
    final groupId = await repo.createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
    await repo.saveExpense(
      groupId: groupId,
      payerPersonId: 'me',
      description: 'Lunch',
      amount: 10000,
      splitType: 'EQUAL',
      category: 'Food',
      dateMillis: 0,
      shares: {'me': 5000, 'bob': 5000},
    );
    return groupId;
  }

  testWidgets('money received pays off the group balance it comes from', (tester) async {
    final groupId = await groupWhereBobOwes50();
    await tester.pumpWidget(_wrap(db, const AddMoneyScreen(friendId: 'bob')));
    await _pumps(tester);

    await tester.enterText(find.byType(TextField).first, '70');
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await _pumps(tester);

    final rows = await db.select(db.settlements).get();
    expect({for (final s in rows) s.groupId: (s.fromPersonId, s.amount)},
        {groupId: ('bob', 5000), null: ('bob', 2000)});
    await _unmount(tester);
  });

  testWidgets('tapping "Record received" twice records one payment', (tester) async {
    await tester.pumpWidget(_wrap(db, const AddMoneyScreen(friendId: 'bob')));
    await _pumps(tester);

    await tester.enterText(find.byType(TextField).first, '70');
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await _pumps(tester);

    expect(await db.select(db.settlements).get(), hasLength(1));
    await _unmount(tester);
  });

  testWidgets('tapping "Create Group" twice makes one group', (tester) async {
    await tester.pumpWidget(_wrap(db, const CreateGroupScreen()));
    await _pumps(tester);

    await tester.enterText(find.byType(TextField).first, 'Goa');
    await tester.pump();
    final button = find.widgetWithText(FilledButton, 'Create Group');
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.tap(button);
    await _pumps(tester);

    expect(await db.select(db.groups).get(), hasLength(1));
    await _unmount(tester);
  });
}
