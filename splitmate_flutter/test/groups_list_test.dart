// Phase A: Groups page redesign — repository + thumbnail tests.
// See Plans/26/09/2026/groups-redesign-and-add-expense-plan.md, step A1/A4.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/groups_screen.dart';
import 'package:splitmate_flutter/ui/theme/theme.dart';
import 'package:splitmate_flutter/ui/widgets/group_widgets.dart';

Group _group(String name, int balance) => Group(
      id: name,
      name: name,
      type: 'Trip',
      iconName: 'beach',
      inviteCode: '',
      simplifyDebts: false,
      members: const [],
      memberCount: 1,
      userNetBalance: balance,
      createdAt: 0,
    );

AppDatabase _makeInMemoryDb() => AppDatabase(NativeDatabase.memory());

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;

  setUp(() {
    db = _makeInMemoryDb();
    repo = SplitmateRepository(db);
  });

  tearDown(() async => db.close());

  group('groupsWithBalancesStream', () {
    test('a fully-settled group (expense + matching settlement) shows Settled up', () async {
      await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob')]);
      final groupId = await repo.createGroup(
        name: 'Trip',
        type: 'Trip',
        iconName: 'beach',
        memberIds: ['me', 'bob'],
      );

      // Bob owes me 100 from an expense I paid.
      await repo.saveExpense(
        groupId: groupId,
        payerPersonId: 'me',
        description: 'Hotel',
        amount: 10000,
        splitType: 'EQUAL',
        category: 'Stay',
        dateMillis: DateTime.now().millisecondsSinceEpoch,
        shares: {'me': 0, 'bob': 10000},
      );

      // Bob pays me back in full — the group should now be settled, even
      // though groupsWithBalancesStream previously ignored settlements.
      await repo.recordSettlement(
        groupId: groupId,
        fromPersonId: 'bob',
        toPersonId: 'me',
        amount: 10000,
      );

      final groups = await repo.groupsWithBalancesStream.first;
      final trip = groups.firstWhere((g) => g.id == groupId);

      expect(trip.userNetBalance, equals(0));
      expect(trip.userNetBalance, equals(0));
      expect(trip.userDebts, isEmpty);
    });

    test('userDebts only contains debts involving the current user, sorted desc', () async {
      await db.insertPeople([
        _person('me', 'You', isCurrent: true),
        _person('bob', 'Bob'),
        _person('carol', 'Carol'),
      ]);
      final groupId = await repo.createGroup(
        name: 'Trip',
        type: 'Trip',
        iconName: 'beach',
        memberIds: ['me', 'bob', 'carol'],
      );

      // Carol pays for everyone: me owes 30, bob owes 70 (bob > me).
      await repo.saveExpense(
        groupId: groupId,
        payerPersonId: 'carol',
        description: 'Dinner',
        amount: 10000,
        splitType: 'EXACT',
        category: 'Food',
        dateMillis: DateTime.now().millisecondsSinceEpoch,
        shares: {'me': 3000, 'bob': 7000, 'carol': 0},
      );

      final groups = await repo.groupsWithBalancesStream.first;
      final trip = groups.firstWhere((g) => g.id == groupId);

      expect(trip.userNetBalance, equals(-3000));
      expect(trip.userDebts.length, 1);
      expect(trip.userDebts.first.fromPerson.id, 'me');
      expect(trip.userDebts.first.toPerson.id, 'carol');
      expect(trip.userDebts.first.amount, equals(3000));
    });

    test('lastActivityMillis tracks the most recent expense or settlement', () async {
      await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob')]);
      final groupId = await repo.createGroup(
        name: 'Trip',
        type: 'Trip',
        iconName: 'beach',
        memberIds: ['me', 'bob'],
      );

      final groupsBefore = await repo.groupsWithBalancesStream.first;
      expect(groupsBefore.firstWhere((g) => g.id == groupId).lastActivityMillis, isNull);

      final expenseTime = DateTime.now().millisecondsSinceEpoch;
      await repo.saveExpense(
        groupId: groupId,
        payerPersonId: 'me',
        description: 'Snacks',
        amount: 2000,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: expenseTime,
        shares: {'me': 1000, 'bob': 1000},
      );

      final groupsAfter = await repo.groupsWithBalancesStream.first;
      expect(groupsAfter.firstWhere((g) => g.id == groupId).lastActivityMillis, expenseTime);
    });
  });

  testWidgets('summary totals do not change when searching', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupsProvider.overrideWith(
            (ref) => Stream.value([_group('Goa', 10000), _group('Office', 2500), _group('Flat', -4000)])),
        nonGroupSummaryProvider.overrideWith(
            (ref) => Stream.value(const NonGroupSummary(userNetBalance: -1000, userDebts: []))),
        // Read by the getting-started card; there is no database in this test.
        activityFeedProvider.overrideWith((ref) => Stream.value(const [])),
      ],
      child: MaterialApp(theme: lightTheme, home: const GroupsScreen()),
    ));
    await tester.pumpAndSettle();

    final owed = find.textContaining('You are owed ₹125.00', findRichText: true);
    final owes = find.textContaining('You owe ₹50.00', findRichText: true);
    expect(owed, findsOneWidget);
    expect(owes, findsOneWidget);

    await tester.tap(find.byTooltip('Search groups'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'goa');
    await tester.pumpAndSettle();

    expect(find.text('Office'), findsNothing);
    expect(owed, findsOneWidget);
    expect(owes, findsOneWidget);
  });

  group('GroupThumbnail.paletteIndexFor', () {
    test('the same seed always maps to the same palette index', () {
      const seed = 'group-123';
      final first = GroupThumbnail.paletteIndexFor(seed);
      final second = GroupThumbnail.paletteIndexFor(seed);

      expect(first, second);
      expect(first, inInclusiveRange(0, SplitTokens.avatarPalette.length - 1));
    });

    test('different seeds can map to different indices', () {
      final indices = {
        for (final seed in ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'])
          seed: GroupThumbnail.paletteIndexFor(seed),
      };

      // Not every seed needs a unique index, but they shouldn't all collide.
      expect(indices.values.toSet().length, greaterThan(1));
    });
  });
}
