import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/providers/group_settings_providers.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/format.dart';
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
    final delete = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Delete group'));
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
    final delete = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Delete group'));
    expect(delete.onPressed, isNull);
    expect(find.textContaining('Settle'), findsWidgets);
    expect(find.byTooltip('Remove Bob'), findsNothing);
    await unmount(tester);
  });

  test('openDebtsOf lists what keeps a person in the group', () async {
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
    expect(openDebtsOf(detail, 'bob').map(debtText), ['${detail.members.firstWhere((m) => m.id == 'bob').displayName} owes you ₹200.00']);
    expect(openDebtsOf(detail, 'cat'), isEmpty);
  });

  testWidgets('leaving with an open balance asks to settle up first', (tester) async {
    await tester.runAsync(() => repo.saveExpense(
          groupId: groupId, payerPersonId: 'bob', description: 'Hotel', amount: 20000, splitType: 'EQUAL',
          category: 'Stay', dateMillis: 0, shares: {'me': 20000, 'bob': 0}));
    await pumpScreen(tester);
    await tester.scrollUntilVisible(find.text('Members'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('You owe Bob ₹200.00'), findsNWidgets(2), reason: 'on my row and on his');
    expect(find.text('Settle up'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Leave group'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Leave group'));
    await tester.pump();
    await tester.tap(find.text('Leave group'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Settle up before you leave Trip'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await unmount(tester);
  });
}
