// Overflow check for every screen + golden (visual regression) check.
//
// Check (default, also part of plain `flutter test`):
//   flutter test test/screenshots_test.dart
// 1. Overflow: every screen x 3 sizes x scale 1.0/1.3 (light; dark at 390x844 only) must build
//    without a RenderFlex overflow or other FlutterError. Test names: "<screen> <w>x<h> scale<s> <theme>".
// 2. Golden: each screen at 390x844 scale 1.0, light and dark, is compared with
//    test/goldens/<screen>_<theme>.png (tracked in git). A mismatch fails that test only.
//
// Diffs of failed goldens appear in test/failures/ (gitignored):
//   <name>_masterImage.png, <name>_testImage.png, <name>_isolatedDiff.png, <name>_maskedDiff.png
// Open only those for screens that failed. If the change is intended, accept it with:
//   flutter test test/screenshots_test.dart --update-goldens
// (rewrites test/goldens/*.png; commit them with the UI change).
//
// Manual review dump (default off): write every size/scale/theme as a PNG to
// test/screenshots_out/ (gitignored):
//   SCREENSHOTS=1 flutter test test/screenshots_test.dart   (PowerShell: $env:SCREENSHOTS=1)

import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/domain/clock.dart';
import 'package:splitmate_flutter/domain/group_invite.dart';
import 'package:splitmate_flutter/main.dart';
import 'package:splitmate_flutter/providers/auth_providers.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/router.dart';

final _writePngs = Platform.environment['SCREENSHOTS'] == '1';

const _sizes = [Size(360, 640), Size(390, 844), Size(412, 915)];
const _goldenSize = Size(390, 844);
const _scales = [1.0, 1.3];
const _themes = [Brightness.light, Brightness.dark];

Future<void> _loadFonts() async {
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest) {
    final loader = FontLoader(entry['family'] as String);
    for (final f in entry['fonts'] as List) {
      loader.addFont(rootBundle.load(f['asset'] as String));
    }
    await loader.load();
  }
}

/// Screens in the order they are exercised. `open` navigates and returns when ready.
final _screens = <String, Future<void> Function(WidgetTester t, String expenseId, Future<void> Function() settle)>{
  'groups': (t, e, s) async => appRouter.go(Routes.groups),
  'friends': (t, e, s) async => appRouter.go(Routes.friends),
  'activity': (t, e, s) async => appRouter.go(Routes.activity),
  'account': (t, e, s) async => appRouter.go(Routes.account),
  'create_group': (t, e, s) async => appRouter.go(Routes.createGroup),
  'group_detail': (t, e, s) async => appRouter.go(Routes.groupDetail('group_trip')),
  'friend_detail': (t, e, s) async => appRouter.go(Routes.friendDetail('person_alice')),
  'non_group': (t, e, s) async => appRouter.go(Routes.nonGroup),
  'expense_detail': (t, e, s) async => appRouter.go(Routes.expenseDetail(e)),
  'edit_expense': (t, e, s) async => appRouter.go(Routes.editExpense(e)),
  'settle_up': (t, e, s) async => appRouter.go(Routes.settleUp(
      friendId: 'person_alice', groupId: 'group_trip', defaultAmount: 67500, isFriendOwesUser: true)),
  'add_money': (t, e, s) async => appRouter.go(Routes.addMoney('person_alice')),
  'add_expense': (t, e, s) async {
    appRouter.go(Routes.addExpense(groupId: 'group_trip'));
    await s();
    await t.enterText(find.byKey(const Key('descriptionField')), "Dinner at Fisherman's Wharf");
    await t.enterText(find.byKey(const Key('amountField')), '1800');
    await t.pump(const Duration(milliseconds: 200));
    FocusManager.instance.primaryFocus?.unfocus();
  },
  'paid_by': (t, e, s) async {
    appRouter.go(Routes.addExpense(groupId: 'group_trip'));
    await s();
    await t.tap(find.byKey(const Key('paidByButton')));
  },
  'group_settings': (t, e, s) async => appRouter.go(Routes.groupSettings('group_trip')),
  'group_add_member': (t, e, s) async => appRouter.go(Routes.groupAddMember('group_trip')),
  'balances': (t, e, s) async => appRouter.go(Routes.groupBalances('group_trip')),
  'settlement_history': (t, e, s) async => appRouter.go(Routes.settlementHistory()),
  'edit_settlement': (t, e, s) async => appRouter.go(Routes.editSettlement(_settlementId)),
  'account_theme': (t, e, s) async => appRouter.go(Routes.accountTheme),
  'account_currency': (t, e, s) async => appRouter.go(Routes.accountCurrency),
  'search': (t, e, s) async => appRouter.go(Routes.search),
  'login': (t, e, s) async => appRouter.go(Routes.login),
  // Same screen with Supabase "ready", so the email form shows (no network call is made).
  'login_form': (t, e, s) async => appRouter.go(Routes.login),
  'export': (t, e, s) async => appRouter.go(Routes.export()),
  'group_invite': (t, e, s) async => appRouter.go(Routes.groupInvite('group_trip')),
  // The scanner (camera plugin) can't run in tests, so show the invite preview state.
  'join_group': (t, e, s) async => appRouter.go(Routes.joinGroup(
      payload: encodeGroupInvite(const GroupInvite(name: 'Goa Trip', type: 'Trip', icon: 'beach', members: [
    InviteMember(name: 'Alice', phone: '9876543210'),
    InviteMember(name: 'Bob'),
  ])))),
  'adjust_split': (t, e, s) async {
    appRouter.go(Routes.addExpense(groupId: 'group_trip'));
    await s();
    await t.enterText(find.byKey(const Key('amountField')), '1800');
    await t.pump(const Duration(milliseconds: 200));
    await t.tap(find.byKey(const Key('splitButton')));
  },
};

