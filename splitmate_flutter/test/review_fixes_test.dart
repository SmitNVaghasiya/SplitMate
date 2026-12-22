// Code-review fixes: edit round-trips (equal ids, percentages), negative
// input rejection, parsePaise limits, friend delete guard, createGroup,
// saveExpense paid-sum check and the engine's payer fallback.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';
import 'package:splitmate_flutter/domain/balance_engine.dart';
import 'package:splitmate_flutter/providers/add_expense_controller.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/format.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: 1,
      updatedAt: 1,
    );

const AddExpenseArgs _new = (groupId: null, friendId: null, editExpenseId: null);

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;
  late ProviderContainer container;
  var booted = false; // false in tests that never boot providers

  setUp(() async {
    booted = false;
    db = AppDatabase(NativeDatabase.memory());
    repo = SplitmateRepository(db);
    await db.insertPeople([
      _person('me', 'You', isCurrent: true),
      _person('bob', 'Bob'),
      _person('cat', 'Cat'),
    ]);
  });

  tearDown(() async {
    if (booted) container.dispose();
    await db.close();
  });

  // A fresh container that has loaded the streams the controller reads.
  Future<void> boot() async {
    container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    booted = true;
    for (final p in [allPeopleProvider, groupsProvider, friendsProvider, activityFeedProvider]) {
      container.listen(p, (_, _) {}); // streams pause without a listener
      await container.read(p.future);
    }
  }

  AddExpenseController ctrlFor(AddExpenseArgs args) {
    final p = addExpenseControllerProvider(args);
    container.listen(p, (_, _) {});
    return container.read(p.notifier);
  }

  AddExpenseState stateOf(AddExpenseArgs args) => container.read(addExpenseControllerProvider(args));

  Future<String> onlyExpenseId() async => (await db.select(db.expenses).getSingle()).id;

  const bob = Person(id: 'bob', displayName: 'Bob');
  const cat = Person(id: 'cat', displayName: 'Cat');


  group('repository rejects bad input', () {
    Future<void> save(int amount, Map<String, int> shares) => repo.saveExpense(
          groupId: null, payerPersonId: 'me', description: 'X', amount: amount, splitType: 'EXACT',
          category: 'Food', dateMillis: 5, shares: shares);

    test('expense amount must be above 0', () => expectLater(save(0, {'me': 0}), throwsArgumentError));
    test('shares must add up to the amount',
        () => expectLater(save(1000, {'me': 400, 'bob': 500}), throwsArgumentError));
    test('shares cannot be negative',
        () => expectLater(save(1000, {'me': 1500, 'bob': -500}), throwsArgumentError));
    test('payment amount must be above 0', () => expectLater(
        repo.recordSettlement(fromPersonId: 'bob', toPersonId: 'me', amount: 0), throwsArgumentError));
    test('person name cannot be blank', () => expectLater(repo.addPerson('  '), throwsArgumentError));
  });
  group('1. editing an expense the current user is not part of', () {
    test('ADJUSTMENT keeps only the people in the expense', () async {
      // cat paid 100, split bob / cat; "me" is not involved.
      await repo.saveExpense(
        groupId: null,
        payerPersonId: 'cat',
        description: 'Taxi',
        amount: 10000,
        splitType: 'ADJUSTMENT',
        category: 'Travel',
        dateMillis: 5,
        shares: {'bob': 5000, 'cat': 5000},
        splitInputs: {'bob': 0, 'cat': 0},
      );
      final id = await onlyExpenseId();
      await boot();
      final args = (groupId: null, friendId: null, editExpenseId: id);
      ctrlFor(args);
      final s = stateOf(args);
      expect(s.equalParticipantIds.toSet(), {'bob', 'cat'});
      expect(s.shares.keys.toSet(), {'bob', 'cat'}, reason: 'current user is not auto-added');
      expect(s.shares, {'bob': 5000, 'cat': 5000});
      expect(s.validationError, isNull);
    });

    test('a payer-only row (share 0, no typed input) is not in the split', () async {
      await repo.saveExpense(
        groupId: null,
        payerPersonId: 'cat',
        description: 'Dinner',
        amount: 10000,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: 5,
        shares: {'bob': 10000},
        paidAmounts: {'cat': 10000},
      );
      final id = await onlyExpenseId();
      await boot();
      final args = (groupId: null, friendId: null, editExpenseId: id);
      ctrlFor(args);
      expect(stateOf(args).equalParticipantIds, ['bob']);
      expect(stateOf(args).shares, {'bob': 10000});
    });
  });

  group('2. negative input is rejected', () {
    Future<AddExpenseController> ready() async {
      await boot();
      final c = ctrlFor(_new);
      c.setDescription('Lunch');
      c.setAmountText('100');
      c.setParticipants([bob]);
      return c;
    }

    test('negative exact share', () async {
      final c = await ready();
      c.setSplit(splitType: 'EXACT', participantIds: ['me', 'bob'], exactAmounts: {'me': -1000, 'bob': 11000});
      expect(stateOf(_new).validationError, 'Fix the split before saving');
      expect(await c.save(), false);
      expect(await db.select(db.expenses).get(), isEmpty);
    });

    test('negative percentage (still adds up to 100)', () async {
      final c = await ready();
      c.setSplit(splitType: 'PERCENTAGE', participantIds: ['me', 'bob'], percentages: {'me': -10, 'bob': 110});
      expect(stateOf(_new).validationError, 'Fix the split before saving');
    });

    test('negative paid amount (still adds up to the total)', () async {
      final c = await ready();
      c.setPaidAmounts({'me': 15000, 'bob': -5000});
      expect(stateOf(_new).validationError, 'Fix who paid before saving');
    });

    test('a typed minus sign is not a negative amount', () {
      expect(parsePaise('-3'), isNull);
      expect(parsePaise('-3.20'), isNull);
    });
  });

  group('3. percentage edit round-trip', () {
    test('an untouched PERCENTAGE expense loads the typed values and re-saves', () async {
      await boot();
      final c = ctrlFor(_new);
      c.setDescription('Rent');
      c.setAmountText('100');
      c.setParticipants([bob, cat]);
      c.setSplit(
        splitType: 'PERCENTAGE',
        participantIds: ['me', 'bob', 'cat'],
        percentages: {'me': 33.33, 'bob': 33.33, 'cat': 33.34},
      );
      expect(await c.save(), true);
      final id = await onlyExpenseId();
      container.dispose();

      await boot();
      final args = (groupId: null, friendId: null, editExpenseId: id);
      final e = ctrlFor(args);
      final s = stateOf(args);
      expect(s.splitType, 'PERCENTAGE');
      expect(s.percentages, {'me': 33.33, 'bob': 33.33, 'cat': 33.34});
      expect(s.validationError, isNull);
      expect(await e.save(), true);

      final parts = await db.select(db.expenseParticipants).get();
      final live = parts.where((p) => p.deletedAt == null).toList();
      expect(live, hasLength(3));
      expect({for (final p in live) p.personId: p.splitInput}, {'me': 33.33, 'bob': 33.33, 'cat': 33.34});
      expect(live.fold<int>(0, (a, p) => a + p.shareAmount), 10000);
    });
  });

  group('4. deleteFriendIfSettled looks at debts with everyone', () {
    test('blocked while the friend owes someone else (non-group)', () async {
      // cat paid, bob owes cat; bob has no balance with the current user.
      await repo.saveExpense(
        groupId: null,
        payerPersonId: 'cat',
        description: 'Taxi',
        amount: 10000,
        splitType: 'EQUAL',
        category: 'Travel',
        dateMillis: 5,
        shares: {'bob': 5000, 'cat': 5000},
        paidAmounts: {'cat': 10000},
      );
      expect(await repo.isFriendSettled('bob'), isTrue, reason: 'no balance with me');
      expect(await repo.deleteFriendIfSettled('bob'), isFalse);
      expect(await db.getPersonById('bob'), isNotNull);

      await repo.recordSettlement(fromPersonId: 'bob', toPersonId: 'cat', amount: 5000);
      expect(await repo.deleteFriendIfSettled('bob'), isTrue);
      expect(await db.getPersonById('bob'), isNull);
    });

    test('blocked while the friend owes someone else inside a group', () async {
      final gid = await repo.createGroup(
          name: 'Goa', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob', 'cat']);
      await repo.saveExpense(
        groupId: gid,
        payerPersonId: 'cat',
        description: 'Hotel',
        amount: 10000,
        splitType: 'EQUAL',
        category: 'Travel',
        dateMillis: 5,
        shares: {'bob': 5000, 'cat': 5000},
        paidAmounts: {'cat': 10000},
      );
      expect(await repo.deleteFriendIfSettled('bob'), isFalse);
      expect(await db.getPersonById('bob'), isNotNull);
    });

    test('unknown ids and the current user are never deleted', () async {
      expect(await repo.deleteFriendIfSettled('nope'), isFalse);
      expect(await repo.deleteFriendIfSettled('me'), isFalse);
      expect(await db.getPersonById('me'), isNotNull);
    });
  });

  group('6. createGroup', () {
    test('trims the name and stores group + members', () async {
      final gid = await repo.createGroup(
          name: '  Goa Trip  ', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
      final g = await (db.select(db.groups)..where((t) => t.id.equals(gid))).getSingle();
      expect(g.name, 'Goa Trip');
      final members = await db.select(db.groupMembers).get();
      expect(members.map((m) => m.personId).toSet(), {'me', 'bob'});
    });

    test('rejects an empty or blank name and writes nothing', () async {
      for (final name in ['', '   ']) {
        expect(
          () => repo.createGroup(name: name, type: 'Trip', iconName: 'beach', memberIds: ['me']),
          throwsArgumentError,
        );
      }
      expect(await db.select(db.groups).get(), isEmpty);
      expect(await db.select(db.groupMembers).get(), isEmpty);
    });
  });

  group('7. paid amounts must add up; payer fallback', () {
    test('saveExpense throws when paidAmounts do not sum to the amount', () async {
      await expectLater(
        repo.saveExpense(
          groupId: null,
          payerPersonId: 'me',
          description: 'Lunch',
          amount: 10000,
          splitType: 'EQUAL',
          category: 'Food',
          dateMillis: 5,
          shares: {'me': 5000, 'bob': 5000},
          paidAmounts: {'me': 4000, 'bob': 5000},
        ),
        throwsArgumentError,
      );
      expect(await db.select(db.expenses).get(), isEmpty);
      expect(await db.select(db.expenseParticipants).get(), isEmpty);
    });

    test('engine: no paid amounts means the expense payer paid it all', () {
      // cat paid 100 but is not in the split; bob's whole share is owed to cat.
      final debts = BalanceEngine.computePairwiseDebts(
        expenses: const [EngineExpenseRow(id: 'e', payerPersonId: 'cat', amount: 10000)],
        participants: const [
          EngineParticipantRow(expenseId: 'e', personId: 'bob', shareAmount: 6000),
          EngineParticipantRow(expenseId: 'e', personId: 'me', shareAmount: 4000),
        ],
        settlements: const [],
        peopleMap: const {},
      );
      expect(debts.map((d) => (d.fromPerson.id, d.toPerson.id, d.amount)).toSet(),
          {('bob', 'cat', 6000), ('me', 'cat', 4000)});
    });

    test('engine: recorded paid amounts win over the payer field', () {
      final debts = BalanceEngine.computePairwiseDebts(
        expenses: const [EngineExpenseRow(id: 'e', payerPersonId: 'cat', amount: 10000)],
        participants: const [
          EngineParticipantRow(expenseId: 'e', personId: 'bob', shareAmount: 5000, paidAmount: 10000),
          EngineParticipantRow(expenseId: 'e', personId: 'me', shareAmount: 5000),
        ],
        settlements: const [],
        peopleMap: const {},
      );
      expect(debts.map((d) => (d.fromPerson.id, d.toPerson.id, d.amount)).toList(), [('me', 'bob', 5000)]);
    });
  });

  group('8. parsePaise limits', () {
    test('digits beyond 12 whole digits or unparsable whole part give null', () {
      expect(parsePaise('999999999999'), 99999999999900);
      expect(parsePaise('1234567890123'), isNull);
      expect(parsePaise('99999999999999999999'), isNull);
      expect(parsePaise('1234567890123.50'), isNull);
    });

    test('normal values still parse', () {
      expect(parsePaise('12.5'), 1250);
      expect(parsePaise('.5'), 50);
      expect(parsePaise('+3'), 300);
      expect(parsePaise(''), isNull);
    });
  });
}
