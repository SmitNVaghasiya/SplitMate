import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/providers/group_settings_providers.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/group_settings_screen.dart';
import 'package:splitmate_flutter/ui/theme/theme.dart';

PeopleCompanion _person(String id, String name, {bool me = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(me),
      createdAt: 1,
      updatedAt: 1,
    );

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;
  late String groupId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = SplitmateRepository(db);
    await db.insertPeople([_person('me', 'You', me: true), _person('bob', 'Bob')]);
    groupId = await repo.createGroup(
        name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
  });

  tearDown(() async => db.close());

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360 * 3, 900 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        theme: lightTheme,
        home: GroupSettingsScreen(groupId: groupId),
      ),
    ));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
  }

  // Unmount so drift stream subscriptions close before the test ends.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('settled group: delete enabled, remove icon for Bob', (tester) async {
    await pumpScreen(tester);
    await tester.scrollUntilVisible(find.text('Delete group'), 300,
        scrollable: find.byType(Scrollable).first);
    final delete = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
    expect(delete.onPressed, isNotNull);
    expect(find.byTooltip('Remove Bob'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('open balance: delete blocked, hint with amount, no remove', (tester) async {
    await tester.runAsync(() => repo.saveExpense(
      groupId: groupId,
      payerPersonId: 'me',
      description: 'Hotel',
      amount: 20000,
      splitType: 'EQUAL',
      category: 'Stay',
      dateMillis: DateTime.now().millisecondsSinceEpoch,
      shares: {'me': 0, 'bob': 20000},
    ));
    await pumpScreen(tester);
    await tester.scrollUntilVisible(find.textContaining("Can't delete yet"), 300,
        scrollable: find.byType(Scrollable).first);
    final delete = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
    expect(delete.onPressed, isNull);
    expect(find.textContaining('Settle'), findsWidgets);
    expect(find.byTooltip('Remove Bob'), findsNothing);
    await unmount(tester);
  });

  test('openBalancesByPerson lists only people with debts', () async {
    await repo.saveExpense(
      groupId: groupId,
      payerPersonId: 'me',
      description: 'Hotel',
      amount: 20000,
      splitType: 'EQUAL',
      category: 'Stay',
      dateMillis: DateTime.now().millisecondsSinceEpoch,
      shares: {'me': 0, 'bob': 20000},
    );
    final detail = (await repo.getGroupDetailStream(groupId).first)!;
    expect(openBalancesByPerson(detail), {'me': 20000, 'bob': 20000});
  });
}