late String _settlementId;

String _num(double v) => v == v.truncateToDouble() ? v.toInt().toString() : v.toString();

void main() {
  // The goldens were made on this day; a fixed date keeps them stable.
  setUp(() => appNow = () => DateTime(2026, 10, 25, 12));
  tearDown(() => appNow = DateTime.now);

  for (final entry in _screens.entries) {
    for (final size in _sizes) {
      for (final scale in _scales) {
        for (final theme in _themes) {
          // Layout does not depend on the theme, so dark only runs where its golden is compared.
          if (theme == Brightness.dark && !(size == _goldenSize && scale == 1.0)) continue;
          final themeName = theme == Brightness.light ? 'light' : 'dark';
          final sizeName = '${size.width.toInt()}x${size.height.toInt()}';
          final name = '${entry.key} $sizeName scale${_num(scale)} $themeName';

          testWidgets(name, (tester) async {
            await tester.runAsync(_loadFonts);
            tester.view.physicalSize = size * 2;
            tester.view.devicePixelRatio = 2;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            tester.platformDispatcher.platformBrightnessTestValue = theme;
            addTearDown(tester.view.reset);
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

            final db = AppDatabase(NativeDatabase.memory());
            addTearDown(db.close);
            final container = ProviderContainer(overrides: [
              databaseProvider.overrideWithValue(db),
              if (entry.key == 'login_form') ...[
                supabaseReadyProvider.overrideWithValue(true),
                supabaseClientProvider.overrideWithValue(null),
              ],
            ]);
            addTearDown(container.dispose);
            late String expenseId;
            await tester.runAsync(() async {
              await container.read(repositoryProvider).resetToSampleData();
              expenseId = (await db.watchExpensesForGroup('group_trip').first).first.id;
              final payments = await container.read(repositoryProvider).settlementHistoryStream().first;
              _settlementId = payments.isEmpty ? 'missing' : payments.first.id;
            });

            // Bounded pumps (no pumpAndSettle: spinners never settle).
            Future<void> settle() async {
              for (var i = 0; i < 6; i++) {
                await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
                await tester.pump(const Duration(milliseconds: 150));
              }
            }

            appRouter.go(Routes.groups);
            await tester.pumpWidget(
                UncontrolledProviderScope(container: container, child: const SplitMateApp()));
            await settle();
            await entry.value(tester, expenseId, settle);
            await settle();

            if (size == _goldenSize && scale == 1.0) {
              await expectLater(
                find.byType(SplitMateApp),
                matchesGoldenFile('goldens/${entry.key}_$themeName.png'),
              );
            }
            if (_writePngs) {
              final prev = autoUpdateGoldenFiles;
              autoUpdateGoldenFiles = true;
              await expectLater(
                find.byType(SplitMateApp),
                matchesGoldenFile('screenshots_out/${entry.key}_${sizeName}_${_num(scale)}_$themeName.png'),
              );
              autoUpdateGoldenFiles = prev;
            }

            appRouter.go(Routes.groups);
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(milliseconds: 100));
          });
        }
      }
    }
  }
}
