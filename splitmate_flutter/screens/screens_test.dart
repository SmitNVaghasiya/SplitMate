// Pictures of the main screens for a person to look at, not a pass/fail check, so it lives
// outside test/ and plain `flutter test` never runs it:
//   flutter test screens/screens_test.dart
// writes screens/out/<screen>_<theme>.png at 1080x2400. The "Screens" workflow runs it and
// pushes the PNGs to the ui-screens branch. All data is invented.

import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/domain/clock.dart';
import 'package:splitmate_flutter/main.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/providers/settings_providers.dart';
import 'package:splitmate_flutter/ui/router.dart';

typedef _Settle = Future<void> Function();

class _Shot {
  const _Shot(this.open, {this.sample = true, this.scale = 1.0});
  final Future<void> Function(WidgetTester t, String expenseId, _Settle settle) open;
  final bool sample;
  final double scale;
}

_Shot _route(String route, {bool sample = true, double scale = 1.0}) =>
    _Shot((t, e, s) async => appRouter.go(route), sample: sample, scale: scale);

Future<void> _newExpense(WidgetTester t, _Settle settle) async {
  appRouter.go(Routes.addExpense(groupId: 'group_trip'));
  await settle();
  await t.enterText(find.byKey(const Key('descriptionField')), 'Beach shack lunch');
  await t.enterText(find.byKey(const Key('amountField')), '1800');
  await t.pump(const Duration(milliseconds: 200));
  FocusManager.instance.primaryFocus?.unfocus();
}

final _shots = <String, _Shot>{
  'groups_first_open': _route(Routes.groups, sample: false),
  'groups_first_open_large_text': _route(Routes.groups, sample: false, scale: 1.5),
  'groups': _route(Routes.groups),
  'groups_large_text': _route(Routes.groups, scale: 1.5),
  'friends': _route(Routes.friends),
  'activity': _route(Routes.activity),
  'account': _route(Routes.account),
  'group_detail': _route(Routes.groupDetail('group_trip')),
  'balances': _route(Routes.groupBalances('group_trip')),
  'friend_detail': _route(Routes.friendDetail('person_alice')),
  'add_money': _route(Routes.addMoney('person_alice')),
  'create_group': _route(Routes.createGroup),
  'export': _route(Routes.export()),
  'expense_detail': _Shot((t, e, s) async => appRouter.go(Routes.expenseDetail(e))),
  'expense_deleted_undo': _Shot((t, e, s) async {
    // Opened on top of its group, as in the app, so deleting goes back there.
    appRouter.go(Routes.groupDetail('group_trip'));
    await s();
    unawaited(appRouter.push(Routes.expenseDetail(e)));
    await s();
    await t.tap(find.byTooltip('Delete expense'));
    await s();
    await t.tap(find.widgetWithText(ElevatedButton, 'Delete'));
  }),
  'add_expense': _Shot((t, e, s) => _newExpense(t, s)),
  'adjust_split': _Shot((t, e, s) async {
    await _newExpense(t, s);
    await t.tap(find.byKey(const Key('splitButton')));
  }),
  'settle_up': _route(Routes.settleUp(
      friendId: 'person_alice', groupId: 'group_trip', defaultAmount: 67500, isFriendOwesUser: true)),
};

Future<void> _loadFonts() async {
  // The manifest lists Inter and MaterialIcons; without it text and icons are boxes.
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest) {
    final loader = FontLoader(entry['family'] as String);
    for (final f in entry['fonts'] as List) {
      loader.addFont(rootBundle.load(f['asset'] as String));
    }
    await loader.load();
  }
}

void main() {
  setUp(() => appNow = () => DateTime(2026, 10, 25, 12));
  tearDown(() => appNow = DateTime.now);

  for (final entry in _shots.entries) {
    for (final theme in Brightness.values) {
      final name = '${entry.key}_${theme.name}';
      testWidgets(name, (tester) async {
        await tester.runAsync(_loadFonts);
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = entry.value.scale;
        tester.platformDispatcher.platformBrightnessTestValue = theme;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        // The empty app is a new install, so it gets the first-steps card.
        SharedPreferences.setMockInitialValues({'getting_started_new_install': !entry.value.sample});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(overrides: [
          databaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ]);
        addTearDown(container.dispose);
        var expenseId = '';
        await tester.runAsync(() async {
          final repo = container.read(repositoryProvider);
          if (entry.value.sample) {
            await repo.resetToSampleData();
            expenseId = (await db.watchExpensesForGroup('group_trip').first).first.id;
          } else {
            await repo.seedIfEmpty(sample: false);
          }
        });

        // Bounded pumps: pumpAndSettle never returns while a spinner is on screen.
        Future<void> settle() async {
          for (var i = 0; i < 6; i++) {
            await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
            await tester.pump(const Duration(milliseconds: 150));
          }
        }

        debugDisableShadows = false;
        try {
          appRouter.go(Routes.groups);
          await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const SplitMateApp()));
          await settle();
          await entry.value.open(tester, expenseId, settle);
          await settle();

          autoUpdateGoldenFiles = true;
          await expectLater(find.byType(SplitMateApp), matchesGoldenFile('out/$name.png'));

          appRouter.go(Routes.groups);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(milliseconds: 100));
        } finally {
          debugDisableShadows = true;
          autoUpdateGoldenFiles = false;
        }
      });
    }
  }
}
