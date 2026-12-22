import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/main.dart';
import 'package:splitmate_flutter/providers/providers.dart';

void main() {
  testWidgets('App launches to the Groups tab with bottom navigation', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const SplitMateApp(),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(NavigationBar), findsOneWidget);
    for (final tab in ['Groups', 'Friends', 'Activity', 'Account']) {
      expect(find.text(tab), findsWidgets);
    }

    // Unmount so drift stream subscriptions close before the test ends.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('Groups tab shows the Add expense FAB, Account tab does not', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const SplitMateApp(),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    // Starts on the Groups tab.
    expect(find.widgetWithText(FloatingActionButton, 'Add expense'), findsOneWidget);

    await tester.tap(find.text('Account'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.widgetWithText(FloatingActionButton, 'Add expense'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
