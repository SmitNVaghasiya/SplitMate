// Someone removed from a group, on both sides, through the real screens (SM-51).

import 'dart:async';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/data/sync/remote_api.dart';
import 'package:splitmate_flutter/data/sync/sync_service.dart';
import 'package:splitmate_flutter/domain/group_invite.dart';
import 'package:splitmate_flutter/domain/group_request.dart';
import 'package:splitmate_flutter/main.dart';
import 'package:splitmate_flutter/providers/auth_providers.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/providers/settings_providers.dart';
import 'package:splitmate_flutter/ui/router.dart';

import 'mock_prefs.dart';

class _FakeSync implements SyncService {
  _FakeSync(this.requests);

  List<GroupRequest> requests;
  final answers = <Map<String, bool>>[];
  var result = (tooLate: 0, failed: 0);
  bool offline = false;
  final payments = StreamController<List<String>>();

  @override
  Stream<List<GroupRequest>> get requestsStream => Stream.value(requests);
  @override
  Stream<SyncStatus> get statusStream => const Stream.empty();
  @override
  Stream<List<String>> get paymentsStream => payments.stream;
  @override
  Future<void> syncNow() async {}
  @override
  Future<({int tooLate, int failed})> answerRequests(Map<String, bool> a) async {
    if (offline) throw TimeoutException('no internet');
    answers.add(a);
    return result;
  }

  @override
  Future<InvitePreview> previewInvite(String code) async =>
      const InvitePreview(groupId: 'x', name: 'Goa', unclaimed: []);
  @override
  Future<bool> canClaimContact() async => false;
  @override
  Future<String?> joinGroup(String code, {String? claimPersonId}) async => null;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _App {
  _App(this.t, this.db);

  final WidgetTester t;
  final AppDatabase db;
  late final repo = SplitmateRepository(db);
  late final _FakeSync sync;
  late final String goa, bob, me;

  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapText(String text) async {
    // Rows below the screen are not built yet.
    for (var i = 0; i < 10 && find.text(text).evaluate().isEmpty; i++) {
      await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -300));
      await settle();
    }
    await t.ensureVisible(find.text(text));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(find.text(text));
    await settle();
  }

  /// Goa with me, Bob and Asha; Bob paid 300 for a villa. [requests] get the ids filled in.
  Future<void> start(
    List<GroupRequest> Function(String goa, String bob, String me) requests, {
    bool iAmRemoved = false,
    bool settled = false,
    bool bobHasAccount = false,
  }) async {
    final prefs = await mockPrefs();
    await t.runAsync(() async {
      await repo.seedIfEmpty(sample: false);
      me = (await db.getCurrentUserOnce())!.id;
      bob = await repo.addPerson('Bob');
      final asha = await repo.addPerson('Asha');
      goa = await repo.createGroup(name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: [me, bob, asha]);
      if (!settled) {
        await repo.saveExpense(
          groupId: goa,
          payerPersonId: bob,
          description: 'Villa',
          amount: 30000,
          splitType: 'EQUAL',
          category: 'Stay',
          dateMillis: 0,
          shares: {me: 10000, bob: 10000, asha: 10000},
        );
      }
      if (bobHasAccount) await db.customStatement("UPDATE people SET user_id = 'ub' WHERE id = ?", [bob]);
      if (iAmRemoved) await removeMe();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    sync = _FakeSync(requests(goa, bob, me));
    appRouter.go(Routes.groups);
    await t.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        supabaseReadyProvider.overrideWithValue(true),
        supabaseClientProvider.overrideWithValue(null),
        syncServiceProvider.overrideWithValue(sync),
      ],
      child: const SplitMateApp(),
    ));
    await settle();
  }

  Future<void> removeMe() => db.customUpdate(
        'UPDATE group_members SET deleted_at = 5, updated_at = 5 WHERE group_id = ? AND person_id = ?',
        variables: [Variable.withString(goa), Variable.withString(me)],
        updates: {db.groupMembers},
      );

  var paymentIds = <String>[];

  /// I paid Bob in Goa. Not awaited in runAsync: the app's own queries need the test's clock.
  Future<void> paid(List<int> amounts) async {
    unawaited(() async {
      for (final amount in amounts) {
        await repo.recordSettlement(groupId: goa, fromPersonId: me, toPersonId: bob, amount: amount);
      }
      final rows = await db.customSelect('SELECT id FROM settlements').get();
      paymentIds = [for (final r in rows) r.read<String>('id')];
    }());
    await settle();
    expect(paymentIds, hasLength(amounts.length));
  }

  Future<void> open(String route) async {
    unawaited(appRouter.push(route));
    await settle();
  }
}

