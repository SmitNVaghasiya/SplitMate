// The first-steps card: only on new installs, ticks itself from real data, can
// be hidden, goes away when finished, and fits with large text.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/main.dart';
import 'package:splitmate_flutter/providers/getting_started_provider.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/providers/settings_providers.dart';
import 'package:splitmate_flutter/ui/router.dart';

Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    await db.insertPeople([
      PeopleCompanion.insert(id: 'me', displayName: 'You', isCurrentUser: const Value(true), createdAt: 1, updatedAt: 1),
      PeopleCompanion.insert(id: 'bob', displayName: 'Bob', createdAt: 1, updatedAt: 1),
    ]);
  });

  tearDown(() async => db.close());

  Future<void> start(WidgetTester tester) async {
    // What main() does before the first frame.
    await tester.runAsync(() async {
      await decideGettingStarted(prefs, SplitmateRepository(db));
      // drift keeps a finished stream for a moment; reused from the test's zone it never updates.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    appRouter.go(Routes.groups);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const SplitMateApp(),
    ));
    await _pumps(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    appRouter.go(Routes.groups);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('steps tick themselves and the card goes away for good', (tester) async {
    final repo = SplitmateRepository(db);
    await start(tester);
    expect(find.text('0 of 3'), findsOneWidget);
    expect(find.text('No groups yet'), findsNothing, reason: 'the card is the empty state');
    expect(find.text('You are all settled up'), findsNothing);

    final groupId = await repo.createGroup(name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
    await _pumps(tester);
    expect(find.text('1 of 3'), findsOneWidget);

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
    await _pumps(tester);
    expect(find.text('2 of 3'), findsOneWidget);

    await tester.tap(find.text('Show friends the invite QR'));
    await _pumps(tester);
    appRouter.go(Routes.groups);
    await _pumps(tester);
    expect(find.text('Start splitting'), findsNothing);
    expect(prefs.getBool('getting_started_hidden'), isTrue);
    await stop(tester);
  });

  testWidgets('a phone that already has a group never sees it', (tester) async {
    final repo = SplitmateRepository(db);
    final groupId = await repo.createGroup(name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
    await start(tester);
    expect(find.text('Start splitting'), findsNothing);
    expect(prefs.getBool('getting_started_new_install'), isFalse);

    // Decided once: emptying the app later does not make it a new install.
    await repo.deleteGroup(groupId);
    await tester.runAsync(() => decideGettingStarted(prefs, repo));
    await _pumps(tester);
    expect(find.text('Start splitting'), findsNothing);
    await stop(tester);
  });

  testWidgets('a step opens the screen that does it', (tester) async {
    await start(tester);
    await tester.tap(find.text('Make a group with a friend'));
    await _pumps(tester);
    expect(find.text('Create a Group'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('Hide removes it and is remembered', (tester) async {
    await start(tester);
    await tester.tap(find.text('Hide'));
    await _pumps(tester);
    expect(find.text('Start splitting'), findsNothing);
    expect(find.text('No groups yet'), findsOneWidget);
    expect(prefs.getBool('getting_started_hidden'), isTrue);
    await stop(tester);
  });

  testWidgets('fits a small phone with very large text', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester);
    expect(find.text('Start splitting'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await stop(tester);
  });
}
