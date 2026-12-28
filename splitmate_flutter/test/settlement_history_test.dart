// Settlement history list + edit/delete payment, in-memory database.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/edit_settlement_screen.dart';
import 'package:splitmate_flutter/ui/screens/settlement_history_screen.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: 1000,
      updatedAt: 1000,
    );

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = SplitmateRepository(db);
    await db.insertPeople([_person('me', 'You', isCurrent: true), _person('rohan', 'Rohan')]);
    await repo.recordSettlement(fromPersonId: 'rohan', toPersonId: 'me', amount: 50000, paymentMethod: 'UPI');
  });

  tearDown(() async => db.close());

  Widget wrap(Widget home) {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('root'))),
      GoRoute(path: '/x', builder: (_, _) => home),
    ]);
    router.push('/x');
    return ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  Future<List<Settlement>> hist(WidgetTester t) async =>
      (await t.runAsync(() => repo.settlementHistoryStream().first))!;

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('history lists the payment', (t) async {
    await t.pumpWidget(wrap(const SettlementHistoryScreen()));
    await settle(t);
    expect(find.text('Rohan paid you'), findsOneWidget);
    expect(find.text('₹500.00'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
  });

  testWidgets('edit saves a new amount; zero is rejected', (t) async {
    final id = (await hist(t)).single.id;
    await t.pumpWidget(wrap(EditSettlementScreen(settlementId: id)));
    await settle(t);

    await t.enterText(find.byType(TextField).first, '0');
    await t.tap(find.byKey(const Key('saveSettlementButton')));
    await t.pump();
    expect(find.text('Enter an amount greater than 0'), findsOneWidget);

    await t.enterText(find.byType(TextField).first, '120.5');
    await t.tap(find.byKey(const Key('saveSettlementButton')));
    await settle(t);
    expect((await hist(t)).single.amount, 12050);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
  });

  testWidgets('delete asks to confirm then removes the payment', (t) async {
    final id = (await hist(t)).single.id;
    await t.pumpWidget(wrap(EditSettlementScreen(settlementId: id)));
    await settle(t);

    await t.ensureVisible(find.byKey(const Key('deleteSettlementButton')));
    await t.tap(find.byKey(const Key('deleteSettlementButton')));
    await settle(t);
    expect(find.text('Delete this payment?'), findsOneWidget);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(await hist(t), isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
  });
}