GroupRequest _entry(String id, String group, String person, String what, int amount,
        {bool mine = false,
        GroupRequestKind kind = GroupRequestKind.expense,
        String? to,
        GroupRequestStatus status = GroupRequestStatus.pending}) =>
    GroupRequest(
        id: id,
        groupId: group,
        personId: person,
        mine: mine,
        kind: kind,
        status: status,
        description: kind == GroupRequestKind.settlement ? null : what,
        fromPersonId: person,
        toPersonId: to,
        payerIds: [person],
        shares: {?to: amount ~/ 2},
        amount: amount);

GroupRequest _join(String group, String person) => GroupRequest(
    id: 'j', groupId: group, personId: person, mine: false, kind: GroupRequestKind.join,
    status: GroupRequestStatus.pending);

void _test(String name, Future<void> Function(_App a) body) {
  testWidgets(name, (t) async {
    t.view.physicalSize = const Size(360, 800) * 3;
    t.view.devicePixelRatio = 3;
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    addTearDown(() => appRouter.go(Routes.groups));
    await body(_App(t, db));
    appRouter.go(Routes.groups);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 100));
  });
}

void main() {
  group('the one who was removed', () {
    _test('can look at the group but not change it', (a) async {
      await a.start((g, b, m) => const [], iAmRemoved: true);
      expect(find.text('You were removed from this group'), findsOneWidget);

      await a.open(Routes.groupDetail(a.goa));
      expect(find.text("You were removed from Goa. You can still look at it, but you can't add anything."),
          findsOneWidget);
      expect(find.text('Add expense').hitTestable(), findsNothing);
      expect(find.byTooltip('Group settings'), findsNothing);
      expect(find.text('All balances'), findsNothing);
      expect(find.text('Settle Up'), findsNothing);

      await a.tapText('Villa');
      expect(find.byTooltip('Edit expense'), findsNothing);
      expect(find.byTooltip('Delete expense'), findsNothing);
      expect(find.byType(TextField), findsNothing, reason: 'no comment box');
    });

    _test('sees what happened to the entries made while offline', (a) async {
      await a.start(
          (g, b, m) => [
                _entry('1', g, m, 'Taxi', 40000, mine: true),
                _entry('2', g, m, 'Lunch', 20000, mine: true, status: GroupRequestStatus.added),
                _entry('3', g, m, 'Boat', 10000, mine: true, status: GroupRequestStatus.refused),
              ],
          iAmRemoved: true);
      await a.open(Routes.groupDetail(a.goa));
      expect(
          find.text('You were removed from Goa while you were offline. '
              'We sent your 1 entry to the group, so they can decide.'),
          findsOneWidget);
      expect(find.text('Waiting for the group'), findsOneWidget);
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('Not added'), findsOneWidget);
      expect(find.text('Add selected'), findsNothing, reason: 'cannot decide about your own entries');
    });

    _test('is told on the page they are on', (a) async {
      await a.start((g, b, m) => const []);
      expect(find.text('You were removed from Goa'), findsNothing);
      await a.t.runAsync(a.removeMe);
      await a.settle();
      expect(find.text('You were removed from Goa'), findsOneWidget);
      await a.t.pump(const Duration(seconds: 5));
      await a.settle();
      expect(find.text('You were removed from Goa'), findsNothing, reason: 'the message goes away by itself');
    });

    _test('cannot take the group off the list while owing money', (a) async {
      await a.start((g, b, m) => const [], iAmRemoved: true);
      await a.open(Routes.groupDetail(a.goa));
      await a.tapText('Remove from my list');
      expect(find.text('You still have a balance here. Someone in the group can record the payment.'), findsOneWidget);
    });

    _test('can take a settled group off the list, and undo it', (a) async {
      await a.start((g, b, m) => const [], iAmRemoved: true, settled: true);
      await a.open(Routes.groupDetail(a.goa));
      await a.tapText('Remove from my list');
      expect(find.text('Goa'), findsNothing);
      await a.tapText('Undo');
      expect(find.text('Goa'), findsOneWidget);
    });

    _test('a page that changes the group closes when the news arrives', (a) async {
      await a.start((g, b, m) => const []);
      await a.open(Routes.groupSettings(a.goa));
      expect(find.text('Save changes'), findsOneWidget);
      await a.t.runAsync(a.removeMe);
      await a.settle();
      expect(find.text('Save changes'), findsNothing);
      expect(find.text('You are no longer in this group'), findsOneWidget);
    });

    _test('the friend page does not settle inside that group', (a) async {
      await a.start((g, b, m) => const [], iAmRemoved: true);
      await a.open(Routes.friendDetail(a.bob));
      expect(find.textContaining('a group you are no longer in'), findsOneWidget);
      final button = a.t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Settle Up'));
      expect(button.onPressed, isNull);
    });

    _test('asks to come back with the old invite', (a) async {
      await a.start((g, b, m) => const []);
      await a.open(Routes.joinGroup(payload: encodeServerInvite('ABCDEFGH2345')));
      await a.t.tap(find.widgetWithText(FilledButton, 'Join group'));
      await a.settle();
      expect(find.text('We asked the group'), findsOneWidget);
      expect(find.textContaining('You were in Goa before'), findsOneWidget);
    });
  });

  group('leaving', () {
    _test('owing money: settle up first, then leave', (a) async {
      await a.start((g, b, m) => const [], bobHasAccount: true);
      await a.open(Routes.groupSettings(a.goa));
      await a.tapText('Leave group');
      expect(find.text('Settle up before you leave Goa'), findsOneWidget);
      final sheet = find.byType(BottomSheet);
      expect(find.descendant(of: sheet, matching: find.text('You owe Bob ₹100.00')), findsOneWidget);
      await a.t.tap(find.descendant(of: sheet, matching: find.text('Settle up')));
      await a.settle();
      await a.t.tap(find.widgetWithText(FilledButton, 'Record payment'));
      await a.settle();

      await a.tapText('Leave group');
      expect(find.text('Leave "Goa"?'), findsOneWidget);
      await a.tapText('Leave');
      expect(find.text('You left this group'), findsOneWidget);
      expect(find.textContaining('You were removed'), findsNothing);

      await a.open(Routes.groupDetail(a.goa));
      expect(find.text("You left Goa. You can still look at it, but you can't add anything."), findsOneWidget);
      expect(find.text('Join again'), findsNothing, reason: 'the members decide');
    });

    _test('stays after "Cancel"', (a) async {
      await a.start((g, b, m) => const [], settled: true, bobHasAccount: true);
      await a.open(Routes.groupSettings(a.goa));
      await a.tapText('Leave group');
      await a.tapText('Cancel');
      appRouter.go(Routes.groups);
      await a.settle();
      expect(find.text('You left this group'), findsNothing);
    });
  });

  group('leaving a group nobody else can open', () {
    _test('is not offered: nobody could let me back in', (a) async {
      await a.start((g, b, m) => const [], settled: true);
      await a.open(Routes.groupSettings(a.goa));
      await a.tapText('Leave group');
      expect(find.textContaining('nobody could let you back in'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('a payment someone else recorded', () {
    _test('is told in one sentence, whatever page is open', (a) async {
      await a.start((g, b, m) => const []);
      await a.paid([10000]);
      await a.open(Routes.account);
      a.sync.payments.add(a.paymentIds);
      await a.settle();
      expect(find.text('You paid Bob ₹100.00 in Goa. You owe nothing more there.'), findsOneWidget);
      await a.tapText('View');
      expect(find.text('Activity'), findsWidgets);
    });

    _test('several at once share one message', (a) async {
      await a.start((g, b, m) => const []);
      await a.paid([100, 200, 300, 400]);
      a.sync.payments.add(a.paymentIds);
      await a.settle();
      expect(find.textContaining('You paid Bob'), findsOneWidget);
      expect(find.textContaining('And 1 more.'), findsOneWidget);
    });
  });

  group('the members', () {
    _test('add only the ticked entries; the others are refused', (a) async {
      await a.start((g, b, m) => [
            _entry('1', g, b, 'Taxi', 40000, to: m),
            _entry('2', g, b, 'A very long lunch at the beach with everyone', 20000),
            _entry('3', g, b, '', 10000, to: m, kind: GroupRequestKind.settlement),
          ]);
      expect(find.text('3 requests wait for an answer'), findsOneWidget);
      await a.open(Routes.groupDetail(a.goa));
      expect(find.text('Bob added 3 entries after being removed'), findsOneWidget);
      expect(find.text('Paid by Bob, your share ₹200.00'), findsOneWidget);
      expect(find.text('Paid by Bob, you have no share'), findsOneWidget);
      expect(find.text('Bob paid you'), findsOneWidget);
      await a.tapText('Payment');
      expect(find.text("1 entry won't be added."), findsOneWidget);
      await a.tapText('Add selected');
      expect(a.sync.answers, [
        {'1': true, '2': true, '3': false}
      ]);
      expect(find.text('2 entries added to the group'), findsOneWidget);
    });

    _test('can refuse everything', (a) async {
      await a.start((g, b, m) => [_entry('1', g, b, 'Taxi', 40000)]);
      await a.open(Routes.groupDetail(a.goa));
      await a.tapText("Don't add");
      expect(a.sync.answers, [
        {'1': false}
      ]);
    });

    _test('are told when someone else was faster', (a) async {
      await a.start((g, b, m) => [_join(g, 'someone')]);
      a.sync.result = (tooLate: 1, failed: 0);
      await a.open(Routes.groupDetail(a.goa));
      await a.tapText('Let in');
      expect(find.text('Someone in the group already answered. Their answer counts.'), findsOneWidget);
    });

    _test('let someone in again', (a) async {
      await a.start((g, b, m) => [_join(g, 'someone')]);
      await a.open(Routes.groupDetail(a.goa));
      expect(find.text('Someone wants to join again'), findsOneWidget);
      await a.tapText('Let in');
      expect(a.sync.answers, [
        {'j': true}
      ]);
    });

    _test('see no join card for someone who is back already', (a) async {
      await a.start((g, b, m) => [_join(g, b)]);
      expect(find.text('1 request waits for an answer'), findsNothing);
      await a.open(Routes.groupDetail(a.goa));
      expect(find.text('Let in'), findsNothing);
    });

    _test('get a plain message without internet, and can try again', (a) async {
      await a.start((g, b, m) => [_entry('1', g, b, 'Taxi', 40000)]);
      a.sync.offline = true;
      await a.open(Routes.groupDetail(a.goa));
      await a.tapText('Add selected');
      expect(find.text("Couldn't send your answer. Check your internet connection."), findsOneWidget);
      a.sync.offline = false;
      await a.tapText('Add selected');
      expect(a.sync.answers, hasLength(1));
    });
  });
}
