// Widget tests for the rewritten Add Expense screen (Agent 2 / Phases D-F,
// see Plans/26/09/2026/groups-redesign-and-add-expense-plan.md).
//
// Each test pumps AddExpenseScreen inside a tiny go_router (context.pop()
// needs a GoRouter ancestor) with an in-memory drift database, matching the
// setup used by test/widget_test.dart for the full app.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/add_expense_screen.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );

Widget _wrap(AppDatabase db, {String? preselectedGroupId}) {
  final router = GoRouter(
    initialLocation: '/add-expense',
    routes: [
      GoRoute(
        path: '/add-expense',
        builder: (_, _) => AddExpenseScreen(preselectedGroupId: preselectedGroupId),
      ),
    ],
  );
  return ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async => db.close());

  testWidgets('Save is blocked with the "Choose who..." message when no one else is picked', (tester) async {
    await db.insertPeople([_person('me', 'You', isCurrent: true)]);

    await tester.pumpWidget(_wrap(db));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(find.byKey(const Key('descriptionField')), 'Coffee');
    await tester.enterText(find.byKey(const Key('amountField')), '100');
    await tester.pump();

    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await tester.pump();

    expect(find.text("Choose who you're splitting with"), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('Preselecting a group shows the group name chip, not member chips', (tester) async {
    await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob')]);
    final repo = SplitmateRepository(db);
    final groupId = await repo.createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);

    await tester.pumpWidget(_wrap(db, preselectedGroupId: groupId));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('Trip'), findsWidgets);
    expect(find.text('Bob'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('The split button label changes after picking "By shares"', (tester) async {
    await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob')]);
    final repo = SplitmateRepository(db);
    final groupId = await repo.createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);

    await tester.pumpWidget(_wrap(db, preselectedGroupId: groupId));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));

    await tester.enterText(find.byKey(const Key('amountField')), '100');
    await tester.pump();

    expect(find.widgetWithText(FilledButton, 'equally'), findsOneWidget);

    await tester.tap(find.byKey(const Key('splitButton')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('By shares'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('sharesField_me')), '1');
    await tester.enterText(find.byKey(const Key('sharesField_bob')), '1');
    await tester.pump();

    await tester.tap(find.byKey(const Key('adjustSplitConfirm')));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'by shares'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
