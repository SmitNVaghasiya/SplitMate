// The balances section of the group page: the user's own debts, the
// "Simplified" chip, and settling up from a row.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/group_detail_screen.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: 1,
      updatedAt: 1,
    );

Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() async => db.close());

  testWidgets('lists who owes the user, marks simplified debts, and a row settles up', (tester) async {
    await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob'), _person('cat', 'Cat')]);
    final repo = SplitmateRepository(db);
    final groupId = await repo.createGroup(name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob', 'cat']);
    await repo.saveExpense(
      groupId: groupId,
      payerPersonId: 'me',
      description: 'Villa',
      amount: 30000,
      splitType: 'EQUAL',
      category: 'Stay',
      dateMillis: 0,
      shares: {'me': 10000, 'bob': 10000, 'cat': 10000},
    );
    await repo.toggleGroupDebtSimplification(groupId, true);

    Uri? opened;
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => GroupDetailScreen(groupId: groupId)),
      GoRoute(
        path: '/settle-up/:friendId',
        builder: (_, state) {
          opened = state.uri;
          return const Scaffold();
        },
      ),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await _pumps(tester);

    expect(find.text('Who owes you'), findsOneWidget);
    expect(find.text('Simplified'), findsOneWidget);
    expect(find.text('All balances'), findsOneWidget);
    expect(find.byType(Switch), findsNothing, reason: 'the switch lives in group settings');

    await tester.tap(find.text('₹100.00').first);
    await _pumps(tester);
    expect(opened?.path, '/settle-up/bob');
    expect(opened?.queryParameters, containsPair('owes', '1'));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
