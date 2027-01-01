// "Add to SpendWise" on the real screens, with the Android side of the channel faked.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/main.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/providers/settings_providers.dart';
import 'package:splitmate_flutter/ui/router.dart';
import 'package:splitmate_flutter/ui/widgets/spendwise.dart';

import 'mock_prefs.dart';

const _row = 'Add to SpendWise';

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;
  late List<Uri> sent;
  var installed = true;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = SplitmateRepository(db);
    sent = [];
    installed = true;
  });
  tearDown(() async => db.close());

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Me, Asha and Bob; [seed] writes what the test needs.
  Future<void> start(WidgetTester t, [Future<void> Function()? seed]) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(spendwiseChannel, (call) async {
      sent.add(Uri.parse(call.arguments as String));
      return installed;
    });
    addTearDown(() =>
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(spendwiseChannel, null));
    final prefs = await mockPrefs();
    await t.runAsync(() async {
      await db.insertPeople([
        for (final (id, name) in [('me', 'You'), ('a', 'Asha'), ('b', 'Bob')])
          PeopleCompanion.insert(
              id: id,
              displayName: name,
              isCurrentUser: Value(id == 'me'),
              createdAt: 1,
              updatedAt: 1),
      ]);
      await seed?.call();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    appRouter.go(Routes.groups);
    await t.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const SplitMateApp(),
    ));
    await settle(t);
  }

  Future<void> open(WidgetTester t, String route) async {
    appRouter.push(route);
    await settle(t);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(f);
    await settle(t);
  }

  Future<void> stop(WidgetTester t) async {
    appRouter.go(Routes.groups);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
  }

  Future<String> lunch(Map<String, int> shares, String payer) => repo.saveExpense(
        groupId: null,
        payerPersonId: payer,
        description: 'Lunch',
        amount: 90000,
        splitType: 'EXACT',
        category: 'Food',
        dateMillis: DateTime(2026, 12, 28).millisecondsSinceEpoch,
        shares: shares,
      );

  String? q(String key) => sent.single.queryParameters[key];

  testWidgets('an expense page sends what I paid and my part', (t) async {
    late String id;
    await start(t, () async => id = await lunch({'me': 30000, 'a': 60000}, 'me'));
    await open(t, Routes.expenseDetail(id));
    await tap(t, find.text(_row));
    expect([q('ref'), q('paid'), q('share')], [id, '90000', '30000']);
    expect(int.parse(q('rev')!), greaterThan(0));
    expect(find.textContaining('not installed'), findsNothing);
    await stop(t);
  });

  testWidgets('says so when SpendWise is not installed', (t) async {
    late String id;
    installed = false;
    await start(t, () async => id = await lunch({'me': 90000}, 'me'));
    await open(t, Routes.expenseDetail(id));
    await tap(t, find.text(_row));
    expect(find.text('SpendWise 2 is not installed on this phone'), findsOneWidget);
    await stop(t);
  });

  testWidgets('no row on an expense I am not part of', (t) async {
    late String id;
    await start(t, () async => id = await lunch({'b': 90000}, 'a'));
    await open(t, Routes.expenseDetail(id));
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text(_row), findsNothing);
    await stop(t);
  });

  testWidgets('no row on iOS', (t) async {
    late String id;
    await start(t, () async => id = await lunch({'me': 90000}, 'me'));
    await open(t, Routes.expenseDetail(id));
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text(_row), findsNothing);
    await stop(t);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a payment page sends the payment', (t) async {
    late String id;
    await start(
        t,
        () async => id =
            await repo.recordSettlement(fromPersonId: 'a', toPersonId: 'me', amount: 45000));
    await open(t, Routes.editSettlement(id));
    await tap(t, find.text(_row));
    expect([q('kind'), q('ref'), q('dir'), q('amount'), q('person')],
        ['payment', id, 'in', '45000', 'Asha']);
    await stop(t);
  });

  testWidgets('no row on a payment between two others', (t) async {
    late String id;
    await start(
        t,
        () async =>
            id = await repo.recordSettlement(fromPersonId: 'a', toPersonId: 'b', amount: 45000));
    await open(t, Routes.editSettlement(id));
    expect(find.text('Asha paid Bob'), findsOneWidget);
    expect(find.text(_row), findsNothing);
    await stop(t);
  });

  testWidgets('saving a new expense offers to send it', (t) async {
    await start(t);
    await open(t, Routes.addExpense(friendId: 'a'));
    await t.enterText(find.byKey(const Key('descriptionField')), 'Chai & toast');
    await t.enterText(find.byKey(const Key('amountField')), '40.50');
    await settle(t);
    await tap(t, find.byKey(const Key('saveExpenseButton')));
    expect(find.text('Expense saved successfully'), findsOneWidget);
    await tap(t, find.widgetWithText(SnackBarAction, _row));
    expect([q('title'), q('total'), q('paid'), q('share')], ['Chai & toast', '4050', '4050', '2025']);
    await stop(t);
  });

  testWidgets('recording a payment offers to send it', (t) async {
    await start(t, () async => lunch({'me': 45000, 'a': 45000}, 'me'));
    await open(t, Routes.settleUp(friendId: 'a', defaultAmount: 45000, isFriendOwesUser: true));
    await tap(t, find.widgetWithText(FilledButton, 'Record payment'));
    await tap(t, find.widgetWithText(SnackBarAction, _row));
    expect([q('dir'), q('amount'), q('person')], ['in', '45000', 'Asha']);
    await stop(t);
  });

  testWidgets('Add Money offers to send it too', (t) async {
    await start(t, () async => lunch({'me': 45000, 'a': 45000}, 'me'));
    await open(t, Routes.addMoney('a'));
    await t.enterText(find.byType(TextField).first, '450');
    await settle(t);
    await tap(t, find.byType(FilledButton));
    await tap(t, find.widgetWithText(SnackBarAction, _row));
    expect([q('dir'), q('amount'), q('person')], ['in', '45000', 'Asha']);
    await stop(t);
  });

  testWidgets('a payment split over two groups has no button: each part has its own page',
      (t) async {
    await start(t, () async {
      await lunch({'me': 45000, 'a': 45000}, 'me');
      final goa = await repo.createGroup(
          name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: ['me', 'a']);
      await repo.saveExpense(
        groupId: goa,
        payerPersonId: 'me',
        description: 'Cab',
        amount: 20000,
        splitType: 'EXACT',
        category: 'Travel',
        dateMillis: DateTime(2026, 12, 28).millisecondsSinceEpoch,
        shares: {'me': 10000, 'a': 10000},
      );
    });
    await open(t, Routes.settleUp(friendId: 'a', defaultAmount: 55000, isFriendOwesUser: true));
    await tap(t, find.widgetWithText(FilledButton, 'Record payment'));
    expect(find.text('Payment recorded'), findsOneWidget);
    expect(find.text(_row), findsNothing);
    await stop(t);
  });
}
