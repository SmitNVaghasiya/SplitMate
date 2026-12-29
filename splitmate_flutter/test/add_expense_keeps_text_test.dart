// Typed text on Add expense: back asks first, and it survives rotation and a
// short screen with the keyboard open.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/add_expense_screen.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: 1,
      updatedAt: 1,
    );

const _description = Key('descriptionField');
const _amount = Key('amountField');

Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  late AppDatabase db;
  late String groupId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob')]);
    groupId = await SplitmateRepository(db)
        .createGroup(name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
  });

  tearDown(() async => db.close());

  /// Home with Add expense pushed on top, so there is somewhere to go back to.
  Future<void> open(WidgetTester tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('Home'))),
      GoRoute(path: '/add', builder: (_, _) => AddExpenseScreen(preselectedGroupId: groupId)),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp.router(routerConfig: router),
    ));
    router.push('/add');
    await _pumps(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('back with nothing typed leaves at once', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Back'));
    await _pumps(tester);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Discard this expense?'), findsNothing);
    await stop(tester);
  });

  testWidgets('back after typing asks, from the arrow and from the system', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(_description), 'Beach lunch');
    await tester.pump();

    await tester.tap(find.byTooltip('Back'));
    await _pumps(tester);
    expect(find.text('Discard this expense?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await _pumps(tester);
    expect(find.text('Beach lunch'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await _pumps(tester);
    expect(find.text('Discard this expense?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await _pumps(tester);
    expect(find.text('Home'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('saving leaves without asking', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(_description), 'Beach lunch');
    await tester.enterText(find.byKey(_amount), '1800');
    await tester.pump();
    await tester.tap(find.byKey(const Key('saveExpenseButton')));
    await _pumps(tester);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Discard this expense?'), findsNothing);
    await stop(tester);
  });

  testWidgets('a note stays when its sheet is closed with back', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Add note'));
    await _pumps(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Add a note or receipt details'), 'Paid in cash');
    await tester.binding.handlePopRoute();
    await _pumps(tester);
    await tester.tap(find.byTooltip('Add note'));
    await _pumps(tester);
    expect(find.text('Paid in cash'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _pumps(tester);
    await stop(tester);
  });

  testWidgets('typed text survives rotation and the keyboard on a small phone', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    await tester.enterText(find.byKey(_description), 'Beach lunch');
    await tester.enterText(find.byKey(_amount), '1800');
    await tester.pump();

    Future<void> screen(Size size, double keyboard) async {
      tester.view.physicalSize = size;
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await _pumps(tester);
      expect(tester.takeException(), isNull, reason: 'overflow at $size, keyboard $keyboard');
    }

    await screen(const Size(360, 640), 300); // portrait, keyboard open
    await screen(const Size(640, 360), 0); // turned
    await screen(const Size(640, 360), 200); // turned, keyboard open
    await screen(const Size(360, 640), 0); // and back

    String typed(Key key) => tester
        .widget<EditableText>(find.descendant(of: find.byKey(key), matching: find.byType(EditableText)))
        .controller
        .text;
    expect(typed(_description), 'Beach lunch');
    expect(typed(_amount), '1800');
    await stop(tester);
  });

  testWidgets('the field you type in stays in sight on a turned phone with the keyboard open', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(873, 393);
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    await open(tester);
    await tester.enterText(find.byKey(_description), 'Beach lunch');
    tester.view.viewInsets = const FakeViewPadding(bottom: 249);
    await _pumps(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(_description).hitTestable(), findsOneWidget);

    tester.view.viewInsets = FakeViewPadding.zero;
    await _pumps(tester);
    expect(find.text('Goa').hitTestable(), findsWidgets, reason: 'the "With you" line is back');
    expect(find.text('Beach lunch'), findsOneWidget);
    await stop(tester);
  });
}
